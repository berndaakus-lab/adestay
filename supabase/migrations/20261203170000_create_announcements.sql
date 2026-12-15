-- Phase 4, task 9. Announcements from a hostel to its residents.
-- Design: docs/DATABASE_DESIGN.md §4.7 (announcements); docs/RBAC_MATRIX.md (announcements.manage;
--         Student: R own tenant, if active resident); decision P4-F (product owner, 2026-12-03):
--         audiences "all residents" and "one booking period" only, plain-text body in `body`.
--
-- The design's `audience` text ('all_residents' | 'period:<id>') is stored as `audience` plus a
-- real foreign key `booking_period_id`, so a period cannot be misspelled or belong to another hostel.
-- This is content, not a workflow table: staff with announcements.manage write it directly under
-- RLS (as inventory in Phase 2). Publishing = setting published_at; withdrawing = setting expires_at.

create table public.announcements (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  title text not null,
  body text not null,
  audience text not null default 'all_residents',
  booking_period_id uuid,
  published_at timestamptz,
  expires_at timestamptz,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint announcements_tenant_id_id_key unique (tenant_id, id),
  constraint announcements_period_fk foreign key (tenant_id, booking_period_id)
    references public.booking_periods (tenant_id, id),
  constraint announcements_title_length check (char_length(btrim(title)) between 3 and 120),
  constraint announcements_body_length check (char_length(btrim(body)) between 1 and 4000),
  constraint announcements_audience_check check (
    (audience = 'all_residents' and booking_period_id is null)
    or (audience = 'period' and booking_period_id is not null)
  ),
  constraint announcements_expiry_after_publish check (
    expires_at is null or published_at is null or expires_at > published_at
  )
);

create index announcements_tenant_published_idx on public.announcements (tenant_id, published_at desc);

comment on table public.announcements is 'Plain-text notices from a hostel to its current residents.';

-- Who wrote it comes from the session, never from the client.
create function app.announcements_stamp()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
  else
    new.created_by := old.created_by;
  end if;
  return new;
end;
$$;

create trigger announcements_stamp before insert or update on public.announcements
  for each row execute function app.announcements_stamp();
create trigger announcements_set_updated_at before update on public.announcements
  for each row execute function app.set_updated_at();
create trigger announcements_audit after insert or update or delete on public.announcements
  for each row execute function app.audit_row_change();

-- A current resident: a live booking (held, confirmed or fulfilled) whose period has not ended,
-- optionally in one period. SECURITY DEFINER so the policy does not depend on the student's RLS
-- view of reservations and periods.
create function app.is_current_resident(p_tenant_id uuid, p_booking_period_id uuid default null)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.booking_requests br
    join public.reservations r on r.tenant_id = br.tenant_id and r.booking_request_id = br.id
    join public.booking_periods bp on bp.tenant_id = r.tenant_id and bp.id = r.booking_period_id
    where br.tenant_id = p_tenant_id
      and br.resident_id = app.my_resident_id(p_tenant_id)
      and r.status in ('held', 'confirmed', 'fulfilled')
      and bp.ends_on >= current_date
      and (p_booking_period_id is null or r.booking_period_id = p_booking_period_id)
  )
$$;

alter table public.announcements enable row level security;
alter table public.announcements force row level security;

revoke all on public.announcements from anon, authenticated;
grant select on public.announcements to authenticated;
grant insert (id, tenant_id, title, body, audience, booking_period_id, published_at, expires_at) on public.announcements to authenticated;
grant update (title, body, audience, booking_period_id, published_at, expires_at) on public.announcements to authenticated;
grant delete on public.announcements to authenticated;

create policy announcements_select_staff on public.announcements for select to authenticated
  using (app.has_permission(tenant_id, 'announcements.manage') or app.has_break_glass(tenant_id));
create policy announcements_select_resident on public.announcements for select to authenticated
  using (
    published_at is not null and published_at <= now()
    and (expires_at is null or expires_at > now())
    and app.is_current_resident(tenant_id, booking_period_id)
  );
create policy announcements_insert on public.announcements for insert to authenticated
  with check (app.has_permission(tenant_id, 'announcements.manage'));
create policy announcements_update on public.announcements for update to authenticated
  using (app.has_permission(tenant_id, 'announcements.manage'))
  with check (app.has_permission(tenant_id, 'announcements.manage'));
-- Only drafts can be deleted; a published notice is withdrawn by setting expires_at.
create policy announcements_delete on public.announcements for delete to authenticated
  using (app.has_permission(tenant_id, 'announcements.manage') and published_at is null);

revoke execute on all functions in schema app from public;
-- Used by the resident policy; it only ever answers about the caller.
grant execute on function app.is_current_resident(uuid, uuid) to authenticated;
