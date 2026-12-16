-- Phase 5a, task 1. invoices, invoice_items, payments, refunds, private.tenant_counters:
-- constraints, the issued-invoice lock (criterion 1), payment and refund guards, audit,
-- isolation, RBAC and read access during suspension
-- (docs/DATABASE_DESIGN.md §4.5, docs/RBAC_MATRIX.md, D-15, D-16).
begin;
select plan(47);

create schema tests;
grant usage on schema tests to anon, authenticated;

create function tests.as_user(p_user uuid, p_aal text default 'aal1') returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)::text, true);
  execute 'set local role authenticated';
end $$;

create function tests.as_anon() returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role": "anon"}', true);
  execute 'set local role anon';
end $$;

create function tests.as_owner() returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end $$;

grant execute on all functions in schema tests to anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Fixtures: hostels A and B
-- ---------------------------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'admin@a.test'),
  ('00000000-0000-4000-8000-0000000000a2', 'accounts@a.test'),
  ('00000000-0000-4000-8000-0000000000a3', 'frontdesk@a.test'),
  ('00000000-0000-4000-8000-0000000000b1', 'admin@b.test'),
  ('00000000-0000-4000-8000-0000000000d1', 'student1@a.test'),
  ('00000000-0000-4000-8000-0000000000d2', 'student2@a.test');

insert into public.tenants (id, slug, name, reference_prefix, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'hostel-a', 'Hostel A', 'HA', 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'hostel-b', 'Hostel B', 'HB', 'active');

insert into public.tenant_memberships (tenant_id, user_id, role, permission_set_id, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a1', 'hostel_admin', null, 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a2', 'staff',
     (select id from public.permission_sets where key = 'accounts' and is_system), 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a3', 'staff',
     (select id from public.permission_sets where key = 'front_desk' and is_system), 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '00000000-0000-4000-8000-0000000000b1', 'hostel_admin', null, 'active');

