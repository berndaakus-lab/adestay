-- Phase 4, task 2. assign_bed and release_bed: permissions, guards (state, room type override,
-- gender policy, blocks, double assignment) and release rules (BOOKING_AND_PAYMENT_FLOWS §2.3, §4).
begin;
select plan(27);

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
-- Fixtures: hostel A (two room types, five beds) and hostel B
-- ---------------------------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'admin@a.test'),
  ('00000000-0000-4000-8000-0000000000a2', 'frontdesk@a.test'),
  ('00000000-0000-4000-8000-0000000000b1', 'admin@b.test'),
  ('00000000-0000-4000-8000-0000000000d1', 's1@a.test'),
  ('00000000-0000-4000-8000-0000000000d2', 's2@a.test'),
  ('00000000-0000-4000-8000-0000000000d3', 's3@a.test'),
  ('00000000-0000-4000-8000-0000000000d4', 's4@a.test');

insert into public.tenants (id, slug, name, reference_prefix, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'hostel-a', 'Hostel A', 'HA', 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'hostel-b', 'Hostel B', 'HB', 'active');
insert into public.tenant_settings (tenant_id) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');

insert into public.tenant_memberships (tenant_id, user_id, role, permission_set_id, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a1', 'hostel_admin', null, 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a2', 'staff',
     (select id from public.permission_sets where key = 'front_desk' and is_system), 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '00000000-0000-4000-8000-0000000000b1', 'hostel_admin', null, 'active');

insert into public.residents (id, tenant_id, user_id, full_name, email, gender) values
  ('60000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d1', 'Student One', 's1@a.test', 'male'),
  ('60000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d2', 'Student Two', 's2@a.test', 'female'),
  ('60000000-0000-4000-8000-0000000000a3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d3', 'Student Three', 's3@a.test', null),
  ('60000000-0000-4000-8000-0000000000a4', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d4', 'Student Four', 's4@a.test', null);

insert into public.booking_periods (id, tenant_id, name, kind, starts_on, ends_on, status) values
  ('10000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'A Year', 'academic_year', '2026-09-01', '2027-07-31', 'open');

insert into public.room_types (id, tenant_id, name, slug, occupancy, is_published, gender_policy) values
  ('20000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '4 in a room', '4-in-a-room', 4, true, 'any'),
  ('20000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Female single', 'female-single', 1, true, 'female');

insert into public.rooms (id, tenant_id, room_type_id, label) values
  ('30000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-0000000000a1', 'A101'),
  ('30000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-0000000000a2', 'F201');

insert into public.beds (id, tenant_id, room_id, label, status) values
  ('40000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'A', 'active'),
  ('40000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'B', 'active'),
  ('40000000-0000-4000-8000-0000000000a3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'C', 'maintenance'),
  ('40000000-0000-4000-8000-0000000000a4', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'D', 'active'),
  ('40000000-0000-4000-8000-0000000000a5', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a2', 'A', 'active');

insert into public.bed_blocks (tenant_id, bed_id, blocked, reason) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '40000000-0000-4000-8000-0000000000a4', '[2026-10-01,2026-11-01)', 'Painting');

insert into public.booking_requests
  (id, tenant_id, reference, resident_id, booking_period_id, room_type_id, status, quoted_amount_minor, decided_at, idempotency_key) values
  ('70000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA1', '60000000-0000-4000-8000-0000000000a1',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid()),
  ('70000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA2', '60000000-0000-4000-8000-0000000000a2',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid()),
  ('70000000-0000-4000-8000-0000000000a3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA3', '60000000-0000-4000-8000-0000000000a3',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid()),
  ('70000000-0000-4000-8000-0000000000a4', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA4', '60000000-0000-4000-8000-0000000000a4',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid());

insert into public.reservations (id, tenant_id, booking_request_id, room_type_id, booking_period_id, status, hold_expires_at) values
  ('90000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a1',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'held', now() + interval '120 hours'),
  ('90000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a2',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'held', now() + interval '120 hours'),
  ('90000000-0000-4000-8000-0000000000a3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a3',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'held', now() - interval '1 hour'),
  ('90000000-0000-4000-8000-0000000000a4', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a4',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'held', now() + interval '120 hours');

-- ---------------------------------------------------------------------------------------------
-- Who may assign
-- ---------------------------------------------------------------------------------------------
select tests.as_anon();
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a1')$$,
  '42501', null, 'anon cannot assign beds');
select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a1')$$,
  '42501', null, 'a student cannot assign a bed to themselves');
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a1')$$,
  '42501', null, 'front desk (no allocations.manage) cannot assign beds');
select tests.as_user('00000000-0000-4000-8000-0000000000b1', 'aal2');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a1')$$,
  '42501', null, 'another hostel''s admin cannot assign beds');

-- ---------------------------------------------------------------------------------------------
-- Assigning
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select isnt(public.assign_bed('90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a1'), null,
  'the hostel admin assigns a bed to a held reservation');
select is((select stay from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a1'),
  '[2026-09-01,2027-08-01)'::daterange, 'the stay covers the whole booking period');
select is((select assigned_by from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a1'),
  '00000000-0000-4000-8000-0000000000a1'::uuid, 'the allocation records who assigned it');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a2')$$,
  '55000', null, 'a reservation with a bed cannot get a second one (move instead)');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a1')$$,
  'AS409', null, 'a bed already assigned for those dates is refused');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a3')$$,
  '55000', null, 'a bed under maintenance cannot be assigned');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a4')$$,
  'AS409', null, 'a bed blocked during the stay cannot be assigned');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a3', '40000000-0000-4000-8000-0000000000a2')$$,
  '55000', null, 'an overdue hold cannot get a bed');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a5')$$,
  '22023', null, 'a bed of another room type needs a reason');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a5', 'ok')$$,
  '22023', null, 'the override reason must be at least 3 characters');
