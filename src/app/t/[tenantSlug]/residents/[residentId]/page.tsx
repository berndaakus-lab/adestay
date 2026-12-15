import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { BlockResidentDialog, EditResidentDialog, EditSensitiveDialog, type ResidentSensitive } from "@/components/staff/residents/resident-forms";
import { StatusBadge } from "@/components/status-badge";
import { formatDay, parseDayRange } from "@/lib/inventory-display";
import { hasPermission } from "@/lib/permissions";
import { setResidentBlocked, updateResident, updateResidentSensitive } from "@/lib/server/actions/allocation-actions";
import { formatEmailDate } from "@/lib/server/email/booking-templates";
import { requireStaffPage } from "@/lib/server/staff-page";
import { createSupabaseServerClient } from "@/lib/server/supabase/server";
import {
  bedAllocationStatus,
  bookingRequestStatus,
  residentStatus,
  type BedAllocationStatus,
  type BookingRequestStatus,
  type ResidentStatus,
} from "@/lib/status";

export const metadata: Metadata = { title: "Resident" };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const GENDER_LABEL: Record<string, string> = { female: "Female", male: "Male", undisclosed: "Prefers not to say" };

export default async function ResidentPage({ params }: PageProps<"/t/[tenantSlug]/residents/[residentId]">) {
  const { tenantSlug, residentId } = await params;
  const access = await requireStaffPage(tenantSlug, "/residents", ["residents.read"]);
  if (!UUID.test(residentId)) notFound();
  const canManage = hasPermission(access, "residents.manage");
  const canSeeSensitive = hasPermission(access, "residents.read_sensitive");
  const canSeeBookings = hasPermission(access, "bookings.read");
  const canSeeBeds = hasPermission(access, "allocations.read");

  const db = await createSupabaseServerClient();
  const { data: resident, error } = await db
    .from("residents")
    .select("id, full_name, email, phone_e164, institution, programme, level, status, blocked_reason, created_at")
    .eq("tenant_id", access.tenantId)
    .eq("id", residentId)
    .maybeSingle();
  if (error) throw new Error(`Could not load the resident (${error.code})`);
  if (!resident) notFound();

  const [sensitive, requests, allocations] = await Promise.all([
    canSeeSensitive ? db.rpc("get_resident_sensitive", { p_resident_id: resident.id }).maybeSingle() : Promise.resolve({ data: null, error: null }),
    canSeeBookings
      ? db
          .from("booking_requests")
          .select("id, reference, status, submitted_at, room_types(name), booking_periods(name)")
          .eq("tenant_id", access.tenantId)
          .eq("resident_id", resident.id)
          .order("submitted_at", { ascending: false })
          .limit(20)
      : Promise.resolve({ data: [], error: null }),
    canSeeBeds
      ? db
          .from("bed_allocations")
          .select("id, status, stay, checked_in_at, checked_out_at, beds(label, rooms(label))")
          .eq("tenant_id", access.tenantId)
          .eq("resident_id", resident.id)
          .order("assigned_at", { ascending: false })
          .limit(20)
      : Promise.resolve({ data: [], error: null }),
  ]);
  for (const result of [sensitive, requests, allocations]) {
    if (result.error) throw new Error(`Could not load the resident (${result.error.code})`);
  }
  const privateDetails = sensitive.data as (ResidentSensitive & { resident_id: string }) | null;
  const one = <T,>(value: T | T[] | null | undefined): T | null => (Array.isArray(value) ? (value[0] ?? null) : (value ?? null));

  return (
    <>
      <div>
        <p className="eyebrow mb-3">
          <Link href={`/t/${access.slug}/residents`} className="underline decoration-brass underline-offset-4">Residents</Link>
        </p>
        <div className="flex flex-wrap items-center gap-3">
          <h1 className="text-4xl break-words">{resident.full_name}</h1>
          <StatusBadge status={residentStatus[resident.status as ResidentStatus]} />
        </div>
        {resident.status === "blocked" && resident.blocked_reason ? (
          <p className="mt-2 text-sm text-danger">Blocked: {resident.blocked_reason}</p>
        ) : null}
      </div>

      <section className="rounded-lg border border-border bg-card p-4 md:p-6" aria-labelledby="details-heading">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <h2 id="details-heading" className="text-2xl">Details</h2>
          {canManage ? (
            <div className="flex flex-wrap gap-2">
              <EditResidentDialog action={updateResident.bind(null, access.slug)} resident={resident} />
              <BlockResidentDialog
                action={setResidentBlocked.bind(null, access.slug)}
                residentId={resident.id}
                name={resident.full_name}
                blocked={resident.status === "blocked"}
              />
            </div>
          ) : null}
        </div>
        <dl className="mt-4 grid gap-x-6 gap-y-3 text-sm sm:grid-cols-2">
          <Detail label="Phone" value={resident.phone_e164} />
          <Detail label="Email" value={resident.email} />
          <Detail label="Institution" value={resident.institution} />
          <Detail label="Programme" value={resident.programme} />
          <Detail label="Level" value={resident.level} />
          <Detail label="First booked" value={formatEmailDate(resident.created_at)} />
        </dl>
      </section>

      {canSeeSensitive ? (
        <section className="rounded-lg border border-border bg-card p-4 md:p-6" aria-labelledby="private-heading">
          <div className="flex flex-wrap items-start justify-between gap-3">
            <div>
              <h2 id="private-heading" className="text-2xl">Private details</h2>
              <p className="text-sm text-muted-foreground">Shown only to staff allowed to see private details.</p>
            </div>
            {canManage ? (
              <EditSensitiveDialog
                action={updateResidentSensitive.bind(null, access.slug)}
                residentId={resident.id}
                sensitive={privateDetails ?? { gender: null, student_id_number: null, emergency_contact_name: null, emergency_contact_phone: null, emergency_contact_relationship: null }}
              />
            ) : null}
          </div>
          <dl className="mt-4 grid gap-x-6 gap-y-3 text-sm sm:grid-cols-2">
            <Detail label="Gender" value={privateDetails?.gender ? GENDER_LABEL[privateDetails.gender] : null} />
            <Detail label="Student ID number" value={privateDetails?.student_id_number} />
            <Detail
              label="Emergency contact"
              value={privateDetails?.emergency_contact_name
                ? [privateDetails.emergency_contact_name, privateDetails.emergency_contact_relationship, privateDetails.emergency_contact_phone].filter(Boolean).join(" · ")
                : null}
            />
          </dl>
        </section>
      ) : null}

      {canSeeBookings ? (
        <section className="rounded-lg border border-border bg-card p-4 md:p-6" aria-labelledby="bookings-heading">
          <h2 id="bookings-heading" className="text-2xl">Bookings</h2>
          {requests.data?.length ? (
            <ul className="mt-3 flex flex-col divide-y divide-border">
              {requests.data.map((r) => (
                <li key={r.id} className="flex flex-wrap items-center justify-between gap-2 py-3 text-sm">
                  <span className="flex flex-col gap-1">
                    <Link href={`/t/${access.slug}/reservations/${r.id}`} className="inline-flex min-h-11 items-center font-mono font-semibold text-primary underline decoration-brass underline-offset-4">
                      {r.reference}
                    </Link>
                    <span className="text-muted-foreground">
                      {[one(r.room_types as { name: string } | { name: string }[] | null)?.name, one(r.booking_periods as { name: string } | { name: string }[] | null)?.name].filter(Boolean).join(" · ")}
                    </span>
                  </span>
                  <StatusBadge status={bookingRequestStatus[r.status as BookingRequestStatus]} />
                </li>
              ))}
            </ul>
          ) : (
            <p className="mt-2 text-sm text-muted-foreground">No bookings.</p>
          )}
        </section>
      ) : null}

      {canSeeBeds ? (
        <section className="rounded-lg border border-border bg-card p-4 md:p-6" aria-labelledby="beds-heading">
          <h2 id="beds-heading" className="text-2xl">Beds</h2>
          {allocations.data?.length ? (
            <ul className="mt-3 flex flex-col divide-y divide-border">
              {allocations.data.map((a) => {
                const bed = one(a.beds as { label: string; rooms: unknown } | { label: string; rooms: unknown }[] | null);
                const room = one(bed?.rooms as { label: string } | { label: string }[] | null);
                const stay = parseDayRange(a.stay as string);
                return (
                  <li key={a.id} className="flex flex-wrap items-center justify-between gap-2 py-3 text-sm">
                    <span className="flex flex-col gap-1">
                      <span className="font-semibold">{room ? `Room ${room.label}` : "Room"}{bed ? ` · Bed ${bed.label}` : ""}</span>
                      {stay ? <span className="text-muted-foreground">{formatDay(stay.start)} to {formatDay(stay.end)}</span> : null}
                    </span>
                    <StatusBadge status={bedAllocationStatus[a.status as BedAllocationStatus]} />
                  </li>
                );
              })}
            </ul>
          ) : (
            <p className="mt-2 text-sm text-muted-foreground">No bed assigned yet.</p>
          )}
        </section>
      ) : null}
    </>
  );
}

function Detail({ label, value }: { label: string; value: string | null | undefined }) {
  return (
    <div className="flex flex-col gap-0.5">
      <dt className="text-muted-strong">{label}</dt>
      <dd className="break-words">{value || <span className="text-muted-foreground">Not given</span>}</dd>
    </div>
  );
}
