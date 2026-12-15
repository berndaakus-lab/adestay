/**
 * Student portal (Phase 4, task 15). `my_stays` returns the student's own bookings; this turns one
 * into the steps the overview shows. Pure, so it is unit-tested.
 */
export interface MyStay {
  booking_request_id: string;
  reference: string;
  request_status: string;
  submitted_at: string;
  decided_at: string | null;
  room_type_name: string;
  period_name: string;
  period_starts_on: string;
  period_ends_on: string;
  quoted_amount_minor: number;
  quoted_deposit_minor: number;
  currency: string;
  reservation_status: string | null;
  hold_expires_at: string | null;
  confirmed_at: string | null;
  allocation_status: string | null;
  room_label: string | null;
  room_block: string | null;
  room_floor: string | null;
  bed_label: string | null;
  checked_in_at: string | null;
  checked_out_at: string | null;
}

export type StepState = "done" | "current" | "upcoming" | "stopped";
export interface Step { key: string; label: string; state: StepState; detail?: string }

const CLOSED_REQUEST: Record<string, string> = {
  rejected: "Not approved",
  cancelled: "Cancelled",
  withdrawn: "Withdrawn",
  expired: "Expired",
};
const ENDED_RESERVATION: Record<string, string> = {
  expired: "Hold expired",
  cancelled: "Cancelled",
  released: "Released",
};

/** Open stays first (the one that matters now), then the rest newest first, as my_stays orders them. */
export function isOpenStay(stay: MyStay): boolean {
  if (CLOSED_REQUEST[stay.request_status]) return false;
  if (stay.reservation_status && ENDED_RESERVATION[stay.reservation_status]) return false;
  return stay.allocation_status !== "vacated";
}

export function stayTimeline(stay: MyStay): Step[] {
  const stopped = CLOSED_REQUEST[stay.request_status] ?? (stay.reservation_status ? ENDED_RESERVATION[stay.reservation_status] : undefined);
  const reached = {
    sent: true,
    approved: stay.reservation_status !== null || stay.request_status === "approved",
    confirmed: stay.reservation_status === "confirmed" || stay.reservation_status === "fulfilled" || stay.confirmed_at !== null,
    bed: stay.bed_label !== null && (stay.allocation_status === "assigned" || stay.allocation_status === "occupied" || stay.allocation_status === "vacated"),
    in: stay.checked_in_at !== null,
    out: stay.checked_out_at !== null,
  };
  const steps: { key: keyof typeof reached; label: string; detail?: string }[] = [
    { key: "sent", label: "Request sent" },
    { key: "approved", label: "Approved and held" },
    { key: "confirmed", label: "Place confirmed" },
    { key: "bed", label: "Bed assigned", detail: stay.bed_label ? bedLabel(stay) : undefined },
    { key: "in", label: "Checked in" },
    { key: "out", label: "Checked out" },
  ];
  const firstMissing = steps.findIndex((s) => !reached[s.key]);
  return steps
    .filter((s) => s.key !== "out" || reached.in)
    .map((s, index) => {
      const done = reached[s.key];
      if (done) return { key: s.key, label: s.label, state: "done" as const, detail: s.detail };
      if (stopped && index === firstMissing) return { key: s.key, label: stopped, state: "stopped" as const };
      if (stopped) return { key: s.key, label: s.label, state: "upcoming" as const };
      return { key: s.key, label: s.label, state: index === firstMissing ? ("current" as const) : ("upcoming" as const), detail: s.detail };
    });
}

export function bedLabel(stay: Pick<MyStay, "room_label" | "room_block" | "room_floor" | "bed_label">): string {
  const where = [stay.room_block, stay.room_floor ? `Floor ${stay.room_floor}` : null].filter(Boolean).join(", ");
  return `Room ${stay.room_label ?? "?"}, Bed ${stay.bed_label ?? "?"}${where ? ` (${where})` : ""}`;
}
