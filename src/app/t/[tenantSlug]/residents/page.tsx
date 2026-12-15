import type { Metadata } from "next";
import Link from "next/link";
import { Users } from "lucide-react";
import { EmptyState } from "@/components/empty-state";
import { StatusBadge } from "@/components/status-badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { residentSearch } from "@/lib/residents";
import { firstParam } from "@/lib/search-params";
import { requireStaffPage } from "@/lib/server/staff-page";
import { createSupabaseServerClient } from "@/lib/server/supabase/server";
import { residentStatus, type ResidentStatus } from "@/lib/status";
import { cn } from "@/lib/utils";

export const metadata: Metadata = { title: "Residents" };

const PAGE_SIZE = 50;
const FILTERS = [
  { key: "all", label: "All", statuses: ["applicant", "active", "former", "blocked"] },
  { key: "active", label: "Living here", statuses: ["active"] },
  { key: "applicant", label: "Applicants", statuses: ["applicant"] },
  { key: "former", label: "Former", statuses: ["former"] },
  { key: "blocked", label: "Blocked", statuses: ["blocked"] },
] as const;

export default async function ResidentsPage({ params, searchParams }: PageProps<"/t/[tenantSlug]/residents">) {
  const { tenantSlug } = await params;
  const access = await requireStaffPage(tenantSlug, "/residents", ["residents.read"]);
  const query = await searchParams;
  const filter = FILTERS.find((f) => f.key === firstParam(query.view)) ?? FILTERS[0];
  const search = residentSearch(firstParam(query.q));
  const page = Math.max(1, Math.min(10_000, Number.parseInt(firstParam(query.page) ?? "1", 10) || 1));
  const base = `/t/${access.slug}/residents`;

  const db = await createSupabaseServerClient();
  let list = db
    .from("residents")
    .select("id, full_name, email, phone_e164, institution, status", { count: "exact" })
    .eq("tenant_id", access.tenantId)
    .in("status", [...filter.statuses]);
  if (search) {
    const pattern = `%${search}%`;
    // Values are quoted so commas or dots in the search cannot change the filter.
    list = list.or(`full_name.ilike."${pattern}",email.ilike."${pattern}",phone_e164.ilike."${pattern}"`);
  }
  const result = await list.order("full_name").range((page - 1) * PAGE_SIZE, page * PAGE_SIZE - 1);
  if (result.error) throw new Error(`Could not load residents (${result.error.code})`);
  const rows = result.data ?? [];
  const total = result.count ?? 0;
  const href = (key: string, n = 1) => `${base}?view=${key}${search ? `&q=${encodeURIComponent(search)}` : ""}${n > 1 ? `&page=${n}` : ""}`;

  return (
    <>
      <div>
        <p className="eyebrow mb-3">Residents</p>
        <h1 className="text-4xl">Residents</h1>
      </div>

      <nav aria-label="Resident status" className="-mx-1 overflow-x-auto">
        <ul className="flex min-w-max gap-1 border-b border-border px-1">
          {FILTERS.map((f) => (
            <li key={f.key}>
              <Link
                href={href(f.key)}
                aria-current={f.key === filter.key ? "page" : undefined}
                className={cn(
                  "flex min-h-11 items-center border-b-2 border-transparent px-3 text-sm text-muted-strong hover:text-foreground",
                  f.key === filter.key && "border-primary font-semibold text-foreground",
                )}
              >
                {f.label}
              </Link>
            </li>
          ))}
        </ul>
      </nav>

      <form method="get" action={base} role="search" className="flex flex-wrap items-end gap-2">
        <input type="hidden" name="view" value={filter.key} />
        <div className="flex min-w-48 flex-1 flex-col gap-2 sm:max-w-xs">
          <Label htmlFor="resident-search">Find by name, email or phone</Label>
          <Input id="resident-search" name="q" defaultValue={search ?? ""} maxLength={60} autoComplete="off" />
        </div>
        <Button type="submit" variant="outline">Search</Button>
        {search ? (
          <Button asChild variant="ghost">
            <Link href={`${base}?view=${filter.key}`}>Clear</Link>
          </Button>
        ) : null}
      </form>

      <section className="rounded-lg border border-border bg-card p-4 md:p-6" aria-label={`${filter.label} residents`}>
        {rows.length ? (
          <>
            <ul className="flex flex-col divide-y divide-border md:hidden">
              {rows.map((row) => (
                <li key={row.id} className="flex flex-col gap-1 py-3 text-sm">
                  <span className="flex items-start justify-between gap-2">
                    <Link href={`${base}/${row.id}`} className="inline-flex min-h-11 items-center font-semibold break-words text-primary underline decoration-brass underline-offset-4">
                      {row.full_name}
                    </Link>
                    <StatusBadge status={residentStatus[row.status as ResidentStatus]} />
                  </span>
                  <span className="break-all text-muted-foreground">{[row.phone_e164, row.email].filter(Boolean).join(" · ")}</span>
                  {row.institution ? <span className="text-muted-foreground">{row.institution}</span> : null}
                </li>
              ))}
            </ul>
            <div className="hidden md:block">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Name</TableHead>
                    <TableHead>Contact</TableHead>
                    <TableHead>Institution</TableHead>
                    <TableHead>Status</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {rows.map((row) => (
                    <TableRow key={row.id}>
                      <TableCell>
                        <Link href={`${base}/${row.id}`} className="font-semibold text-primary underline decoration-brass underline-offset-4">
                          {row.full_name}
                        </Link>
                      </TableCell>
                      <TableCell className="max-w-64 whitespace-normal break-all">{[row.phone_e164, row.email].filter(Boolean).join(" · ")}</TableCell>
                      <TableCell className="max-w-48 truncate">{row.institution}</TableCell>
                      <TableCell><StatusBadge status={residentStatus[row.status as ResidentStatus]} /></TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </div>
            {total > PAGE_SIZE ? (
              <nav aria-label="Pages" className="mt-4 flex items-center justify-between gap-2 text-sm">
                {page > 1 ? <Button asChild variant="outline"><Link href={href(filter.key, page - 1)}>Previous</Link></Button> : <span />}
                <span>Page {page} of {Math.ceil(total / PAGE_SIZE)}</span>
                {page * PAGE_SIZE < total ? <Button asChild variant="outline"><Link href={href(filter.key, page + 1)}>Next</Link></Button> : <span />}
              </nav>
            ) : null}
          </>
        ) : (
          <EmptyState
            icon={<Users />}
            title={search ? "No resident matches that search" : "No residents here yet"}
            description={search ? "Check the spelling, or search by phone number." : "Students appear here when they send a booking request."}
          />
        )}
      </section>
    </>
  );
}
