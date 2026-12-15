import type { Metadata } from "next";
import Link from "next/link";
import { BedDouble } from "lucide-react";
import { EmptyState } from "@/components/empty-state";
import { HoldTimer } from "@/components/staff/bookings/hold-timer";
import { AssignBedDialog, MoveBedDialog, ReleaseBedDialog } from "@/components/staff/allocations/bed-actions";
import { StatusBadge } from "@/components/status-badge";
import { Button } from "@/components/ui/button";
import { Label } from "@/components/ui/label";
import { todayIso } from "@/lib/booking-review";
import { bedChoices, buildBedMap, pickPeriod, type BedState } from "@/lib/bed-map";
import { formatDay } from "@/lib/inventory-display";
import { hasPermission } from "@/lib/permissions";
import { firstParam } from "@/lib/search-params";
import { assignBed, moveBed, releaseBed } from "@/lib/server/actions/allocation-actions";
import { requireStaffPage } from "@/lib/server/staff-page";
import { createSupabaseServerClient } from "@/lib/server/supabase/server";
import { reservationStatus, type ReservationStatus, type StatusStyle } from "@/lib/status";

export const metadata: Metadata = { title: "Bed allocation" };

const BED_BADGE: Record<BedState["kind"], StatusStyle> = {
  free: { label: "Free", tone: "success" },
  assigned: { label: "Assigned", tone: "info" },
  occupied: { label: "Checked in", tone: "neutral" },
  blocked: { label: "Blocked", tone: "warning" },
  unavailable: { label: "Not in use", tone: "neutral" },
};

