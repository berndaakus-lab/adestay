import { describe, expect, it } from "vitest";
import { addDays, deskLists } from "@/lib/check-in";

// Phase 4, task 13: who appears on the check-in screen.
const row = (id: string, status: string, stay: string, bed = "Room A1 · Bed 1") => ({ id, status, stay, resident_id: `p-${id}`, bed, reference: null });

describe("check-in lists", () => {
  const today = "2027-01-20";
  const { arrivals, inResidence } = deskLists(
    [
      row("future", "assigned", "[2027-03-01,2027-06-01)"),
      row("soon", "assigned", "[2027-01-25,2027-06-01)"),
      row("late", "assigned", "[2027-01-10,2027-06-01)"),
      row("recent", "assigned", "[2027-01-15,2027-06-01)"),
      row("in", "occupied", "[2027-01-01,2027-06-01)"),
      row("leaving", "occupied", "[2026-09-01,2027-01-25)"),
      row("broken", "assigned", "not a range"),
    ],
    today,
  );

  it("lists arrivals within 7 days or already due, earliest first", () => {
    expect(arrivals.map((a) => a.id)).toEqual(["late", "recent", "soon"]);
    expect(arrivals.find((a) => a.id === "soon")).toMatchObject({ early: true, canNoShow: false });
  });

  it("allows a no-show from 7 days after the stay starts (D-5)", () => {
    expect(arrivals.find((a) => a.id === "late")).toMatchObject({ noShowFrom: "2027-01-17", canNoShow: true, early: false });
    expect(arrivals.find((a) => a.id === "recent")).toMatchObject({ noShowFrom: "2027-01-22", canNoShow: false });
  });

  it("lists checked-in students, those leaving soonest first", () => {
    expect(inResidence.map((s) => s.id)).toEqual(["leaving", "in"]);
    expect(inResidence[0]).toMatchObject({ ends: "2027-01-24", leavingSoon: true });
    expect(inResidence[1].leavingSoon).toBe(false);
  });

  it("adds days across month ends", () => expect(addDays("2027-01-28", 7)).toBe("2027-02-04"));
});