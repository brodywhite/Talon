BEGIN;

ALTER TABLE public.scrapes ADD COLUMN commit_period TEXT
  CHECK (commit_period IS NULL OR (type = 'repository' AND commit_period IN ('1','3','6','12','24')));

CREATE FUNCTION public.enqueue_commit_period_scrape(
  p_team_id UUID, p_idempotency_key UUID, p_scrape_id TEXT, p_target TEXT,
  p_min_contributions INTEGER, p_project_id UUID, p_request_id UUID,
  p_period TEXT, p_since TIMESTAMPTZ, p_until TIMESTAMPTZ
)
RETURNS TABLE(scrape_id TEXT, job_id UUID, replayed BOOLEAN, origin_request_id UUID)
LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
DECLARE accepted RECORD;
BEGIN
  IF p_period IS NOT NULL AND (p_period NOT IN ('1','3','6','12','24')
    OR p_since IS NULL OR p_until IS NULL OR p_since >= p_until) THEN
    RAISE EXCEPTION 'Invalid commit window' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO STRICT accepted FROM public.enqueue_scrape(
    p_team_id, p_idempotency_key, p_scrape_id, 'repository', p_target,
    p_min_contributions, p_project_id, p_request_id
  );
  IF accepted.replayed THEN
    IF (SELECT state ->> 'commitPeriod' FROM public.scrape_jobs WHERE id = accepted.job_id)
      IS DISTINCT FROM p_period THEN
      RAISE EXCEPTION 'Idempotency key was already used for a different scrape request' USING ERRCODE = '22023';
    END IF;
  ELSIF p_period IS NOT NULL THEN
    UPDATE public.scrapes SET commit_period = p_period
    WHERE id = accepted.scrape_id AND team_id = p_team_id;
    UPDATE public.scrape_jobs SET state = jsonb_build_object(
      'commitPeriod', p_period, 'since', p_since, 'until', p_until
    ) WHERE id = accepted.job_id AND team_id = p_team_id;
  END IF;
  RETURN QUERY SELECT accepted.scrape_id, accepted.job_id, accepted.replayed, accepted.origin_request_id;
END;
$$;

CREATE FUNCTION public.checkpoint_repository_commit_page(
  p_job_id UUID, p_worker_id TEXT, p_page INTEGER, p_has_next BOOLEAN, p_counts JSONB
)
RETURNS TABLE(applied BOOLEAN, result_status TEXT)
LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
DECLARE job public.scrape_jobs%ROWTYPE;
BEGIN
  SELECT * INTO STRICT job FROM public.scrape_jobs WHERE id = p_job_id FOR UPDATE;
  IF job.status <> 'running' OR p_worker_id IS NULL
    OR job.locked_by IS DISTINCT FROM p_worker_id OR job.cancel_requested THEN
    RETURN QUERY SELECT false, CASE WHEN job.cancel_requested THEN 'canceled' ELSE job.status::TEXT END;
    RETURN;
  END IF;
  IF job.type <> 'repository' OR job.state ->> 'commitPeriod' IS NULL
    OR job.state ->> 'commitHead' IS NULL OR job.state ->> 'phase' = 'hydrate'
    OR COALESCE((job.state ->> 'contributorPage')::INTEGER, 1) IS DISTINCT FROM p_page
    OR p_has_next IS NULL THEN
    RAISE EXCEPTION 'Stale commit discovery cursor' USING ERRCODE = '40001';
  END IF;
  INSERT INTO public.scrape_job_contributions (job_id, team_id, github_login, contributions)
  SELECT job.id, job.team_id, login, count FROM jsonb_to_recordset(p_counts) AS author(login TEXT, count INTEGER)
  ON CONFLICT (job_id, github_login) DO UPDATE
  SET contributions = scrape_job_contributions.contributions + EXCLUDED.contributions, updated_at = now();
  UPDATE public.scrape_jobs SET state = job.state || jsonb_build_object(
    'contributorPage', p_page + 1, 'phase', CASE WHEN p_has_next THEN 'discover' ELSE 'hydrate' END
  ), updated_at = now() WHERE id = job.id;
  RETURN QUERY SELECT true, job.status::TEXT;
END;
$$;

REVOKE ALL ON FUNCTION public.enqueue_commit_period_scrape(UUID,UUID,TEXT,TEXT,INTEGER,UUID,UUID,TEXT,TIMESTAMPTZ,TIMESTAMPTZ) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enqueue_commit_period_scrape(UUID,UUID,TEXT,TEXT,INTEGER,UUID,UUID,TEXT,TIMESTAMPTZ,TIMESTAMPTZ) TO service_role;
REVOKE ALL ON FUNCTION public.checkpoint_repository_commit_page(UUID,TEXT,INTEGER,BOOLEAN,JSONB) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.checkpoint_repository_commit_page(UUID,TEXT,INTEGER,BOOLEAN,JSONB) TO service_role;

INSERT INTO public.talon_schema_migrations (version, name) VALUES (54, 'repository_commit_periods');
COMMIT;