export default async function AllocationsPage({ params, searchParams }: PageProps<"/t/[tenantSlug]/allocations">) {
  const { tenantSlug } = await params;
  const access = await requireStaffPage(tenantSlug, "/allocations", ["allocations.read"]);
  const query = await searchParams;
  const canManage = hasPermission(access, "allocations.manage");
  const canSeeStudents = hasPermission(access, "residents.read");
  const canBlock = hasPermission(access, "inventory.manage");
  const base = `/t/${access.slug}/allocations`;

  const db = await createSupabaseServerClient();
  const periods = await db
    .from("booking_periods")
    .select("id, name, starts_on, ends_on, status")
    .eq("tenant_id", access.tenantId)
    .neq("status", "archived")
    .order("starts_on");
  if (periods.error) throw new Error(`Could not load periods (${periods.error.code})`);
  const period = pickPeriod(periods.data ?? [], firstParam(query.period), todayIso());

  if (!period) {
    return (
      <>
        <Heading />
        <EmptyState icon={<BedDouble />} title="No booking periods yet" description="Add a booking period under Rooms & beds before assigning beds." />
      </>
    );
  }

  const [rooms, beds, types, allocations, blocks, reservations] = await Promise.all([
    db.from("rooms").select("id, label, block, floor, room_type_id, status").eq("tenant_id", access.tenantId).neq("status", "retired"),
    db.from("beds").select("id, room_id, label, status").eq("tenant_id", access.tenantId).neq("status", "retired"),
    db.from("room_types").select("id, name").eq("tenant_id", access.tenantId),
    db.from("bed_allocations").select("id, bed_id, reservation_id, resident_id, status, stay").eq("tenant_id", access.tenantId).in("status", ["assigned", "occupied"]),
    db.from("bed_blocks").select("id, bed_id, blocked, reason, released_at").eq("tenant_id", access.tenantId).is("released_at", null),
    db
      .from("reservations")
      .select("id, status, room_type_id, hold_expires_at, booking_requests(reference, resident_id)")
      .eq("tenant_id", access.tenantId)
      .eq("booking_period_id", period.id)
      .in("status", ["held", "confirmed", "fulfilled"]),
  ]);
  for (const result of [rooms, beds, types, allocations, blocks, reservations]) {
    if (result.error) throw new Error(`Could not load the bed map (${result.error.code})`);
  }

  const bookings = (reservations.data ?? []).map((r) => {
    const request = (Array.isArray(r.booking_requests) ? r.booking_requests[0] : r.booking_requests) as { reference: string; resident_id: string } | null;
    return { id: r.id, status: r.status, room_type_id: r.room_type_id, hold_expires_at: r.hold_expires_at, reference: request?.reference ?? "Booking", resident_id: request?.resident_id ?? "" };
  });
  const residentIds = [...new Set([...bookings.map((b) => b.resident_id), ...(allocations.data ?? []).map((a) => a.resident_id)].filter(Boolean))];
  const students = canSeeStudents && residentIds.length
    ? await db.from("residents").select("id, full_name").eq("tenant_id", access.tenantId).in("id", residentIds)
    : { data: [] as { id: string; full_name: string }[], error: null };
  if (students.error) throw new Error(`Could not load the bed map (${students.error.code})`);

  const map = buildBedMap({
    period,
    rooms: rooms.data ?? [],
    beds: beds.data ?? [],
    roomTypes: types.data ?? [],
    allocations: allocations.data ?? [],
    blocks: blocks.data ?? [],
    reservations: bookings,
    names: new Map((students.data ?? []).map((s) => [s.id, s.full_name])),
  });
  const roomTypes = types.data ?? [];
  const assign = assignBed.bind(null, access.slug);
  const move = moveBed.bind(null, access.slug);
  const release = releaseBed.bind(null, access.slug);

  return (
    <>
      <Heading />

      <form method="get" action={base} className="flex flex-wrap items-end gap-2">
        <div className="flex min-w-48 flex-1 flex-col gap-2 sm:max-w-xs">
          <Label htmlFor="bed-map-period">Booking period</Label>
          <select
            id="bed-map-period"
            name="period"
            defaultValue={period.id}
            className="h-11 w-full rounded-sm border border-input bg-card px-3 text-sm text-foreground focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring"
          >
            {(periods.data ?? []).map((p) => (
              <option key={p.id} value={p.id}>{p.name}</option>
            ))}
          </select>
        </div>
        <Button type="submit" variant="outline">Show</Button>
      </form>

      <p className="text-sm text-muted-strong">
        {formatDay(period.starts_on)} to {formatDay(period.ends_on)} ·{" "}
        <span className="tabular-nums">
          {map.counts.free} free, {map.counts.assigned} assigned, {map.counts.occupied} checked in, {map.counts.blocked} blocked of {map.counts.beds} beds
        </span>
      </p>

      <section className="rounded-lg border border-border bg-card p-4 md:p-6" aria-labelledby="waiting-heading">
        <h2 id="waiting-heading" className="text-2xl">Waiting for a bed <span className="tabular-nums">({map.waiting.length})</span></h2>
        {map.waiting.length ? (
          <ul className="mt-4 flex flex-col divide-y divide-border">
            {map.waiting.map((w) => (
              <li key={w.reservationId} className="flex flex-col gap-3 py-3 sm:flex-row sm:items-center sm:justify-between">
                <div className="flex flex-col gap-1 text-sm">
                  <span className="flex flex-wrap items-center gap-2">
                    <span className="font-mono font-semibold">{w.reference}</span>
                    <StatusBadge status={reservationStatus[w.status as ReservationStatus]} />
                  </span>
                  {canSeeStudents ? <span className="font-medium break-words">{w.student}</span> : null}
                  <span className="text-muted-foreground">{w.roomType}</span>
                  {w.holdExpiresAt ? <HoldTimer expiresAt={w.holdExpiresAt} /> : null}
                </div>
                {canManage ? (
                  <AssignBedDialog action={assign} reservationId={w.reservationId} reference={w.reference} choices={bedChoices(map.freeBeds, w.roomTypeId, roomTypes)} />
                ) : null}
              </li>
            ))}
          </ul>
        ) : (
          <p className="mt-2 text-sm text-muted-foreground">Every held or confirmed booking in this period has a bed.</p>
        )}
      </section>

      {map.rooms.length ? (
        <div className="grid gap-4 lg:grid-cols-2">
          {map.rooms.map((room) => (
            <section key={room.id} className="rounded-lg border border-border bg-card p-4" aria-labelledby={`room-${room.id}`}>
              <div className="flex flex-wrap items-baseline justify-between gap-2">
                <h2 id={`room-${room.id}`} className="text-xl">Room {room.label}</h2>
                <span className="text-sm text-muted-foreground">{[room.roomType, room.place].filter(Boolean).join(" · ")}</span>
              </div>
              <ul className="mt-3 flex flex-col divide-y divide-border">
                {room.beds.map((bed) => (
                  <li key={bed.id} className="flex flex-col gap-2 py-3 sm:flex-row sm:items-start sm:justify-between">
                    <div className="flex flex-col gap-1 text-sm">
                      <span className="flex flex-wrap items-center gap-2">
                        <span className="font-semibold">Bed {bed.label}</span>
                        <StatusBadge status={BED_BADGE[bed.state.kind]} />
                      </span>
                      <BedDetail state={bed.state} canSeeStudents={canSeeStudents} />
                    </div>
                    {canManage && (bed.state.kind === "assigned" || bed.state.kind === "occupied") ? (
                      <div className="flex flex-wrap gap-2">
                        <MoveBedDialog
                          action={move}
                          allocationId={bed.state.allocationId}
                          student={canSeeStudents ? bed.state.student : "this student"}
                          occupied={bed.state.kind === "occupied"}
                          choices={bedChoices(map.freeBeds, room.roomTypeId, roomTypes)}
                        />
                        {bed.state.kind === "assigned" ? (
                          <ReleaseBedDialog action={release} allocationId={bed.state.allocationId} student={canSeeStudents ? bed.state.student : "this student"} />
                        ) : null}
                      </div>
                    ) : null}
                    {canBlock && (bed.state.kind === "free" || bed.state.kind === "blocked") ? (
                      <Button asChild variant="ghost">
                        <Link href={`/t/${access.slug}/inventory/rooms/${room.id}`}>{bed.state.kind === "free" ? "Block" : "Manage block"}</Link>
                      </Button>
                    ) : null}
                  </li>
                ))}
              </ul>
            </section>
          ))}
        </div>
      ) : (
        <EmptyState icon={<BedDouble />} title="No rooms yet" description="Add rooms and beds under Rooms & beds." />
      )}
    </>
  );
}

function Heading() {
  return (
    <div>
      <p className="eyebrow mb-3">Residents</p>
      <h1 className="text-4xl">Bed allocation</h1>
    </div>
  );
}

function BedDetail({ state, canSeeStudents }: { state: BedState; canSeeStudents: boolean }) {
  if (state.kind === "assigned" || state.kind === "occupied") {
    return (
      <span className="text-muted-foreground break-words">
        {canSeeStudents ? `${state.student} · ` : ""}
        {state.reference ? <span className="font-mono">{state.reference}</span> : null}
      </span>
    );
  }
  if (state.kind === "blocked") return <span className="text-muted-foreground break-words">{state.reason}{state.until ? ` · until ${formatDay(state.until)}` : ""}</span>;
  if (state.kind === "unavailable") return <span className="text-muted-foreground">{state.reason}</span>;
  return null;
}
