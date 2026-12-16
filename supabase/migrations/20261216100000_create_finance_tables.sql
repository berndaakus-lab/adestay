-- Phase 5a, task 1. Finance tables: invoices, invoice_items, payments, refunds, and the per-hostel
-- number counters behind invoice and receipt numbers.
-- Design: docs/DATABASE_DESIGN.md §4.5; docs/BOOKING_AND_PAYMENT_FLOWS.md §2.4, §4, §5;
--         docs/RBAC_MATRIX.md (finance.*); docs/adr/0004-payment-processing.md.
-- Decisions: P5-A (one booking invoice), P5-B (overpayment shows as credit), P5-C (evidence on every
--            manual payment, kept), P5-I (GHS only), D-15 (refund approver differs from requester),
--            D-16 (students keep read access while a hostel is suspended).
--
-- Workflow tables: API roles can only read them, through RLS. Writes go through the SECURITY DEFINER
-- RPCs of later Phase 5a tasks (invoices, record_manual_payment, refunds). The database itself keeps
-- an issued invoice fixed (criterion 1), the paid and refunded amounts consistent, and evidence and
-- receipt numbers permanent once set, whatever the application code does.

-- ---------------------------------------------------------------------------------------------
-- private.tenant_counters: per-hostel sequences (used by app.next_number, task 2)
-- ---------------------------------------------------------------------------------------------
create table private.tenant_counters (
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  kind text not null,
  next_value bigint not null default 1,
  primary key (tenant_id, kind),
  constraint tenant_counters_kind_check check (kind in ('invoice', 'receipt')),
  constraint tenant_counters_next_value_check check (next_value >= 1)
);

comment on table private.tenant_counters is
  'Next invoice and receipt number per hostel. Incremented with UPDATE ... RETURNING inside the issuing transaction.';

revoke all on private.tenant_counters from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- invoices
-- ---------------------------------------------------------------------------------------------
create table public.invoices (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  number text,
  kind text not null default 'booking',
  resident_id uuid not null,
  booking_request_id uuid,
  status text not null default 'draft',
  currency text not null default 'GHS',
  total_minor bigint not null default 0,
  amount_paid_minor bigint not null default 0,
  amount_refunded_minor bigint not null default 0,
  -- Negative when overpaid (P5-B): the extra is credit, due back to the student.
  balance_minor bigint generated always as (total_minor - amount_paid_minor + amount_refunded_minor) stored,
  due_on date,
  notes text,
  created_by uuid references auth.users (id) on delete set null,
  issued_at timestamptz,
  issued_by uuid references auth.users (id) on delete set null,
  voided_at timestamptz,
  voided_by uuid references auth.users (id) on delete set null,
  void_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint invoices_tenant_id_id_key unique (tenant_id, id),
  constraint invoices_number_key unique (tenant_id, number),
  constraint invoices_resident_fk foreign key (tenant_id, resident_id)
    references public.residents (tenant_id, id),
  constraint invoices_booking_request_fk foreign key (tenant_id, booking_request_id)
    references public.booking_requests (tenant_id, id),
  constraint invoices_kind_check check (kind in ('booking', 'damage', 'other')),
  constraint invoices_booking_kind_has_request check (kind <> 'booking' or booking_request_id is not null),
  constraint invoices_status_check check (status in ('draft', 'issued', 'partially_paid', 'paid', 'void')),
  constraint invoices_currency_check check (currency = 'GHS'),
  constraint invoices_total_range check (total_minor between 0 and 100000000000),
  constraint invoices_paid_range check (amount_paid_minor >= 0),
  constraint invoices_refunded_range check (amount_refunded_minor between 0 and amount_paid_minor),
  constraint invoices_number_format check (number is null or number ~ '^INV-[0-9]{4}-[0-9]{5,}$'),
  -- Everything past draft has a number and an issue time; drafts have neither.
  constraint invoices_issued_has_number check (
    (status = 'draft' and number is null and issued_at is null)
    or (status = 'void' and issued_at is null and number is null)
    or (issued_at is not null and number is not null)
  ),
  constraint invoices_void_has_reason check (
    status <> 'void' or (voided_at is not null and nullif(btrim(void_reason), '') is not null)
  ),
  constraint invoices_void_reason_length check (void_reason is null or char_length(void_reason) <= 500),
  constraint invoices_notes_length check (notes is null or char_length(notes) <= 1000)
);