insert into public.residents (id, tenant_id, user_id, full_name, email) values
  ('60000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d1', 'Student One', 'student1@a.test'),
  ('60000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d2', 'Student Two', 'student2@a.test'),
  ('60000000-0000-4000-8000-0000000000b1', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', null, 'Student Bee', 'student@b.test');

insert into public.booking_periods (id, tenant_id, name, kind, starts_on, ends_on, status) values
  ('10000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'A Year', 'academic_year', '2026-09-01', '2027-07-31', 'open');

insert into public.room_types (id, tenant_id, name, slug, occupancy, is_published) values
  ('20000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '2 in a room', '2-in-a-room', 2, true);

insert into public.booking_requests
  (id, tenant_id, reference, resident_id, booking_period_id, room_type_id, status, quoted_amount_minor, decided_at, idempotency_key) values
  ('70000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-7K3Q9P', '60000000-0000-4000-8000-0000000000a1',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid());

-- Invoice 1: Student One's booking invoice, built as a draft, then issued.
-- Invoice 2: a draft for Student One (students never see drafts).
-- Invoice 3: Hostel B.
insert into public.invoices (id, tenant_id, kind, resident_id, booking_request_id) values
  ('e0000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'booking',
   '60000000-0000-4000-8000-0000000000a1', '70000000-0000-4000-8000-0000000000a1'),
  ('e0000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'other',
   '60000000-0000-4000-8000-0000000000a1', null),
  ('e0000000-0000-4000-8000-0000000000b1', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'other',
   '60000000-0000-4000-8000-0000000000b1', null);

insert into public.invoice_items (id, tenant_id, invoice_id, kind, description, unit_amount_minor) values
  ('e1000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'e0000000-0000-4000-8000-0000000000a1', 'rent', 'Rent, A Year', 450000),
  ('e1000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'e0000000-0000-4000-8000-0000000000a1', 'discount', 'Early payment', -50000),
  ('e1000000-0000-4000-8000-0000000000a3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'e0000000-0000-4000-8000-0000000000a2', 'fee', 'Key replacement', 5000);

-- ---------------------------------------------------------------------------------------------
-- Structure
-- ---------------------------------------------------------------------------------------------
select ok((select bool_and(relforcerowsecurity) from pg_class
  where oid in ('public.invoices'::regclass, 'public.invoice_items'::regclass, 'public.payments'::regclass, 'public.refunds'::regclass)),
  'the four finance tables force RLS');
select ok(not has_table_privilege('authenticated', 'private.tenant_counters', 'select,insert,update,delete'),
  'signed-in users cannot touch the number counters');
select ok(not has_table_privilege('anon', 'private.tenant_counters', 'select,insert,update,delete'),
  'visitors cannot touch the number counters');

-- ---------------------------------------------------------------------------------------------
-- Drafts: lines set the total
-- ---------------------------------------------------------------------------------------------
select is((select total_minor from public.invoices where id = 'e0000000-0000-4000-8000-0000000000a1'),
  400000::bigint, 'a draft total follows its lines (rent minus discount)');
select lives_ok($$update public.invoice_items set quantity = 2 where id = 'e1000000-0000-4000-8000-0000000000a3'$$,
  'a draft line can change');
select is((select total_minor from public.invoices where id = 'e0000000-0000-4000-8000-0000000000a2'),
  10000::bigint, 'and the draft total follows');
select throws_ok($$insert into public.invoice_items (tenant_id, invoice_id, kind, description, unit_amount_minor)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'e0000000-0000-4000-8000-0000000000a1', 'rent', 'Negative rent', -100)$$,
  '23514', null, 'only discounts and adjustments may be negative');
select throws_ok($$insert into public.invoices (tenant_id, kind, resident_id, currency)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'other', '60000000-0000-4000-8000-0000000000a1', 'USD')$$,
  '23514', null, 'invoices are in GHS only (P5-I)');
select throws_ok($$insert into public.invoices (tenant_id, kind, resident_id)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'booking', '60000000-0000-4000-8000-0000000000a1')$$,
  '23514', null, 'a booking invoice names its booking');
select throws_ok($$insert into public.invoices (tenant_id, kind, resident_id)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'other', '60000000-0000-4000-8000-0000000000b1')$$,
  '23503', null, 'an invoice cannot bill another hostel''s resident (composite FK)');
select throws_ok($$update public.invoices set status = 'issued' where id = 'e0000000-0000-4000-8000-0000000000a2'$$,
  '23514', null, 'an invoice cannot be issued without a number');

-- ---------------------------------------------------------------------------------------------
-- Criterion 1: an issued invoice is fixed
-- ---------------------------------------------------------------------------------------------
select lives_ok($$update public.invoices set status = 'issued', number = 'INV-2026-00001', issued_at = now(), due_on = '2026-09-01'
  where id = 'e0000000-0000-4000-8000-0000000000a1'$$, 'a draft can be issued with a number');
select throws_ok($$update public.invoices set total_minor = 1 where id = 'e0000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'an issued total cannot change');
select throws_ok($$update public.invoices set due_on = '2027-01-01' where id = 'e0000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'an issued due date cannot change');
select throws_ok($$insert into public.invoice_items (tenant_id, invoice_id, kind, description, unit_amount_minor)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'e0000000-0000-4000-8000-0000000000a1', 'fee', 'Late add', 100)$$,
  '55000', null, 'lines cannot be added to an issued invoice');
select throws_ok($$update public.invoice_items set unit_amount_minor = 1 where id = 'e1000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'lines of an issued invoice cannot change');
select throws_ok($$delete from public.invoice_items where id = 'e1000000-0000-4000-8000-0000000000a2'$$,
  '55000', null, 'lines of an issued invoice cannot be removed');
select throws_ok($$delete from public.invoices where id = 'e0000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'an issued invoice cannot be deleted');
select throws_ok($$update public.invoices set status = 'draft' where id = 'e0000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'an issued invoice cannot return to draft');
select throws_ok($$insert into public.invoices (tenant_id, kind, resident_id, booking_request_id)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'booking', '60000000-0000-4000-8000-0000000000a1', '70000000-0000-4000-8000-0000000000a1')$$,
  '23505', null, 'a booking has one live booking invoice (P5-A)');
select throws_ok($$update public.invoices set status = 'void', voided_at = now() where id = 'e0000000-0000-4000-8000-0000000000a2'$$,
  '23514', null, 'voiding needs a reason');

-- ---------------------------------------------------------------------------------------------
-- Payments
-- ---------------------------------------------------------------------------------------------
select throws_ok($$insert into public.payments (tenant_id, invoice_id, resident_id, method, amount_minor, paid_on, status)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'e0000000-0000-4000-8000-0000000000a1', '60000000-0000-4000-8000-0000000000a1',
          'cash', 100000, '2026-08-01', 'initiated')$$,
  '23514', null, 'a manual payment needs evidence (P5-C)');
select throws_ok($$insert into public.payments (tenant_id, invoice_id, resident_id, method, amount_minor, paid_on, status, evidence_path)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'e0000000-0000-4000-8000-0000000000a1', '60000000-0000-4000-8000-0000000000a1',
          'cash', 100000, '2026-08-01', 'succeeded', 'x/payments/p/slip.jpg')$$,
  '23514', null, 'a succeeded payment needs a receipt number and confirmation');
select lives_ok($$insert into public.payments (id, tenant_id, invoice_id, resident_id, method, amount_minor, paid_on, status,
    evidence_path, receipt_number, confirmed_at, confirmed_via, recorded_by)
  values ('f0000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'e0000000-0000-4000-8000-0000000000a1',
          '60000000-0000-4000-8000-0000000000a1', 'momo_direct', 500000, '2026-08-01', 'succeeded',
          'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/payments/f1/slip.jpg', 'RCT-2026-00001', now(), 'manual',
          '00000000-0000-4000-8000-0000000000a2')$$,
  'a manual payment with evidence and a receipt number is accepted');
select throws_ok($$update public.payments set amount_minor = 1 where id = 'f0000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'a payment amount cannot change');
select throws_ok($$update public.payments set evidence_path = null where id = 'f0000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'payment evidence cannot be removed (P5-C)');
select throws_ok($$update public.payments set receipt_number = 'RCT-2026-00009' where id = 'f0000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'a receipt number cannot change');
select throws_ok($$update public.payments set status = 'failed' where id = 'f0000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'a succeeded payment can only become reversed');
select throws_ok($$delete from public.payments where id = 'f0000000-0000-4000-8000-0000000000a1'$$,
  '42501', null, 'payments cannot be deleted');

-- P5-B: the paid amount may exceed the total; the balance goes negative (credit).
update public.invoices set amount_paid_minor = 500000, status = 'paid' where id = 'e0000000-0000-4000-8000-0000000000a1';
select is((select balance_minor from public.invoices where id = 'e0000000-0000-4000-8000-0000000000a1'),
  -100000::bigint, 'an overpaid invoice shows the extra as credit (P5-B)');
select throws_ok($$update public.invoices set amount_refunded_minor = 600000 where id = 'e0000000-0000-4000-8000-0000000000a1'$$,
  '23514', null, 'an invoice cannot refund more than was paid');

-- ---------------------------------------------------------------------------------------------
-- Refunds (D-15)
-- ---------------------------------------------------------------------------------------------
select throws_ok($$insert into public.refunds (tenant_id, payment_id, amount_minor, reason, status, requested_by, approved_by, decided_at)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'f0000000-0000-4000-8000-0000000000a1', 100000, 'Overpaid', 'approved',
          '00000000-0000-4000-8000-0000000000a2', '00000000-0000-4000-8000-0000000000a2', now())$$,
  '23514', null, 'a refund cannot be approved by its requester');
insert into public.refunds (id, tenant_id, payment_id, amount_minor, reason, requested_by) values
  ('f1000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'f0000000-0000-4000-8000-0000000000a1',
   100000, 'Overpaid', '00000000-0000-4000-8000-0000000000a2');
select throws_ok($$update public.refunds set status = 'processed', processed_at = now(), provider_refund_reference = 'MOMO-1'
  where id = 'f1000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'a refund must be approved before it is processed');
select throws_ok($$update public.refunds set amount_minor = 1 where id = 'f1000000-0000-4000-8000-0000000000a1'$$,
  '55000', null, 'a refund amount cannot change');

-- ---------------------------------------------------------------------------------------------
-- Audit
-- ---------------------------------------------------------------------------------------------
select is((select count(*)::int from public.audit_logs
  where action in ('invoices.created', 'payments.created', 'refunds.created')
    and entity_id in ('e0000000-0000-4000-8000-0000000000a1', 'f0000000-0000-4000-8000-0000000000a1', 'f1000000-0000-4000-8000-0000000000a1')),
  3, 'creating an invoice, a payment and a refund is audited');

-- ---------------------------------------------------------------------------------------------
-- Visitors and students
-- ---------------------------------------------------------------------------------------------
select tests.as_anon();
select throws_ok('select * from public.invoices', '42501', null, 'anon cannot read invoices');

select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select is((select array_agg(id) from public.invoices), array['e0000000-0000-4000-8000-0000000000a1'::uuid],
  'a student sees their issued invoice but not their draft');
select is((select count(*)::int from public.invoice_items), 2, 'a student sees the lines of their issued invoice only');
select is((select count(*)::int from public.payments) + (select count(*)::int from public.refunds), 2,
  'a student sees their own payment and refund');
select throws_ok($$insert into public.payments (tenant_id, invoice_id, resident_id, method, amount_minor, paid_on, evidence_path)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'e0000000-0000-4000-8000-0000000000a1', '60000000-0000-4000-8000-0000000000a1',
          'cash', 1, '2026-08-01', 'x')$$,
  '42501', null, 'a student cannot record a payment directly');

select tests.as_user('00000000-0000-4000-8000-0000000000d2');
select is((select count(*)::int from public.invoices where id = 'e0000000-0000-4000-8000-0000000000a1')
        + (select count(*)::int from public.payments where id = 'f0000000-0000-4000-8000-0000000000a1')
        + (select count(*)::int from public.refunds where id = 'f1000000-0000-4000-8000-0000000000a1'),
  0, 'a student cannot see another student''s invoice, payment or refund (swapped id)');

-- ---------------------------------------------------------------------------------------------
-- Staff by permission and hostel
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select is((select count(*)::int from public.invoices), 2, 'accounts staff (finance.read) see every invoice in their hostel, drafts too');
select throws_ok($$update public.invoices set notes = 'x' where id = 'e0000000-0000-4000-8000-0000000000a2'$$,
  '42501', null, 'staff cannot update invoices directly');

select tests.as_user('00000000-0000-4000-8000-0000000000a3');
select is((select count(*)::int from public.invoices) + (select count(*)::int from public.payments), 0,
  'front desk without finance.read sees no invoices or payments');

select tests.as_user('00000000-0000-4000-8000-0000000000b1', 'aal2');
select is((select array_agg(id) from public.invoices), array['e0000000-0000-4000-8000-0000000000b1'::uuid],
  'another hostel''s admin sees only their own hostel''s invoices');

-- ---------------------------------------------------------------------------------------------
-- D-16: while a hostel is suspended, students still read their invoices; staff lose access
-- ---------------------------------------------------------------------------------------------
select tests.as_owner();
update public.tenants set status = 'suspended', suspended_at = now(), suspension_reason = 'Test' where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select is((select count(*)::int from public.invoices), 1, 'a student still reads their invoice while the hostel is suspended (D-16)');
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select is((select count(*)::int from public.invoices), 0, 'staff of a suspended hostel read no invoices');

select tests.as_owner();
select * from finish();
rollback;
