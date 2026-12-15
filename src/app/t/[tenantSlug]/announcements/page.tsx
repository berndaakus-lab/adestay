import type { Metadata } from "next";
import { Megaphone } from "lucide-react";
import { EmptyState } from "@/components/empty-state";
import { AnnouncementDialog, DeleteDraftDialog, WithdrawAnnouncementDialog, type AnnouncementDraft } from "@/components/staff/announcements/announcement-forms";
import { StatusBadge } from "@/components/status-badge";
import { announcementState } from "@/lib/announcements";
import { deleteAnnouncementDraft, saveAnnouncement, withdrawAnnouncement } from "@/lib/server/actions/allocation-actions";
import { formatEmailDate } from "@/lib/server/email/booking-templates";
import { requireStaffPage } from "@/lib/server/staff-page";
import { createSupabaseServerClient } from "@/lib/server/supabase/server";

export const metadata: Metadata = { title: "Announcements" };

export default async function AnnouncementsPage({ params }: PageProps<"/t/[tenantSlug]/announcements">) {
  const { tenantSlug } = await params;
  const access = await requireStaffPage(tenantSlug, "/announcements", ["announcements.manage"]);
  const db = await createSupabaseServerClient();
  const [list, periods] = await Promise.all([
    db
      .from("announcements")
      .select("id, title, body, audience, booking_period_id, published_at, expires_at, created_at")
      .eq("tenant_id", access.tenantId)
      .order("created_at", { ascending: false })
      .limit(100),
    db.from("booking_periods").select("id, name").eq("tenant_id", access.tenantId).neq("status", "archived").order("starts_on"),
  ]);
  for (const result of [list, periods]) {
    if (result.error) throw new Error(`Could not load announcements (${result.error.code})`);
  }
  const now = new Date().toISOString();
  const periodName = (id: string | null) => periods.data?.find((p) => p.id === id)?.name ?? "One period";
  const save = saveAnnouncement.bind(null, access.slug);
  const withdraw = withdrawAnnouncement.bind(null, access.slug);
  const remove = deleteAnnouncementDraft.bind(null, access.slug);

  return (
    <>
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <p className="eyebrow mb-3">Residents</p>
          <h1 className="text-4xl">Announcements</h1>
        </div>
        <AnnouncementDialog action={save} periods={periods.data ?? []} />
      </div>

      <section className="rounded-lg border border-border bg-card p-4 md:p-6" aria-label="Announcements">
        {list.data?.length ? (
          <ul className="flex flex-col divide-y divide-border">
            {list.data.map((a) => {
              const state = announcementState(a, now);
              const draft: AnnouncementDraft = {
                id: a.id,
                title: a.title,
                body: a.body,
                audience: a.audience as AnnouncementDraft["audience"],
                booking_period_id: a.booking_period_id,
                published_at: a.published_at,
                expires_on: a.expires_at ? a.expires_at.slice(0, 10) : null,
              };
              return (
                <li key={a.id} className="flex flex-col gap-3 py-4">
                  <div className="flex flex-wrap items-center gap-2">
                    <h2 className="text-xl break-words">{a.title}</h2>
                    <StatusBadge status={state.badge} />
                  </div>
                  <p className="text-sm whitespace-pre-line break-words">{a.body}</p>
                  <p className="text-sm text-muted-foreground">
                    {a.audience === "period" ? periodName(a.booking_period_id) : "All current residents"}
                    {a.published_at ? ` · Published ${formatEmailDate(a.published_at)}` : ""}
                    {a.expires_at ? ` · ${state.key === "ended" ? "Ended" : "Shown until"} ${formatEmailDate(a.expires_at)}` : ""}
                  </p>
                  <div className="flex flex-wrap gap-2">
                    {state.key !== "ended" ? <AnnouncementDialog action={save} periods={periods.data ?? []} value={draft} /> : null}
                    {state.key === "live" ? <WithdrawAnnouncementDialog action={withdraw} id={a.id} title={a.title} /> : null}
                    {state.key === "draft" ? <DeleteDraftDialog action={remove} id={a.id} title={a.title} /> : null}
                  </div>
                </li>
              );
            })}
          </ul>
        ) : (
          <EmptyState icon={<Megaphone />} title="No announcements yet" description="Post notices about water, power, visiting hours or payments. Current residents see them in their portal." />
        )}
      </section>
    </>
  );
}