-- One live booking invoice per booking (P5-A). Void + reissue is the correction path.
create unique index invoices_one_live_per_booking on public.invoices (booking_request_id)
  where kind = 'booking' and status <> 'void';
create index invoices_status_due_idx on public.invoices (tenant_id, status, due_on);
create index invoices_resident_idx on public.invoices (tenant_id, resident_id);
create index invoices_booking_request_idx on public.invoices (tenant_id, booking_request_id);

comment on table public.invoices is
  'Bills to a resident. Totals fixed once issued; paid and refunded amounts change only through payment and refund RPCs.';
comment on column public.invoices.balance_minor is
  'total - paid + refunded. Overdue is computed (status issued or partially_paid and due_on < today), never stored.';

-- ---------------------------------------------------------------------------------------------
-- invoice_items
-- ---------------------------------------------------------------------------------------------
create table public.invoice_items (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  invoice_id uuid not null,
  kind text not null,
  description text not null,
  quantity integer not null default 1,
  unit_amount_minor bigint not null,
  amount_minor bigint generated always as (quantity * unit_amount_minor) stored,
  position smallint not null default 0,
  created_at timestamptz not null default now(),
  constraint invoice_items_tenant_id_id_key unique (tenant_id, id),
  constraint invoice_items_invoice_fk foreign key (tenant_id, invoice_id)
    references public.invoices (tenant_id, id) on delete cascade,
  constraint invoice_items_kind_check check (kind in ('rent', 'deposit', 'fee', 'late_fee', 'damage', 'discount', 'adjustment')),
  constraint invoice_items_description_length check (char_length(btrim(description)) between 1 and 200),
  constraint invoice_items_quantity_range check (quantity between 1 and 1000),
  -- Negative amounts only for discounts and adjustments; everything else is a positive charge.
  constraint invoice_items_amount_sign check (
    case when kind in ('discount', 'adjustment') then unit_amount_minor <> 0 else unit_amount_minor > 0 end
  ),
  constraint invoice_items_amount_range check (unit_amount_minor between -100000000 and 100000000)
);

create index invoice_items_invoice_idx on public.invoice_items (tenant_id, invoice_id, position);

comment on table public.invoice_items is 'Lines of an invoice. Changed only while the invoice is a draft.';

-- ---------------------------------------------------------------------------------------------
-- payments
-- ---------------------------------------------------------------------------------------------
create table public.payments (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  invoice_id uuid not null,
  resident_id uuid not null,
  method text not null,
  channel text,
  provider text,
  our_reference text,
  provider_reference text,
  amount_minor bigint not null,
  currency text not null default 'GHS',
  status text not null default 'initiated',
  paid_on date,
  confirmed_at timestamptz,
  confirmed_via text,
  recorded_by uuid references auth.users (id) on delete set null,
  payer_detail text,
  evidence_path text,
  receipt_number text,
  provider_fee_minor bigint,
  verification jsonb,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint payments_tenant_id_id_key unique (tenant_id, id),
  constraint payments_our_reference_key unique (tenant_id, our_reference),
  constraint payments_receipt_number_key unique (tenant_id, receipt_number),
  constraint payments_invoice_fk foreign key (tenant_id, invoice_id)
    references public.invoices (tenant_id, id),
  constraint payments_resident_fk foreign key (tenant_id, resident_id)
    references public.residents (tenant_id, id),
  constraint payments_method_check check (method in ('gateway', 'cash', 'bank_transfer', 'momo_direct')),
  constraint payments_channel_check check (channel is null or channel in ('mobile_money', 'card', 'bank', 'ussd')),
  constraint payments_provider_check check (provider is null or provider in ('paystack', 'hubtel')),
  constraint payments_gateway_has_provider check ((method = 'gateway') = (provider is not null)),
  constraint payments_status_check check (status in ('initiated', 'pending', 'succeeded', 'failed', 'abandoned', 'reversed')),
  constraint payments_confirmed_via_check check (
    confirmed_via is null or confirmed_via in ('webhook', 'verify_api', 'reconciliation', 'manual')
  ),
  constraint payments_currency_check check (currency = 'GHS'),
  constraint payments_amount_range check (amount_minor between 1 and 100000000000),
  constraint payments_fee_range check (provider_fee_minor is null or provider_fee_minor >= 0),
  -- P5-C / D-15: every manual payment carries evidence.
  constraint payments_manual_has_evidence check (method = 'gateway' or nullif(btrim(evidence_path), '') is not null),
  constraint payments_manual_has_date check (method = 'gateway' or paid_on is not null),
  constraint payments_succeeded_is_confirmed check (
    status not in ('succeeded', 'reversed') or (confirmed_at is not null and confirmed_via is not null and receipt_number is not null)
  ),
  constraint payments_receipt_format check (receipt_number is null or receipt_number ~ '^RCT-[0-9]{4}-[0-9]{5,}$'),
  constraint payments_our_reference_length check (our_reference is null or char_length(our_reference) <= 32),
  constraint payments_provider_reference_length check (provider_reference is null or char_length(provider_reference) <= 120),
  constraint payments_payer_detail_length check (payer_detail is null or char_length(payer_detail) <= 120),
  constraint payments_evidence_path_length check (evidence_path is null or char_length(evidence_path) <= 300),
  constraint payments_notes_length check (notes is null or char_length(notes) <= 1000),
  constraint payments_verification_object check (
    verification is null or (jsonb_typeof(verification) = 'object' and pg_column_size(verification) <= 4096)
  )
);

