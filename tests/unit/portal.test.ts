import { describe, expect, it } from "vitest";
import { bedLabel, isOpenStay, stayTimeline, type MyStay } from "@/lib/portal";

// Phase 4, task 15: the student's booking progress.
const base: MyStay = {
  booking_request_id: "r1", reference: "HA-AAAAA1", request_status: "submitted", submitted_at: "2026-08-01T10:00:00Z", decided_at: null,
  room_type_name: "2 in a room", period_name: "2026/27", period_starts_on: "2026-09-01", period_ends_on: "2027-07-31",
  quoted_amount_minor: 450000, quoted_deposit_minor: 100000, currency: "GHS",
  reservation_status: null, hold_expires_at: null, confirmed_at: null, allocation_status: null,
  room_label: null, room_block: null, room_floor: null, bed_label: null, checked_in_at: null, checked_out_at: null,
};
const states = (stay: MyStay) => stayTimeline(stay).map((s) => `${s.label}:${s.state}`);

describe("student booking timeline", () => {
  it("waits for approval after sending", () =>
    expect(states(base)).toEqual(["Request sent:done", "Approved and held:current", "Place confirmed:upcoming", "Bed assigned:upcoming", "Checked in:upcoming"]));

  it("shows the bed once assigned to a held place", () => {
    const stay = { ...base, request_status: "approved", reservation_status: "held", hold_expires_at: "2026-08-05T10:00:00Z", allocation_status: "assigned", room_label: "A101", room_block: "Block A", room_floor: "1", bed_label: "A" };
    expect(states(stay)).toEqual(["Request sent:done", "Approved and held:done", "Place confirmed:current", "Bed assigned:done", "Checked in:upcoming"]);
    expect(stayTimeline(stay).find((s) => s.key === "bed")?.detail).toBe("Room A101, Bed A (Block A, Floor 1)");
  });

  it("adds check-out once checked in", () => {
    const stay = { ...base, request_status: "approved", reservation_status: "fulfilled", confirmed_at: "2026-08-02T00:00:00Z", allocation_status: "occupied", room_label: "A101", bed_label: "A", checked_in_at: "2026-09-01T09:00:00Z" };
    expect(states(stay).slice(-2)).toEqual(["Checked in:done", "Checked out:current"]);
  });

  it("marks where a booking stopped", () => {
    expect(states({ ...base, request_status: "rejected" })[1]).toBe("Not approved:stopped");
    expect(states({ ...base, request_status: "approved", reservation_status: "expired" })[2]).toBe("Hold expired:stopped");
  });

  it("treats rejected, ended and checked-out bookings as not current", () => {
    expect(isOpenStay(base)).toBe(true);
    expect(isOpenStay({ ...base, request_status: "rejected" })).toBe(false);
    expect(isOpenStay({ ...base, reservation_status: "cancelled" })).toBe(false);
    expect(isOpenStay({ ...base, allocation_status: "vacated" })).toBe(false);
  });

  it("labels a bed without block or floor", () => expect(bedLabel({ room_label: "B2", room_block: null, room_floor: null, bed_label: "1" })).toBe("Room B2, Bed 1"));
});