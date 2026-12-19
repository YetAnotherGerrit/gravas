/**
 * Whether a board's vote half-life outpaces the project's "ask again after"
 * interval: votes fade in the ranking before voters may renew them.
 *  - 'never': votes fade, but pairs are never asked again
 *  - 'later': pairs come back only after a vote counts less than a quarter
 *  - null:    no half-life, or renewal comes soon enough
 */
export function decayHint(
  halfLifeDays: number | null,
  revoteAfterDays: number | null,
): 'never' | 'later' | null {
  if (!halfLifeDays || halfLifeDays <= 0) return null
  if (!revoteAfterDays) return 'never'
  return revoteAfterDays > 2 * halfLifeDays ? 'later' : null
}
