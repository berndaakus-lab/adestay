import type { StatusStyle } from "@/lib/status";

/** Announcement state for staff and the student portal (Phase 4, tasks 14 and 15). */
export type AnnouncementStateKey = "draft" | "live" | "ended";

export function announcementState(a: { published_at: string | null; expires_at: string | null }, now: string): { key: AnnouncementStateKey; badge: StatusStyle } {
  if (!a.published_at) return { key: "draft", badge: { label: "Draft", tone: "neutral" } };
  if (a.expires_at && a.expires_at <= now) return { key: "ended", badge: { label: "Ended", tone: "neutral" } };
  return { key: "live", badge: { label: "Published", tone: "success" } };
}
