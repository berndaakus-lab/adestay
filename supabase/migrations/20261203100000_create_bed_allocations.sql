-- Phase 4, task 1. Bed allocation tables: bed_allocations and check_events.
-- Design: docs/DATABASE_DESIGN.md §4.4; docs/BOOKING_AND_PAYMENT_FLOWS.md §2.3, §2.5, §4, §5 (scenario 2);
--         docs/adr/0003-booking-concurrency.md; docs/RBAC_MATRIX.md §3-§4.
--
-- Workflow tables: API roles can only read them, through RLS. Writes go through the SECURITY DEFINER
-- RPCs added in later Phase 4 tasks (assign_bed, move_bed, release_bed, check_in, check_out, mark_no_show).
-- The EXCLUDE constraint is the final guard against a bed being allocated twice for overlapping dates,
-- whatever the application code does.

-- ---------------------------------------------------------------------------------------------
-- bed_allocations
-- ---------------------------------------------------------------------------------------------
create table public.bed_allocations (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  reservation_id uuid not null,
  bed_id uuid not null,
  resident_id uuid not null,
  booking_period_id uuid not null,
  stay daterange not null,
  status text not null default 'assigned',
  assigned_by uuid references auth.users (id) on delete set null,
  assigned_at timestamptz not null default now(),
  override_reason text,
  moved_from_id uuid,
  checked_in_at timestamptz,
  checked_out_at timestamptz,
  ended_at timestamptz,
  ended_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint bed_allocations_tenant_id_id_key unique (tenant_id, id),
  constraint bed_allocations_reservation_fk foreign key (tenant_id, reservation_id)
    references public.reservations (tenant_id, id),
  constraint bed_allocations_bed_fk foreign key (tenant_id, bed_id)
    references public.beds (tenant_id, id),
  constraint bed_allocations_resident_fk foreign key (tenant_id, resident_id)
    references public.residents (tenant_id, id),
  constraint bed_allocations_period_fk foreign key (tenant_id, booking_period_id)
    references public.booking_periods (tenant_id, id),
  constraint bed_allocations_moved_from_fk foreign key (tenant_id, moved_from_id)
    references public.bed_allocations (tenant_id, id),
  constraint bed_allocations_status_check check (status in ('assigned', 'occupied', 'vacated', 'cancelled')),
  constraint bed_allocations_stay_bounded check (
    not isempty(stay) and lower(stay) is not null and upper(stay) is not null
  ),
  constraint bed_allocations_occupied_has_time check (status <> 'occupied' or checked_in_at is not null),
  constraint bed_allocations_ended_has_reason check (
    status not in ('vacated', 'cancelled')
    or (ended_at is not null and nullif(btrim(ended_reason), '') is not null)
  ),
  constraint bed_allocations_override_reason_length check (override_reason is null or char_length(override_reason) <= 500),
  constraint bed_allocations_ended_reason_length check (ended_reason is null or char_length(ended_reason) <= 500),
  -- A bed can never be allocated twice for overlapping dates (BOOKING_AND_PAYMENT_FLOWS §5, scenario 2).
  constraint bed_allocations_no_double_booking exclude using gist (
    bed_id extensions.gist_uuid_ops with =,
    stay with &&
  ) where (status in ('assigned', 'occupied'))
);

-- One live bed per reservation: a move ends the old allocation and inserts the new one in one transaction.
create unique index bed_allocations_one_live_per_reservation on public.bed_allocations (reservation_id)
  where status in ('assigned', 'occupied');
create index bed_allocations_resident_idx on public.bed_allocations (tenant_id, resident_id);
create index bed_allocations_period_status_idx on public.bed_allocations (tenant_id, booking_period_id, status);
create index bed_allocations_bed_idx on public.bed_allocations (tenant_id, bed_id);

comment on table public.bed_allocations is 'A specific bed for a reservation and date range. Written only through RPCs.';

