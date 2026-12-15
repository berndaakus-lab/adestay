import type { Metadata } from "next";
import Link from "next/link";
import { DoorOpen } from "lucide-react";
import { EmptyState } from "@/components/empty-state";
import { CheckInDialog, CheckOutDialog, NoShowDialog } from "@/components/staff/check-in/desk-actions";
import { todayIso } from "@/lib/booking-review";
import { deskLists, LOOK_AHEAD_DAYS, type DeskAllocation } from "@/lib/check-in";
import { formatDay } from "@/lib/inventory-display";
import { hasPermission } from "@/lib/permissions";
import { checkInStudent, checkOutStudent, markNoShow } from "@/lib/server/actions/allocation-actions";
import { requireStaffPage } from "@/lib/server/staff-page";
import { createSupabaseServerClient } from "@/lib/server/supabase/server";

export const metadata: Metadata = { title: "Check-in" };

type Joined<T> = T | T[] | null;
const one = <T,>(value: Joined<T>): T | null => (Array.isArray(value) ? (value[0] ?? null) : value);

export default async function CheckInPage({ params }: PageProps<"/t/[tenantSlug]/check-in">) {
  const { tenantSlug } = await params;
  const access = await requireStaffPage(tenantSlug, "/check-in", ["checkin.manage"]);
  const canSeeStudents = hasPermission(access, "residents.read");
  const isAdmin = access.role === "hostel_admin";
  const today = todayIso();

  const db = await createSupabaseServerClient();
  const result = await db
    .from("bed_allocations")
    .select("id, status, stay, resident_id, beds(label, rooms(label)), reservations(booking_requests(reference))")
    .eq("tenant_id", access.tenantId)
    .in("status", ["assigned", "occupied"])
    .limit(1000);
  if (result.error) throw new Error(`Could not load arrivals (${result.error.code})`);

  const rows: DeskAllocation[] = (result.data ?? []).map((a) => {
    const bed = one(a.beds as Joined<{ label: string; rooms: Joined<{ label: string }> }>);
    const room = one(bed?.rooms ?? null);
    const reservation = one(a.reservations as Joined<{ booking_requests: Joined<{ reference: string }> }>);
    return {
      id: a.id,
      status: a.status,
      stay: a.stay as string,
      resident_id: a.resident_id,
      bed: `${room ? `Room ${room.label}` : "Room"} · Bed ${bed?.label ?? ""}`,
      reference: one(reservation?.booking_requests ?? null)?.reference ?? null,
    };
  });
  const { arrivals, inResidence } = deskLists(rows, today);

  const ids = [...new Set([...arrivals, ...inResidence].map((r) => r.resident_id))];
  const students = canSeeStudents && ids.length
    ? await db.from("residents").select("id, full_name").eq("tenant_id", access.tenantId).in("id", ids)
    : { data: [] as { id: string; full_name: string }[], error: null };
  if (students.error) throw new Error(`Could not load arrivals (${students.error.code})`);
  const name = (id: string) => students.data?.find((s) => s.id === id)?.full_name ?? "Student";
  const residentLink = (id: string) =>
    canSeeStudents ? (
      <Link href={`/t/${access.slug}/residents/${id}`} className="font-semibold break-words text-primary underline decoration-brass underline-offset-4">{name(id)}</Link>
    ) : (
      <span className="font-semibold">Student</span>
    );

  const checkIn = checkInStudent.bind(null, access.slug);
  const checkOut = checkOutStudent.bind(null, access.slug);
  const noShow = markNoShow.bind(null, access.slug);

  return (
    <>
      <div>
        <p className="eyebrow mb-3">Operations</p>
        <h1 className="text-4xl">Check-in</h1>
      </div>

      <section className="rounded-lg border border-border bg-card p-4 md:p-6" aria-labelledby="arrivals-heading">
        <h2 id="arrivals-heading" className="text-2xl">Arriving <span className="tabular-nums">({arrivals.length})</span></h2>
        <p className="text-sm text-muted-foreground">Students with a bed whose stay starts within {LOOK_AHEAD_DAYS} days, or has started.</p>
        {arrivals.length ? (
          <ul className="mt-3 flex flex-col divide-y divide-border">
            {arrivals.map((a) => (
              <li key={a.id} className="flex flex-col gap-3 py-3 sm:flex-row sm:items-start sm:justify-between">
                <div className="flex flex-col gap-1 text-sm">
                  {residentLink(a.resident_id)}
                  <span>{a.bed}{a.reference ? <> · <span className="font-mono">{a.reference}</span></> : null}</span>
                  <span className={a.early ? "text-muted-foreground" : "font-semibold text-warning"}>
                    {a.early ? `Arrives ${formatDay(a.starts)}` : `Expected since ${formatDay(a.starts)}`}
                  </span>
                </div>
                <div className="flex flex-wrap gap-2">
                  <CheckInDialog action={checkIn} allocationId={a.id} student={canSeeStudents ? name(a.resident_id) : "the student"} isAdmin={isAdmin} />
                  {a.canNoShow ? (
                    <NoShowDialog action={noShow} allocationId={a.id} student={canSeeStudents ? name(a.resident_id) : "the student"} />
                  ) : !a.early ? (
                    <span className="self-center text-xs text-muted-foreground">No-show from {formatDay(a.noShowFrom)}</span>
                  ) : null}
                </div>
              </li>
            ))}
          </ul>
        ) : (
          <EmptyState icon={<DoorOpen />} title="No one is due to arrive" description="Students appear here once they have a bed and their stay is about to start." />
        )}
      </section>

      <section className="rounded-lg border border-border bg-card p-4 md:p-6" aria-labelledby="residence-heading">
        <h2 id="residence-heading" className="text-2xl">In residence <span className="tabular-nums">({inResidence.length})</span></h2>
        {inResidence.length ? (
          <ul className="mt-3 flex flex-col divide-y divide-border">
            {inResidence.map((s) => (
              <li key={s.id} className="flex flex-col gap-3 py-3 sm:flex-row sm:items-start sm:justify-between">
                <div className="flex flex-col gap-1 text-sm">
                  {residentLink(s.resident_id)}
                  <span>{s.bed}</span>
                  <span className={s.leavingSoon ? "font-semibold text-warning" : "text-muted-foreground"}>Stay ends {formatDay(s.ends)}</span>
                </div>
                <CheckOutDialog action={checkOut} allocationId={s.id} student={canSeeStudents ? name(s.resident_id) : "the student"} />
              </li>
            ))}
          </ul>
        ) : (
          <p className="mt-2 text-sm text-muted-foreground">No one is checked in.</p>
        )}
      </section>
    </>
  );
}
