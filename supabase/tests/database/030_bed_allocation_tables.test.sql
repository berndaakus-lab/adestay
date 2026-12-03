-- Phase 4, task 1. bed_allocations and check_events: constraints (including the EXCLUDE guard
-- against double allocation), append-only events, audit, isolation and RBAC
-- (docs/DATABASE_DESIGN.md Â§4.4, docs/RBAC_MATRIX.md Â§3-Â§4).
begin;
select plan(28);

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
-- Fixtures: hostels A and B active, Z (check-event visibility across hostels)
-- ---------------------------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'admin@a.test'),
  ('00000000-0000-4000-8000-0000000000a2', 'frontdesk@a.test'),
  ('00000000-0000-4000-8000-0000000000a3', 'maintenance@a.test'),
  ('00000000-0000-4000-8000-0000000000b1', 'admin@b.test'),
  ('00000000-0000-4000-8000-0000000000d1', 'student1@a.test'),
  ('00000000-0000-4000-8000-0000000000d2', 'student2@a.test');

insert into public.tenants (id, slug, name, reference_prefix, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'hostel-a', 'Hostel A', 'HA', 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'hostel-b', 'Hostel B', 'HB', 'active'),
  ('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'hostel-z', 'Hostel Z', 'HZ', 'active');

insert into public.tenant_memberships (tenant_id, user_id, role, permission_set_id, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a1', 'hostel_admin', null, 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a2', 'staff',
     (select id from public.permission_sets where key = 'front_desk' and is_system), 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a3', 'staff',
     (select id from public.permission_sets where key = 'maintenance' and is_system), 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '00000000-0000-4000-8000-0000000000b1', 'hostel_admin', null, 'active');

insert into public.residents (id, tenant_id, user_id, full_name, email) values
  ('60000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d1', 'Student One', 'student1@a.test'),
  ('60000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d2', 'Student Two', 'student2@a.test'),
  ('60000000-0000-4000-8000-0000000000d1', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', null, 'Student Zed', 'student@z.test');

insert into public.booking_periods (id, tenant_id, name, kind, starts_on, ends_on, status) values
  ('10000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'A Year', 'academic_year', '2026-09-01', '2027-07-31', 'open'),
  ('10000000-0000-4000-8000-0000000000d1', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'Z Year', 'academic_year', '2026-09-01', '2027-07-31', 'open');

insert into public.room_types (id, tenant_id, name, slug, occupancy, is_published) values
  ('20000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '2 in a room', '2-in-a-room', 2, true),
  ('20000000-0000-4000-8000-0000000000d1', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'Z Single', 'single', 1, true);

insert into public.rooms (id, tenant_id, room_type_id, label) values
  ('30000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-0000000000a1', 'A101'),
  ('30000000-0000-4000-8000-0000000000d1', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', '20000000-0000-4000-8000-0000000000d1', 'Z1');

insert into public.beds (id, tenant_id, room_id, label) values
  ('40000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'A'),
  ('40000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'B'),
  ('40000000-0000-4000-8000-0000000000d1', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', '30000000-0000-4000-8000-0000000000d1', 'A');

insert into public.booking_requests
  (id, tenant_id, reference, resident_id, booking_period_id, room_type_id, status, quoted_amount_minor, decided_at, idempotency_key) values
  ('70000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-7K3Q9P', '60000000-0000-4000-8000-0000000000a1',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid()),
  ('70000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-8M4R0T', '60000000-0000-4000-8000-0000000000a2',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid()),
  ('70000000-0000-4000-8000-0000000000d1', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'HZ-7K3Q9P', '60000000-0000-4000-8000-0000000000d1',
   '10000000-0000-4000-8000-0000000000d1', '20000000-0000-4000-8000-0000000000d1', 'approved', 700000, now(), gen_random_uuid());

insert into public.reservations (id, tenant_id, booking_request_id, room_type_id, booking_period_id, status, hold_expires_at) values
  ('90000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a1',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'held', now() + interval '120 hours'),
  ('90000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a2',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'held', now() + interval '120 hours'),
  ('90000000-0000-4000-8000-0000000000d1', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', '70000000-0000-4000-8000-0000000000d1',
   '20000000-0000-4000-8000-0000000000d1', '10000000-0000-4000-8000-0000000000d1', 'held', now() + interval '120 hours');

insert into public.bed_allocations (id, tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay) values
  ('b0000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a1',
   '40000000-0000-4000-8000-0000000000a1', '60000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', '[2026-09-01,2027-08-01)'),
  ('b0000000-0000-4000-8000-0000000000d1', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', '90000000-0000-4000-8000-0000000000d1',
   '40000000-0000-4000-8000-0000000000d1', '60000000-0000-4000-8000-0000000000d1', '10000000-0000-4000-8000-0000000000d1', '[2026-09-01,2027-08-01)');

insert into public.check_events (id, tenant_id, bed_allocation_id, kind, checklist) values
  ('c0000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'b0000000-0000-4000-8000-0000000000a1', 'check_in', '{"id_sighted": true}'),
  ('c0000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'b0000000-0000-4000-8000-0000000000a1', 'key_issued', '{}'),
  ('c0000000-0000-4000-8000-0000000000d1', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'b0000000-0000-4000-8000-0000000000d1', 'check_in', '{}');

-- ---------------------------------------------------------------------------------------------
-- Structure
-- ---------------------------------------------------------------------------------------------
select ok((select relforcerowsecurity from pg_class where oid = 'public.bed_allocations'::regclass), 'bed_allocations forces RLS');
select ok((select relforcerowsecurity from pg_class where oid = 'public.check_events'::regclass), 'check_events forces RLS');

-- ---------------------------------------------------------------------------------------------
-- Constraints (as the owner, so only the database rules apply)
-- ---------------------------------------------------------------------------------------------
select throws_ok($$insert into public.bed_allocations (tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a1',
          '60000000-0000-4000-8000-0000000000a2', '10000000-0000-4000-8000-0000000000a1', '[2027-01-01,2027-02-01)')$$,
  '23P01', null, 'a bed cannot be allocated twice for overlapping dates (EXCLUDE guard)');
select lives_ok($$insert into public.bed_allocations (tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay, status, ended_at, ended_reason)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a1',
          '60000000-0000-4000-8000-0000000000a2', '10000000-0000-4000-8000-0000000000a1', '[2027-01-01,2027-02-01)', 'cancelled', now(), 'Test')$$,
  'a cancelled allocation does not hold the bed');
select lives_ok($$insert into public.bed_allocations (tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a1',
          '60000000-0000-4000-8000-0000000000a2', '10000000-0000-4000-8000-0000000000a1', '[2027-08-01,2027-09-01)')$$,
  'the same bed can be allocated for dates that do not overlap');
select throws_ok($$insert into public.bed_allocations (tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a2',
          '60000000-0000-4000-8000-0000000000a2', '10000000-0000-4000-8000-0000000000a1', '[2026-09-01,2027-08-01)')$$,
  '23505', null, 'a reservation has at most one live allocation');
select throws_ok($$insert into public.bed_allocations (tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay, status, ended_at, ended_reason)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a2',
          '60000000-0000-4000-8000-0000000000a2', '10000000-0000-4000-8000-0000000000a1', '[2026-09-01,)', 'cancelled', now(), 'x')$$,
  '23514', null, 'a stay must have both ends');
select throws_ok($$update public.bed_allocations set status = 'cancelled', ended_at = now() where id = 'b0000000-0000-4000-8000-0000000000a1'$$,
  '23514', null, 'an ended allocation needs a reason');
select throws_ok($$update public.bed_allocations set status = 'occupied' where id = 'b0000000-0000-4000-8000-0000000000a1'$$,
  '23514', null, 'an occupied allocation needs a check-in time');
select throws_ok($$insert into public.bed_allocations (tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay, status, ended_at, ended_reason)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000d1',
          '60000000-0000-4000-8000-0000000000a2', '10000000-0000-4000-8000-0000000000a1', '[2028-01-01,2028-02-01)', 'cancelled', now(), 'x')$$,
  '23503', null, 'an allocation cannot use another hostel''s bed (composite FK)');
select throws_ok($$delete from public.beds where id = '40000000-0000-4000-8000-0000000000a1'$$,
  '23503', null, 'a bed with allocations cannot be deleted');
select throws_ok($$insert into public.check_events (tenant_id, bed_allocation_id, kind)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'b0000000-0000-4000-8000-0000000000a1', 'arrived')$$,
  '23514', null, 'check event kinds are fixed');
select throws_ok($$update public.check_events set notes = 'changed' where id = 'c0000000-0000-4000-8000-0000000000a1'$$,
  '42501', null, 'check events cannot be changed');
select throws_ok($$delete from public.check_events where id = 'c0000000-0000-4000-8000-0000000000a1'$$,
  '42501', null, 'check events cannot be deleted');

-- ---------------------------------------------------------------------------------------------
-- Audit
-- ---------------------------------------------------------------------------------------------
select is((select count(*)::int from public.audit_logs where action = 'bed_allocations.created' and entity_id = 'b0000000-0000-4000-8000-0000000000a1'),
  1, 'creating an allocation is audited');
select is((select count(*)::int from public.audit_logs where action = 'check_events.created' and entity_id = 'c0000000-0000-4000-8000-0000000000a1'),
  1, 'recording a check event is audited');

-- ---------------------------------------------------------------------------------------------
-- Visitors
-- ---------------------------------------------------------------------------------------------
select tests.as_anon();
select throws_ok('select * from public.bed_allocations', '42501', null, 'anon cannot read allocations');
select throws_ok('select * from public.check_events', '42501', null, 'anon cannot read check events');

-- ---------------------------------------------------------------------------------------------
-- Students see only their own
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select is((select count(*)::int from public.bed_allocations), 1, 'a student sees their own allocation');
select is((select array_agg(kind) from public.check_events), array['check_in'], 'a student sees their check-in but not key records');
select throws_ok($$insert into public.bed_allocations (tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a2',
          '60000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', '[2028-01-01,2028-02-01)')$$,
  '42501', null, 'a student cannot insert an allocation directly');

select tests.as_user('00000000-0000-4000-8000-0000000000d2');
select is((select count(*)::int from public.bed_allocations where resident_id = '60000000-0000-4000-8000-0000000000a1'),
  0, 'a student cannot see another student''s allocation (swapped id)');
select is((select count(*)::int from public.check_events where bed_allocation_id = 'b0000000-0000-4000-8000-0000000000a1'),
  0, 'a student cannot see another student''s check events (swapped id)');

-- ---------------------------------------------------------------------------------------------
-- Staff by permission and tenant
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select is((select count(*)::int from public.check_events), 2, 'front desk (checkin.manage) sees all check events in their hostel');

select tests.as_user('00000000-0000-4000-8000-0000000000a3');
select is((select count(*)::int from public.check_events), 0, 'maintenance staff without checkin.manage see no check events');

select tests.as_user('00000000-0000-4000-8000-0000000000b1');
select is((select count(*)::int from public.bed_allocations), 0, 'another hostel''s admin sees no allocations');
select throws_ok($$update public.bed_allocations set ended_reason = 'x' where id = 'b0000000-0000-4000-8000-0000000000a1'$$,
  '42501', null, 'staff cannot update allocations directly');

select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select is((select count(*)::int from public.bed_allocations), 3, 'the hostel admin sees every allocation in their hostel');

select tests.as_owner();
select * from finish();
rollback;