create unique index payments_provider_reference_key on public.payments (provider, provider_reference)
  where provider_reference is not null;
create index payments_invoice_idx on public.payments (tenant_id, invoice_id);
create index payments_resident_idx on public.payments (tenant_id, resident_id);
create index payments_status_idx on public.payments (tenant_id, status);
create index payments_sweep_idx on public.payments (status, created_at) where status in ('initiated', 'pending');

comment on table public.payments is
  'Money received against an invoice. Manual payments carry evidence in the tenant-private bucket. Written only through RPCs.';

-- ---------------------------------------------------------------------------------------------
-- refunds
-- ---------------------------------------------------------------------------------------------
create table public.refunds (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  payment_id uuid not null,
  amount_minor bigint not null,
  reason text not null,
  status text not null default 'requested',
  requested_by uuid references auth.users (id) on delete set null,
  requested_at timestamptz not null default now(),
  approved_by uuid references auth.users (id) on delete set null,
  decided_at timestamptz,
  decision_note text,
  processed_at timestamptz,
  processed_by uuid references auth.users (id) on delete set null,
  provider_refund_reference text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint refunds_tenant_id_id_key unique (tenant_id, id),
  constraint refunds_payment_fk foreign key (tenant_id, payment_id)
    references public.payments (tenant_id, id),
  constraint refunds_status_check check (status in ('requested', 'approved', 'processed', 'rejected')),
  constraint refunds_amount_range check (amount_minor between 1 and 100000000000),
  constraint refunds_reason_length check (char_length(btrim(reason)) between 1 and 500),
  constraint refunds_decision_note_length check (decision_note is null or char_length(decision_note) <= 500),
  constraint refunds_reference_length check (provider_refund_reference is null or char_length(provider_refund_reference) <= 120),
  -- D-15: four eyes. The approver is never the requester.
  constraint refunds_four_eyes check (approved_by is null or requested_by is null or approved_by <> requested_by),
  constraint refunds_decided_has_time check (status = 'requested' or decided_at is not null),
  constraint refunds_processed_has_reference check (
    status <> 'processed' or (processed_at is not null and nullif(btrim(provider_refund_reference), '') is not null)
  )
);

create index refunds_payment_idx on public.refunds (tenant_id, payment_id);
create index refunds_status_idx on public.refunds (tenant_id, status, requested_at);

comment on table public.refunds is
  'Refund requests against a payment: requested, approved by a different person, then processed outside the system with a reference.';

-- ---------------------------------------------------------------------------------------------
-- Integrity triggers
-- ---------------------------------------------------------------------------------------------
-- Criterion 1: once issued, an invoice keeps its number, resident, total, currency, due date and
-- lines. Only the status, the paid and refunded amounts (payment RPCs) and the void fields move.
create function app.invoices_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.status <> 'draft' and (
       new.number is distinct from old.number
    or new.kind is distinct from old.kind
    or new.resident_id is distinct from old.resident_id
    or new.booking_request_id is distinct from old.booking_request_id
    or new.currency is distinct from old.currency
    or new.total_minor is distinct from old.total_minor
    or new.due_on is distinct from old.due_on
    or new.issued_at is distinct from old.issued_at
    or new.tenant_id is distinct from old.tenant_id
  ) then
    raise exception 'an issued invoice cannot be changed; void it or add an adjustment instead' using errcode = '55000';
  end if;
  if old.status = 'void' and new.status <> 'void' then
    raise exception 'a void invoice stays void' using errcode = '55000';
  end if;
  if new.status = 'draft' and old.status <> 'draft' then
    raise exception 'an issued invoice cannot return to draft' using errcode = '55000';
  end if;
  return new;
