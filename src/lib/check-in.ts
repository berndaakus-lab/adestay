import { parseDayRange } from "@/lib/inventory-display";

/**
 * Check-in screen lists (Phase 4, task 13). Pure: the page loads allocations under RLS, this decides
 * who is arriving, who may be marked a no-show (D-5: from 7 days after the stay starts) and who is
 * leaving soon.
 */
export interface DeskAllocation {
  id: string;
  status: string;
  stay: string;
  resident_id: string;
  bed: string;
  reference: string | null;
}

export interface Arrival extends DeskAllocation { starts: string; ends: string; early: boolean; noShowFrom: string; canNoShow: boolean }
export interface Stayer extends DeskAllocation { starts: string; ends: string; leavingSoon: boolean }

export const LOOK_AHEAD_DAYS = 7;

export function addDays(day: string, days: number): string {
  return new Date(Date.parse(`${day}T00:00:00Z`) + days * 86_400_000).toISOString().slice(0, 10);
}

export function deskLists(rows: DeskAllocation[], today: string): { arrivals: Arrival[]; inResidence: Stayer[] } {
  const horizon = addDays(today, LOOK_AHEAD_DAYS);
  const arrivals: Arrival[] = [];
  const inResidence: Stayer[] = [];
  for (const row of rows) {
    const stay = parseDayRange(row.stay);
    if (!stay) continue;
    if (row.status === "assigned" && stay.start <= horizon) {
      const noShowFrom = addDays(stay.start, 7);
      arrivals.push({ ...row, starts: stay.start, ends: stay.end, early: stay.start > today, noShowFrom, canNoShow: today >= noShowFrom });
    } else if (row.status === "occupied") {
      inResidence.push({ ...row, starts: stay.start, ends: stay.end, leavingSoon: stay.end <= horizon });
    }
  }
  arrivals.sort((a, b) => a.starts.localeCompare(b.starts) || a.bed.localeCompare(b.bed, "en", { numeric: true }));
  inResidence.sort((a, b) => a.ends.localeCompare(b.ends) || a.bed.localeCompare(b.bed, "en", { numeric: true }));
  return { arrivals, inResidence };
}
