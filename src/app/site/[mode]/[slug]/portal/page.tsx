import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { Suspense } from "react";
import { Check, Circle, X } from "lucide-react";
import { MoneyAmount } from "@/components/money-amount";
import { ProfileForm, type MyProfile } from "@/components/site/portal/profile-form";
import { HoldTimer } from "@/components/staff/bookings/hold-timer";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { formatDay } from "@/lib/inventory-display";
import type { Pesewas } from "@/lib/money";
import { bedLabel, isOpenStay, stayTimeline, type MyStay, type Step } from "@/lib/portal";
import { signOut } from "@/lib/server/actions/auth-actions";
import { requireStudentSession } from "@/lib/server/auth";
import { formatEmailDate } from "@/lib/server/email/booking-templates";
import { createSupabaseServerClient } from "@/lib/server/supabase/server";
import { getPublicTenantProfile, getTenantDisplayName } from "@/lib/server/tenant/profile";
import { getSiteTenant, sitePath } from "@/lib/server/tenant/site";
import { cn } from "@/lib/utils";

export const metadata: Metadata = { title: "Student portal", robots: { index: false } };

async function Portal({ params }: { params: PageProps<"/site/[mode]/[slug]/portal">["params"] }) {
  const site = await getSiteTenant((await params).slug);
  if (!site) notFound();
  const user = await requireStudentSession(sitePath(site, "/portal"), sitePath(site, "/portal/sign-in"));
  const [name, profile] = await Promise.all([getTenantDisplayName(site.tenant), getPublicTenantProfile(site.tenant)]);

  // Everything below is the student's own data: RLS and the RPCs filter by their session, and no
  // id from the URL or a form is used (Phase 4 criterion 4).
  const db = await createSupabaseServerClient();
  const [resident, stays, notices] = await Promise.all([
    db
      .from("residents")
      .select("id, full_name, phone_e164, institution, programme, level")
      .eq("tenant_id", site.tenant.id)
      .eq("user_id", user.id)
      .maybeSingle(),
    db.rpc("my_stays", { p_tenant_id: site.tenant.id }),
    db
      .from("announcements")
      .select("id, title, body, published_at")
      .eq("tenant_id", site.tenant.id)
      .not("published_at", "is", null)
      .order("published_at", { ascending: false })
      .limit(20),
  ]);
  for (const result of [resident, stays, notices]) {
    if (result.error) throw new Error(`Could not load your portal (${result.error.code})`);
  }
  const sensitive = resident.data
    ? await db.rpc("get_resident_sensitive", { p_resident_id: resident.data.id }).maybeSingle()
    : { data: null, error: null };
  if (sensitive.error) throw new Error(`Could not load your portal (${sensitive.error.code})`);

  const all = (stays.data ?? []) as MyStay[];
  const current = all.find(isOpenStay) ?? null;
  const others = all.filter((s) => s !== current);
  const now = new Date().toISOString();
  const liveNotices = (notices.data ?? []).filter((n) => n.published_at && n.published_at <= now);
  const privateDetails = sensitive.data as Partial<MyProfile> | null;

  return (
    <>
      <div className="flex flex-wrap items-end justify-between gap-4">
        <div>
          <p className="eyebrow mb-3">{name}</p>
          <h1 className="text-4xl md:text-5xl">{resident.data ? `Hello, ${resident.data.full_name.split(" ")[0]}` : "Your stay"}</h1>
          <p className="mt-2 text-sm text-muted-foreground break-all">Signed in as {user.email}</p>
        </div>
        <form action={signOut}>
          <input type="hidden" name="redirectTo" value={sitePath(site, "/portal/sign-in")} />
          <Button type="submit" variant="outline">Sign out</Button>
        </form>
      </div>

      {current ? (
        <section className="rounded-lg border border-border bg-card p-5 md:p-8" aria-labelledby="stay-heading">
          <p className="eyebrow mb-2">Your booking</p>
          <h2 id="stay-heading" className="text-3xl">{current.room_type_name}</h2>
          <p className="mt-1 text-sm text-muted-strong">
            {current.period_name} · {formatDay(current.period_starts_on)} to {formatDay(current.period_ends_on)}
          </p>
          <dl className="mt-4 grid gap-x-6 gap-y-3 text-sm sm:grid-cols-3">
            <div><dt className="text-muted-strong">Reference</dt><dd className="font-mono font-semibold">{current.reference}</dd></div>
            <div><dt className="text-muted-strong">Price</dt><dd><MoneyAmount pesewas={current.quoted_amount_minor as Pesewas} /></dd></div>
            <div><dt className="text-muted-strong">Deposit</dt><dd><MoneyAmount pesewas={current.quoted_deposit_minor as Pesewas} /></dd></div>
          </dl>
          {current.reservation_status === "held" && current.hold_expires_at ? (
            <div className="mt-4 rounded-md border border-warning bg-warning-bg p-3 text-sm text-warning">
              <p className="font-semibold">Your place is held. Pay the deposit before the hold ends.</p>
              <HoldTimer expiresAt={current.hold_expires_at} />
            </div>
          ) : null}
          {current.bed_label ? (
            <p className="mt-4 text-sm"><span className="text-muted-strong">Your bed: </span><span className="font-semibold">{bedLabel(current)}</span></p>
          ) : null}
          <Timeline steps={stayTimeline(current)} />
        </section>
      ) : (
        <section className="rounded-lg border border-border bg-card p-5 md:p-8" aria-labelledby="stay-heading">
          <h2 id="stay-heading" className="text-2xl">No current booking</h2>
          <p className="mt-2 text-sm text-muted-foreground">When you book a room here, its progress shows on this page.</p>
          <Button asChild className="mt-4"><Link href={sitePath(site, "/rooms")}>See rooms</Link></Button>
        </section>
      )}

      {liveNotices.length ? (
        <section aria-labelledby="notices-heading" className="flex flex-col gap-3">
          <h2 id="notices-heading" className="text-2xl">Announcements</h2>
          <ul className="flex flex-col gap-3">
            {liveNotices.map((n) => (
              <li key={n.id} className="rounded-lg border border-border bg-card p-4">
                <h3 className="text-lg font-semibold break-words">{n.title}</h3>
                <p className="mt-1 text-xs text-muted-foreground">{formatEmailDate(n.published_at as string)}</p>
                <p className="mt-2 text-sm whitespace-pre-line break-words">{n.body}</p>
              </li>
            ))}
          </ul>
        </section>
      ) : null}

      {profile && current ? (
        <section className="rounded-lg border border-border bg-card p-5 md:p-8" aria-labelledby="arrival-heading">
          <h2 id="arrival-heading" className="text-2xl">Arriving at {name}</h2>
          <dl className="mt-4 flex flex-col gap-3 text-sm">
            {profile.address ? <div><dt className="text-muted-strong">Address</dt><dd className="break-words">{profile.address}</dd></div> : null}
            {profile.digitalAddress ? <div><dt className="text-muted-strong">Ghana Post GPS</dt><dd className="font-mono">{profile.digitalAddress}</dd></div> : null}
            {profile.landmarkDirections ? <div><dt className="text-muted-strong">Directions</dt><dd className="whitespace-pre-line break-words">{profile.landmarkDirections}</dd></div> : null}
            <div><dt className="text-muted-strong">Bring with you</dt><dd>Your student ID or another photo ID. Staff check it at check-in.</dd></div>
          </dl>
          <div className="mt-4 flex flex-wrap gap-2">
            {profile.contactPhone ? <Button asChild variant="outline"><a href={`tel:${profile.contactPhone}`}>Call the hostel</a></Button> : null}
            {profile.whatsappPhone ? (
              <Button asChild variant="outline"><a href={`https://wa.me/${profile.whatsappPhone.replace(/\D/g, "")}`} rel="noopener noreferrer" target="_blank">WhatsApp the hostel</a></Button>
            ) : null}
          </div>
          {profile.policies ? (
            <details className="mt-4 text-sm">
              <summary className="min-h-11 cursor-pointer py-2 font-semibold">House rules</summary>
              <p className="whitespace-pre-line break-words text-muted-strong">{profile.policies}</p>
            </details>
          ) : null}
        </section>
      ) : null}

      {resident.data ? (
        <section className="rounded-lg border border-border bg-card p-5 md:p-8" aria-labelledby="profile-heading">
          <h2 id="profile-heading" className="text-2xl">Your details</h2>
          <div className="mt-4">
            <ProfileForm
              site={site.tenant.slug}
              profile={{
                phone_e164: resident.data.phone_e164,
                institution: resident.data.institution,
                programme: resident.data.programme,
                level: resident.data.level,
                emergency_contact_name: privateDetails?.emergency_contact_name ?? null,
                emergency_contact_phone: privateDetails?.emergency_contact_phone ?? null,
                emergency_contact_relationship: privateDetails?.emergency_contact_relationship ?? null,
              }}
            />
          </div>
        </section>
      ) : null}

      {others.length ? (
        <section aria-labelledby="history-heading" className="flex flex-col gap-3">
          <h2 id="history-heading" className="text-2xl">Other bookings</h2>
          <ul className="flex flex-col divide-y divide-border rounded-lg border border-border bg-card px-4">
            {others.map((s) => {
              const last = [...stayTimeline(s)].reverse().find((step) => step.state === "done" || step.state === "stopped");
              return (
                <li key={s.booking_request_id} className="flex flex-wrap items-center justify-between gap-2 py-3 text-sm">
                  <span className="flex flex-col">
                    <span className="font-mono font-semibold">{s.reference}</span>
                    <span className="text-muted-foreground">{s.room_type_name} · {s.period_name}</span>
                  </span>
                  <span className="text-muted-strong">{last?.label}</span>
                </li>
              );
            })}
          </ul>
        </section>
      ) : null}
    </>
  );
}