end $$;

create trigger invoices_guard before update on public.invoices
  for each row execute function app.invoices_guard();

create function app.invoices_no_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Deleting a whole hostel still cascades (scripted offboarding, DATABASE_DESIGN §7).
  if not exists (select 1 from public.tenants t where t.id = old.tenant_id) then
    return old;
  end if;
  if old.status <> 'draft' then
    raise exception 'an issued invoice cannot be deleted; void it instead' using errcode = '55000';
  end if;
  return old;
end $$;

create trigger invoices_no_delete before delete on public.invoices
  for each row execute function app.invoices_no_delete();

-- Lines change only while the invoice is a draft; the draft's total follows its lines.
create function app.invoice_items_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_invoice_id uuid := coalesce(new.invoice_id, old.invoice_id);
  v_tenant_id uuid := coalesce(new.tenant_id, old.tenant_id);
  v_status text;
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.tenants t where t.id = v_tenant_id) then
    return old; -- hostel offboarding
  end if;
  select i.status into v_status from public.invoices i where i.tenant_id = v_tenant_id and i.id = v_invoice_id;
  if v_status is null then
    return coalesce(new, old); -- the invoice itself is being deleted (draft or hostel offboarding)
  end if;
  if v_status <> 'draft' then
    raise exception 'the lines of an issued invoice cannot be changed' using errcode = '55000';
  end if;
  if tg_op = 'UPDATE' and new.invoice_id is distinct from old.invoice_id then
    raise exception 'a line cannot move to another invoice' using errcode = '55000';
  end if;
  return coalesce(new, old);
end $$;

create trigger invoice_items_guard before insert or update or delete on public.invoice_items
  for each row execute function app.invoice_items_guard();

create function app.invoice_items_recalculate_total()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_invoice_id uuid := coalesce(new.invoice_id, old.invoice_id);
  v_tenant_id uuid := coalesce(new.tenant_id, old.tenant_id);
begin
  update public.invoices i
     set total_minor = greatest(0, coalesce((
           select sum(ii.amount_minor) from public.invoice_items ii
           where ii.tenant_id = v_tenant_id and ii.invoice_id = v_invoice_id), 0))
   where i.tenant_id = v_tenant_id and i.id = v_invoice_id and i.status = 'draft';
  return null;
end $$;

create trigger invoice_items_recalculate_total after insert or update or delete on public.invoice_items
  for each row execute function app.invoice_items_recalculate_total();

-- Payments: what was paid, against what, and its evidence and receipt number never change.
create function app.payments_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if not exists (select 1 from public.tenants t where t.id = old.tenant_id) then
      return old;
    end if;
    raise exception 'payments cannot be deleted' using errcode = '42501';
  end if;
  if new.tenant_id is distinct from old.tenant_id
    or new.invoice_id is distinct from old.invoice_id
    or new.resident_id is distinct from old.resident_id
    or new.method is distinct from old.method
    or new.amount_minor is distinct from old.amount_minor
    or new.currency is distinct from old.currency
    or new.our_reference is distinct from old.our_reference
    or (old.evidence_path is not null and new.evidence_path is distinct from old.evidence_path)
    or (old.receipt_number is not null and new.receipt_number is distinct from old.receipt_number)
    or (old.provider_reference is not null and new.provider_reference is distinct from old.provider_reference)
  then
    raise exception 'a recorded payment cannot be changed' using errcode = '55000';
  end if;
  if old.status in ('succeeded', 'reversed', 'failed', 'abandoned')
     and new.status is distinct from old.status
     and not (old.status = 'succeeded' and new.status = 'reversed') then
    raise exception 'a finished payment cannot change status' using errcode = '55000';
  end if;
  return new;
end $$;

