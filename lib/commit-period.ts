export const COMMIT_PERIOD_LABELS = {
  all: "All",
  "1": "Last month",
  "3": "Last 3 months",
  "6": "Last 6 months",
  "12": "Last 12 months",
  "24": "Last 24 months",
} as const

export type CommitPeriod = keyof typeof COMMIT_PERIOD_LABELS

export function isCommitPeriod(value: unknown): value is CommitPeriod {
  return typeof value === "string" && Object.hasOwn(COMMIT_PERIOD_LABELS, value)
}

export function commitWindow(period: Exclude<CommitPeriod, "all">, now = new Date()) {
  const since = new Date(now)
  const day = since.getUTCDate()
  since.setUTCDate(1)
  since.setUTCMonth(since.getUTCMonth() - Number(period))
  const lastDay = new Date(Date.UTC(since.getUTCFullYear(), since.getUTCMonth() + 1, 0)).getUTCDate()
  since.setUTCDate(Math.min(day, lastDay))
  return { since: since.toISOString(), until: now.toISOString() }
}