select isnt(public.assign_bed('90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a5', 'Upgrade agreed with student'), null,
  'a bed of another room type can be assigned with a reason');
select is((select override_reason from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a2'),
  'Upgrade agreed with student', 'the override reason is kept on the allocation');

-- Release
select throws_ok($$select public.release_bed((select id from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a2'), ' ')$$,
  '22023', null, 'releasing a bed needs a reason');
select lives_ok($$select public.release_bed((select id from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a2'), 'Room change')$$,
  'the hostel admin releases an assigned bed');
select is((select status from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a2'),
  'cancelled', 'a released allocation is cancelled');
select throws_ok($$select public.release_bed((select id from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a2'), 'Again')$$,
  '55000', null, 'a released allocation cannot be released again');

-- Settings: payment before allocation, gender policy
select tests.as_owner();
update public.tenant_settings set require_payment_before_allocation = true where tenant_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a4', '40000000-0000-4000-8000-0000000000a2')$$,
  '55000', null, 'with payment required first, a held reservation cannot get a bed');
select tests.as_owner();
update public.tenant_settings set require_payment_before_allocation = false, gender_policy_enforced = true
  where tenant_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
update public.room_types set gender_policy = 'female' where id = '20000000-0000-4000-8000-0000000000a1';
select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a4', '40000000-0000-4000-8000-0000000000a2')$$,
  '55000', null, 'a student without a matching gender cannot get a bed in a gendered room');
select isnt(public.assign_bed('90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a2'), null,
  'a female student gets a bed in a female room');

-- Occupied allocations are ended by check-out, not release
select tests.as_owner();
update public.bed_allocations set status = 'occupied', checked_in_at = now()
  where reservation_id = '90000000-0000-4000-8000-0000000000a1';
select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select throws_ok($$select public.release_bed((select id from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a1'), 'Leaving')$$,
  '55000', null, 'an occupied bed cannot be released');
select tests.as_user('00000000-0000-4000-8000-0000000000b1', 'aal2');
select throws_ok($$select public.release_bed((select id from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a1' limit 1), 'Leaving')$$,
  '42501', null, 'another hostel''s admin cannot release beds');

select tests.as_owner();
select is((select count(*)::int from public.audit_logs where action = 'bed_allocations.created'), 3, 'each assignment is audited');
select is((select count(*)::int from public.audit_logs where action = 'bed_allocations.updated'
  and after ->> 'status' = 'cancelled'), 1, 'the release is audited');

select * from finish();
rollback;