create trigger payments_guard before update or delete on public.payments
  for each row execute function app.payments_guard();

-- Refunds: the amount, payment and requester are fixed; decisions move forward only.
create function app.refunds_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if not exists (select 1 from public.tenants t where t.id = old.tenant_id) then
      return old;
    end if;
    raise exception 'refunds cannot be deleted' using errcode = '42501';
  end if;
  if new.tenant_id is distinct from old.tenant_id
    or new.payment_id is distinct from old.payment_id
    or new.amount_minor is distinct from old.amount_minor
    or new.reason is distinct from old.reason
    or new.requested_by is distinct from old.requested_by
    or new.requested_at is distinct from old.requested_at
  then
    raise exception 'a refund request cannot be changed' using errcode = '55000';
  end if;
  if not (new.status = old.status
       or (old.status = 'requested' and new.status in ('approved', 'rejected'))
       or (old.status = 'approved' and new.status = 'processed')) then
    raise exception 'this refund cannot move from % to %', old.status, new.status using errcode = '55000';
  end if;
  return new;
end $$;

create trigger refunds_guard before update or delete on public.refunds
  for each row execute function app.refunds_guard();

-- ---------------------------------------------------------------------------------------------
-- updated_at and audit
-- ---------------------------------------------------------------------------------------------
create trigger invoices_set_updated_at before update on public.invoices
  for each row execute function app.set_updated_at();
create trigger payments_set_updated_at before update on public.payments
  for each row execute function app.set_updated_at();
create trigger refunds_set_updated_at before update on public.refunds
  for each row execute function app.set_updated_at();

create trigger invoices_audit after insert or update or delete on public.invoices
  for each row execute function app.audit_row_change();
create trigger invoice_items_audit after insert or update or delete on public.invoice_items
  for each row execute function app.audit_row_change();
create trigger payments_audit after insert or update or delete on public.payments
  for each row execute function app.audit_row_change();
create trigger refunds_audit after insert or update or delete on public.refunds
  for each row execute function app.audit_row_change();

-- ---------------------------------------------------------------------------------------------
-- Row level security: read only for API roles; never public
-- ---------------------------------------------------------------------------------------------
alter table public.invoices enable row level security;
alter table public.invoices force row level security;
alter table public.invoice_items enable row level security;
alter table public.invoice_items force row level security;
alter table public.payments enable row level security;
alter table public.payments force row level security;
alter table public.refunds enable row level security;
alter table public.refunds force row level security;

revoke all on public.invoices, public.invoice_items, public.payments, public.refunds from anon, authenticated;
grant select on public.invoices, public.invoice_items, public.payments, public.refunds to authenticated;

-- Students: their own invoices once issued (never drafts), with lines, payments and refunds.
-- app.my_resident_id still answers while the hostel is suspended (D-16, read only).
create policy invoices_select_own on public.invoices for select to authenticated
  using (status <> 'draft' and resident_id = app.my_resident_id(tenant_id));
create policy invoices_select_staff on public.invoices for select to authenticated
  using (app.has_permission(tenant_id, 'finance.read') or app.has_break_glass(tenant_id));

create policy invoice_items_select_own on public.invoice_items for select to authenticated
  using (exists (
    select 1 from public.invoices i
    where i.tenant_id = invoice_items.tenant_id and i.id = invoice_items.invoice_id
      and i.status <> 'draft' and i.resident_id = app.my_resident_id(i.tenant_id)
  ));
create policy invoice_items_select_staff on public.invoice_items for select to authenticated
  using (app.has_permission(tenant_id, 'finance.read') or app.has_break_glass(tenant_id));

create policy payments_select_own on public.payments for select to authenticated
  using (resident_id = app.my_resident_id(tenant_id));
create policy payments_select_staff on public.payments for select to authenticated
  using (app.has_permission(tenant_id, 'finance.read') or app.has_break_glass(tenant_id));

create policy refunds_select_own on public.refunds for select to authenticated
  using (exists (
    select 1 from public.payments p
    where p.tenant_id = refunds.tenant_id and p.id = refunds.payment_id
      and p.resident_id = app.my_resident_id(p.tenant_id)
  ));
create policy refunds_select_staff on public.refunds for select to authenticated
  using (app.has_permission(tenant_id, 'finance.read') or app.has_break_glass(tenant_id));

revoke execute on all functions in schema app from public;