function Timeline({ steps }: { steps: Step[] }) {
  return (
    <ol className="mt-6 flex flex-col gap-0" aria-label="Booking progress">
      {steps.map((step) => (
        <li key={step.key} className="flex gap-3" aria-current={step.state === "current" ? "step" : undefined}>
          <span
            aria-hidden="true"
            className={cn(
              "mt-0.5 flex size-6 shrink-0 items-center justify-center rounded-full border",
              step.state === "done" && "border-success bg-success text-white",
              step.state === "current" && "border-primary text-primary",
              step.state === "upcoming" && "border-input text-muted-foreground",
              step.state === "stopped" && "border-danger bg-danger text-white",
            )}
          >
            {step.state === "done" ? <Check className="size-3.5" /> : step.state === "stopped" ? <X className="size-3.5" /> : <Circle className="size-2 fill-current" />}
          </span>
          <span className="flex flex-col pb-4 text-sm">
            <span className={cn(step.state === "upcoming" ? "text-muted-foreground" : "font-semibold", step.state === "stopped" && "text-danger")}>
              {step.label}
              <span className="sr-only">{step.state === "done" ? " (done)" : step.state === "current" ? " (next)" : step.state === "stopped" ? "" : " (later)"}</span>
            </span>
            {step.detail ? <span className="text-muted-foreground">{step.detail}</span> : null}
          </span>
        </li>
      ))}
    </ol>
  );
}

export default function PortalPage({ params }: PageProps<"/site/[mode]/[slug]/portal">) {
  return (
    <div className="mx-auto flex w-full max-w-3xl flex-col gap-8 px-4 py-12">
      <Suspense fallback={<Skeleton className="h-96 w-full" />}>
        <Portal params={params} />
      </Suspense>
    </div>
  );
}
