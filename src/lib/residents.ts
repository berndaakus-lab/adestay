/** Resident directory helpers (Phase 4, task 12). */
/** Name, email or phone search; only letters, digits and a few separators reach the query. */
export function residentSearch(raw: string | undefined): string | null {
  const cleaned = (raw ?? "").replace(/[^\p{L}\p{N} @.+'-]/gu, "").trim().slice(0, 60);
  return cleaned.length >= 2 ? cleaned : null;
}
