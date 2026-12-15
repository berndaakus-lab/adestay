import { parseDayRange } from "@/lib/inventory-display";

/**
 * Bed map for one booking period (Phase 4, task 11; P4-G: a list grouped by room, no grid).
 * Pure: the page loads the rows under RLS, this decides what each bed shows.
 */
export interface MapRoom { id: string; label: string; block: string | null; floor: string | null; room_type_id: string; status: string }
export interface MapBed { id: string; room_id: string; label: string; status: string }
export interface MapAllocation { id: string; bed_id: string; reservation_id: string; resident_id: string; status: string; stay: string }
export interface MapBlock { id: string; bed_id: string; blocked: string; reason: string; released_at: string | null }
export interface MapReservation { id: string; status: string; room_type_id: string; hold_expires_at: string | null; reference: string; resident_id: string }

export type BedState =
  | { kind: "free" }
  | { kind: "blocked"; reason: string; until: string | null }
  | { kind: "assigned" | "occupied"; allocationId: string; reservationId: string; student: string; reference: string | null }
  | { kind: "unavailable"; reason: string };

export interface BedLine { id: string; label: string; state: BedState }
export interface RoomLine { id: string; label: string; place: string | null; roomTypeId: string; roomType: string; beds: BedLine[] }
export interface WaitingLine { reservationId: string; reference: string; student: string; roomTypeId: string; roomType: string; status: string; holdExpiresAt: string | null }
export interface BedOption { id: string; label: string; roomTypeId: string }

export interface BedMap {
  rooms: RoomLine[];
  waiting: WaitingLine[];
  /** Beds free for the whole period, for the assign and move dialogs. */
  freeBeds: BedOption[];
  counts: { beds: number; free: number; assigned: number; occupied: number; blocked: number };
}

/** True when two [start, end] day ranges share at least one day. */
export function daysOverlap(a: { start: string; end: string }, b: { start: string; end: string }): boolean {
  return a.start <= b.end && b.start <= a.end;
}

export function buildBedMap(input: {
  period: { starts_on: string; ends_on: string };
  rooms: MapRoom[];
  beds: MapBed[];
  roomTypes: { id: string; name: string }[];
  allocations: MapAllocation[];
  blocks: MapBlock[];
  reservations: MapReservation[];
  /** Resident id → name; empty when the viewer lacks residents.read. */
  names: Map<string, string>;
}): BedMap {
  const period = { start: input.period.starts_on, end: input.period.ends_on };
  const typeName = (id: string) => input.roomTypes.find((t) => t.id === id)?.name ?? "Room type";
  const student = (id: string) => input.names.get(id) ?? "Student";
  const reservationById = new Map(input.reservations.map((r) => [r.id, r]));

  const live = input.allocations.filter((a) => {
    const stay = parseDayRange(a.stay);
    return (a.status === "assigned" || a.status === "occupied") && stay !== null && daysOverlap(stay, period);
  });
  const blocks = input.blocks.filter((b) => {
    const range = parseDayRange(b.blocked);
    return !b.released_at && range !== null && daysOverlap(range, period);
  });

  const counts = { beds: 0, free: 0, assigned: 0, occupied: 0, blocked: 0 };
  const freeBeds: BedOption[] = [];
  const rooms = [...input.rooms]
    .sort((a, b) => a.label.localeCompare(b.label, "en", { numeric: true }))
    .map((room): RoomLine => {
      const beds = input.beds
        .filter((bed) => bed.room_id === room.id)
        .sort((a, b) => a.label.localeCompare(b.label, "en", { numeric: true }))
        .map((bed): BedLine => {
          counts.beds += 1;
          const allocation = live.find((a) => a.bed_id === bed.id);
          if (allocation) {
            const kind = allocation.status === "occupied" ? "occupied" : "assigned";
            counts[kind] += 1;
            return {
              id: bed.id,
              label: bed.label,
              state: {
                kind,
                allocationId: allocation.id,
                reservationId: allocation.reservation_id,
                student: student(allocation.resident_id),
                reference: reservationById.get(allocation.reservation_id)?.reference ?? null,
              },
            };
          }
          const block = blocks.find((b) => b.bed_id === bed.id);
          if (block) {
            counts.blocked += 1;
            return { id: bed.id, label: bed.label, state: { kind: "blocked", reason: block.reason, until: parseDayRange(block.blocked)?.end ?? null } };
          }
          if (room.status !== "active" || bed.status !== "active") {
            return { id: bed.id, label: bed.label, state: { kind: "unavailable", reason: bed.status === "active" ? "Room not in use" : "Bed not in use" } };
          }
          counts.free += 1;
          freeBeds.push({ id: bed.id, label: `${room.label} · Bed ${bed.label}`, roomTypeId: room.room_type_id });
          return { id: bed.id, label: bed.label, state: { kind: "free" } };
        });
      const place = [room.block ? `Block ${room.block}` : null, room.floor ? `Floor ${room.floor}` : null].filter(Boolean).join(" · ") || null;
      return { id: room.id, label: room.label, place, roomTypeId: room.room_type_id, roomType: typeName(room.room_type_id), beds };
    });

  const allocated = new Set(live.map((a) => a.reservation_id));
  const waiting = input.reservations
    .filter((r) => (r.status === "held" || r.status === "confirmed") && !allocated.has(r.id))
    .map((r) => ({
      reservationId: r.id,
      reference: r.reference,
      student: student(r.resident_id),
      roomTypeId: r.room_type_id,
      roomType: typeName(r.room_type_id),
      status: r.status,
      holdExpiresAt: r.status === "held" ? r.hold_expires_at : null,
    }))
    .sort((a, b) => a.reference.localeCompare(b.reference));

  return { rooms, waiting, freeBeds, counts };
}

/** Free beds of the booked room type first; others follow and need an override reason. */
export function bedChoices(freeBeds: BedOption[], roomTypeId: string, roomTypes: { id: string; name: string }[]) {
  const name = (id: string) => roomTypes.find((t) => t.id === id)?.name ?? "Room type";
  const same = freeBeds.filter((b) => b.roomTypeId === roomTypeId);
  const other = freeBeds.filter((b) => b.roomTypeId !== roomTypeId);
  return [
    ...same.map((b) => ({ value: b.id, label: b.label, sameType: true })),
    ...other.map((b) => ({ value: b.id, label: `${b.label} (${name(b.roomTypeId)})`, sameType: false })),
  ];
}

/** The period to show: the one asked for, else the one running today, else the next, else the latest. */
export function pickPeriod<P extends { id: string; starts_on: string; ends_on: string }>(periods: P[], requested: string | undefined, today: string): P | null {
  if (!periods.length) return null;
  const asked = requested ? periods.find((p) => p.id === requested) : undefined;
  if (asked) return asked;
  const byStart = [...periods].sort((a, b) => a.starts_on.localeCompare(b.starts_on));
  return (
    byStart.find((p) => p.starts_on <= today && today <= p.ends_on) ??
    byStart.find((p) => p.starts_on > today) ??
    byStart[byStart.length - 1]
  );
}