-- ---------------------------------------------------------------------------------------------
-- check_events: append-only record of arrivals, departures, no-shows and keys
-- ---------------------------------------------------------------------------------------------
create table public.check_events (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  bed_allocation_id uuid not null,
  kind text not null,
  occurred_at timestamptz not null default now(),
  performed_by uuid references auth.users (id) on delete set null,
  notes text,
  checklist jsonb not null default '{}'::jsonb,
  damage_minor bigint,
  override_reason text,
  created_at timestamptz not null default now(),
  constraint check_events_tenant_id_id_key unique (tenant_id, id),
  constraint check_events_allocation_fk foreign key (tenant_id, bed_allocation_id)
    references public.bed_allocations (tenant_id, id),
  constraint check_events_kind_check check (kind in ('check_in', 'check_out', 'no_show', 'key_issued', 'key_returned')),
  constraint check_events_notes_length check (notes is null or char_length(notes) <= 1000),
  constraint check_events_checklist_object check (jsonb_typeof(checklist) = 'object' and pg_column_size(checklist) <= 4096),
  constraint check_events_damage_range check (damage_minor is null or (damage_minor >= 0 and damage_minor <= 100000000)),
  constraint check_events_override_reason_length check (override_reason is null or char_length(override_reason) <= 500)
);

create index check_events_allocation_idx on public.check_events (tenant_id, bed_allocation_id, occurred_at);

comment on table public.check_events is 'Append-only arrival, departure, no-show and key events for a bed allocation.';

-- ---------------------------------------------------------------------------------------------
-- Triggers: updated_at, audit; check_events cannot be changed once written
-- ---------------------------------------------------------------------------------------------
create trigger bed_allocations_set_updated_at before update on public.bed_allocations
  for each row execute function app.set_updated_at();
create trigger bed_allocations_audit after insert or update or delete on public.bed_allocations
  for each row execute function app.audit_row_change();
create trigger check_events_audit after insert or update or delete on public.check_events
  for each row execute function app.audit_row_change();

create function app.check_events_append_only()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Deleting a whole hostel still cascades (scripted offboarding, DATABASE_DESIGN §7).
  if tg_op = 'DELETE' and not exists (select 1 from public.tenants t where t.id = old.tenant_id) then
    return old;
  end if;
  raise exception 'check events are append-only' using errcode = '42501';
end $$;

create trigger check_events_append_only before update or delete on public.check_events
  for each row execute function app.check_events_append_only();

-- ---------------------------------------------------------------------------------------------
-- Row level security: read only for API roles; never public
-- ---------------------------------------------------------------------------------------------
alter table public.bed_allocations enable row level security;
alter table public.bed_allocations force row level security;
alter table public.check_events enable row level security;
alter table public.check_events force row level security;

revoke all on public.bed_allocations, public.check_events from anon, authenticated;
grant select on public.bed_allocations, public.check_events to authenticated;

create policy bed_allocations_select_own on public.bed_allocations for select to authenticated
  using (resident_id = app.my_resident_id(tenant_id));
create policy bed_allocations_select_staff on public.bed_allocations for select to authenticated
  using (app.has_permission(tenant_id, 'allocations.read')
         or app.has_permission(tenant_id, 'checkin.manage')
         or app.has_break_glass(tenant_id));

-- Residents see only their own arrival and departure, not key or no-show records.
create policy check_events_select_own on public.check_events for select to authenticated
  using (kind in ('check_in', 'check_out') and exists (
    select 1 from public.bed_allocations ba
    where ba.tenant_id = check_events.tenant_id
      and ba.id = check_events.bed_allocation_id
      and ba.resident_id = app.my_resident_id(check_events.tenant_id)
  ));
create policy check_events_select_staff on public.check_events for select to authenticated
  using (app.has_permission(tenant_id, 'checkin.manage') or app.has_break_glass(tenant_id));

revoke execute on all functions in schema app from public;
