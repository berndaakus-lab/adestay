import { describe, expect, it } from "vitest";
import { bedChoices, buildBedMap, daysOverlap, pickPeriod } from "@/lib/bed-map";
import { STAFF_NAV } from "@/lib/staff-nav";

// Phase 4, task 11: what each bed shows on the staff bed map for one period.
const period = { starts_on: "2027-01-10", ends_on: "2027-05-30" };
const roomTypes = [{ id: "t2", name: "Two in a room" }, { id: "t4", name: "Four in a room" }];
const rooms = [
  { id: "r10", label: "A10", block: "A", floor: "1", room_type_id: "t2", status: "active" },
  { id: "r2", label: "A2", block: "A", floor: null, room_type_id: "t4", status: "active" },
  { id: "r3", label: "B1", block: null, floor: null, room_type_id: "t2", status: "maintenance" },
];
const beds = [
  { id: "b1", room_id: "r10", label: "1", status: "active" },
  { id: "b2", room_id: "r10", label: "2", status: "active" },
  { id: "b3", room_id: "r2", label: "1", status: "active" },
  { id: "b4", room_id: "r2", label: "2", status: "active" },
  { id: "b5", room_id: "r2", label: "3", status: "maintenance" },
  { id: "b6", room_id: "r3", label: "1", status: "active" },
];
const reservations = [
  { id: "res1", status: "fulfilled", room_type_id: "t2", hold_expires_at: null, reference: "AS-0001", resident_id: "p1" },
  { id: "res2", status: "held", room_type_id: "t2", hold_expires_at: "2027-01-02T10:00:00Z", reference: "AS-0003", resident_id: "p2" },
  { id: "res3", status: "confirmed", room_type_id: "t4", hold_expires_at: null, reference: "AS-0002", resident_id: "p3" },
  { id: "res4", status: "confirmed", room_type_id: "t4", hold_expires_at: null, reference: "AS-0004", resident_id: "p4" },
];
const allocations = [
  { id: "a1", bed_id: "b1", reservation_id: "res1", resident_id: "p1", status: "occupied", stay: "[2027-01-10,2027-05-31)" },
  { id: "a4", bed_id: "b3", reservation_id: "res4", resident_id: "p4", status: "assigned", stay: "[2027-01-10,2027-05-31)" },
  // Ended or outside the period: ignored.
  { id: "a0", bed_id: "b2", reservation_id: "old", resident_id: "p9", status: "vacated", stay: "[2026-09-01,2027-01-01)" },
  { id: "a5", bed_id: "b4", reservation_id: "next", resident_id: "p8", status: "assigned", stay: "[2027-08-01,2027-12-01)" },
];
const blocks = [
  { id: "k1", bed_id: "b2", blocked: "[2027-02-01,2027-02-15)", reason: "Broken frame", released_at: null },
  { id: "k2", bed_id: "b4", blocked: "[2027-02-01,2027-02-15)", reason: "Old", released_at: "2027-01-01T00:00:00Z" },
];
const names = new Map([["p1", "Ama Mensah"], ["p3", "Kofi Boateng"], ["p4", "Esi Owusu"]]);

const map = buildBedMap({ period, rooms, beds, roomTypes, allocations, blocks, reservations, names });

describe("bed map", () => {
  it("orders rooms and beds naturally (A2 before A10)", () => {
    expect(map.rooms.map((r) => r.label)).toEqual(["A2", "A10", "B1"]);
    expect(map.rooms[1]).toMatchObject({ roomType: "Two in a room", place: "Block A · Floor 1" });
  });

  it("shows each bed's state for the period only", () => {
    const state = (bedId: string) => map.rooms.flatMap((r) => r.beds).find((b) => b.id === bedId)?.state;
    expect(state("b1")).toMatchObject({ kind: "occupied", student: "Ama Mensah", reference: "AS-0001" });
    expect(state("b2")).toEqual({ kind: "blocked", reason: "Broken frame", until: "2027-02-14" });
    expect(state("b3")).toMatchObject({ kind: "assigned", allocationId: "a4", student: "Esi Owusu" });
    expect(state("b4")).toEqual({ kind: "free" });
    expect(state("b5")).toEqual({ kind: "unavailable", reason: "Bed not in use" });
    expect(state("b6")).toEqual({ kind: "unavailable", reason: "Room not in use" });
    expect(map.counts).toEqual({ beds: 6, free: 1, assigned: 1, occupied: 1, blocked: 1 });
  });

  it("lists held and confirmed bookings without a bed, never checked-in ones", () => {
    expect(map.waiting.map((w) => w.reference)).toEqual(["AS-0002", "AS-0003"]);
    expect(map.waiting[1]).toMatchObject({ student: "Student", holdExpiresAt: "2027-01-02T10:00:00Z" });
    expect(map.waiting[0].holdExpiresAt).toBeNull();
  });

  it("hides names when the viewer cannot read residents", () => {
    const anonymous = buildBedMap({ period, rooms, beds, roomTypes, allocations, blocks, reservations, names: new Map() });
    expect(anonymous.rooms.flatMap((r) => r.beds).find((b) => b.id === "b1")?.state).toMatchObject({ student: "Student" });
  });

  it("offers beds of the booked room type first", () => {
    const freeBeds = [
      { id: "x", label: "B1 · Bed 1", roomTypeId: "t4" },
      { id: "y", label: "A10 · Bed 2", roomTypeId: "t2" },
    ];
    expect(bedChoices(freeBeds, "t2", roomTypes)).toEqual([
      { value: "y", label: "A10 · Bed 2", sameType: true },
      { value: "x", label: "B1 · Bed 1 (Four in a room)", sameType: false },
    ]);
  });

  it("compares inclusive day ranges", () => {
    expect(daysOverlap({ start: "2027-01-01", end: "2027-01-10" }, { start: "2027-01-10", end: "2027-02-01" })).toBe(true);
    expect(daysOverlap({ start: "2027-01-01", end: "2027-01-09" }, { start: "2027-01-10", end: "2027-02-01" })).toBe(false);
  });

  it("picks the running period, then the next, then the latest", () => {
    const periods = [
      { id: "p1", starts_on: "2026-09-01", ends_on: "2026-12-20" },
      { id: "p2", starts_on: "2027-01-10", ends_on: "2027-05-30" },
    ];
    expect(pickPeriod(periods, undefined, "2026-10-01")?.id).toBe("p1");
    expect(pickPeriod(periods, undefined, "2026-12-25")?.id).toBe("p2");
    expect(pickPeriod(periods, undefined, "2028-01-01")?.id).toBe("p2");
    expect(pickPeriod(periods, "p1", "2028-01-01")?.id).toBe("p1");
    expect(pickPeriod(periods, "unknown", "2026-10-01")?.id).toBe("p1");
    expect(pickPeriod([], undefined, "2026-10-01")).toBeNull();
  });

  it("is in the staff menu for allocations.read", () => {
    expect(STAFF_NAV.find((item) => item.path === "/allocations")).toMatchObject({ anyOf: ["allocations.read"] });
  });
});
