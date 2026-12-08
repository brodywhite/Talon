import { contributorMatchesLocation } from "./contributor-location-search.ts"

export type ContactFilter = "email" | "linkedin" | "twitter"
export type SortOrder = "high-low" | "low-high"

type SearchableContributor = {
  name: string
  username: string
  location?: string | null
  contributions: number
  contacts?: Partial<Record<ContactFilter, string | null>>
}

/** Case-insensitive match on name, username, email, LinkedIn URL, or Twitter handle */
function contributorMatchesSearch(c: SearchableContributor, rawQuery: string): boolean {
  const q = rawQuery.trim().toLowerCase()
  if (!q) return true
  const parts = [
    c.name,
    c.username,
    c.contacts?.email,
    c.contacts?.twitter,
    c.contacts?.linkedin,
  ]
  return parts.some((p) => (p ?? "").toLowerCase().includes(q))
}

export function filterCompletedResults<T extends SearchableContributor>(
  contributors: readonly T[],
  activeFilters: ReadonlySet<ContactFilter>,
  sortOrder: SortOrder,
  contributorSearch: string,
  locationSearch: string,
) {
  const filteredByToggles = contributors.filter((c) => {
    return Array.from(activeFilters).every((channel) => Boolean(c.contacts?.[channel]?.trim()))
  })

  const filtered = filteredByToggles.filter(
    (c) =>
      contributorMatchesSearch(c, contributorSearch) &&
      contributorMatchesLocation(c.location, locationSearch)
  )

  const sorted = filtered.sort((a, b) =>
    sortOrder === "high-low" ? b.contributions - a.contributions : a.contributions - b.contributions
  )
  return { sorted, filteredByToggles }
}
