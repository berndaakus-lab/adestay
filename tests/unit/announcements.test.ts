import { describe, expect, it } from "vitest";
import { announcementState } from "@/lib/announcements";
import { STAFF_NAV } from "@/lib/staff-nav";

// Phase 4, task 14.
describe("announcement state", () => {
  const now = "2027-01-20T10:00:00.000Z";
  it("is a draft until published", () => expect(announcementState({ published_at: null, expires_at: null }, now).key).toBe("draft"));
  it("is live while unexpired", () => {
    expect(announcementState({ published_at: "2027-01-01T00:00:00Z", expires_at: null }, now).key).toBe("live");
    expect(announcementState({ published_at: "2027-01-01T00:00:00Z", expires_at: "2027-01-21T23:59:59Z" }, now).key).toBe("live");
  });
  it("has ended once expired or withdrawn", () =>
    expect(announcementState({ published_at: "2027-01-01T00:00:00Z", expires_at: "2027-01-20T09:00:00Z" }, now)).toEqual({ key: "ended", badge: { label: "Ended", tone: "neutral" } }));
  it("is in the staff menu for announcements.manage, and Phase 4 items are live", () => {
    expect(STAFF_NAV.find((item) => item.path === "/announcements")).toMatchObject({ anyOf: ["announcements.manage"] });
    for (const path of ["/residents", "/check-in", "/allocations"]) expect(STAFF_NAV.find((item) => item.path === path)?.comingIn).toBeUndefined();
  });
});