-- Phase 4, task 3. move_bed: atomic move (Phase 4 criterion 2), guards and history.
begin;
select plan(20);

create schema tests;
grant usage on schema tests to anon, authenticated;

create function tests.as_user(p_user uuid, p_aal text default 'aal1') returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)::text, true);
  execute 'set local role authenticated';
end $$;

create function tests.as_owner() returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end $$;

-- Live allocations of a reservation, read as the owner (no RLS).
create function tests.live_count(p_reservation uuid) returns int
language sql security definer as $$
  select count(*)::int from public.bed_allocations where reservation_id = p_reservation and status in ('assigned', 'occupied')
$$;

grant execute on all functions in schema tests to anon, authenticated;

insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'admin@a.test'),
  ('00000000-0000-4000-8000-0000000000a2', 'frontdesk@a.test'),
  ('00000000-0000-4000-8000-0000000000d1', 's1@a.test'),
  ('00000000-0000-4000-8000-0000000000d2', 's2@a.test');

insert into public.tenants (id, slug, name, reference_prefix, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'hostel-a', 'Hostel A', 'HA', 'active');
insert into public.tenant_settings (tenant_id) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');

insert into public.tenant_memberships (tenant_id, user_id, role, permission_set_id, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a1', 'hostel_admin', null, 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a2', 'staff',
     (select id from public.permission_sets where key = 'front_desk' and is_system), 'active');

insert into public.residents (id, tenant_id, user_id, full_name, email) values
  ('60000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d1', 'Student One', 's1@a.test'),
  ('60000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d2', 'Student Two', 's2@a.test');

-- The period started 30 days ago, so an occupied move splits the stay at today.
insert into public.booking_periods (id, tenant_id, name, kind, starts_on, ends_on, status) values
  ('10000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Current', 'semester',
   current_date - 30, current_date + 120, 'open');

insert into public.room_types (id, tenant_id, name, slug, occupancy, is_published) values
  ('20000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '4 in a room', '4-in-a-room', 4, true),
  ('20000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Single', 'single', 1, true);

insert into public.rooms (id, tenant_id, room_type_id, label) values
  ('30000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-0000000000a1', 'A101'),
  ('30000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-0000000000a2', 'S1');

insert into public.beds (id, tenant_id, room_id, label) values
  ('40000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'A'),
  ('40000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'B'),
  ('40000000-0000-4000-8000-0000000000a3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'C'),
  ('40000000-0000-4000-8000-0000000000a4', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a2', 'A');

insert into public.booking_requests
  (id, tenant_id, reference, resident_id, booking_period_id, room_type_id, status, quoted_amount_minor, decided_at, idempotency_key) values
  ('70000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA1', '60000000-0000-4000-8000-0000000000a1',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid()),
  ('70000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA2', '60000000-0000-4000-8000-0000000000a2',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid());

insert into public.reservations (id, tenant_id, booking_request_id, room_type_id, booking_period_id, status, hold_expires_at, confirmed_at) values
  ('90000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a1',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'held', now() + interval '120 hours', null),
  ('90000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a2',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'confirmed', null, now());

-- Student One: assigned (not arrived) to bed A. Student Two: checked in on bed B.
insert into public.bed_allocations (id, tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay, status, checked_in_at) values
  ('b0000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a1',
   '40000000-0000-4000-8000-0000000000a1', '60000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1',
   daterange(current_date - 30, current_date + 120, '[]'), 'assigned', null),
  ('b0000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a2',
   '40000000-0000-4000-8000-0000000000a2', '60000000-0000-4000-8000-0000000000a2', '10000000-0000-4000-8000-0000000000a1',
   daterange(current_date - 30, current_date + 120, '[]'), 'occupied', now() - interval '29 days');

-- ---------------------------------------------------------------------------------------------
-- Permissions and input
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select throws_ok($$select public.move_bed('b0000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a3', 'Swap')$$,
  '42501', null, 'front desk (no allocations.manage) cannot move students');
select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select throws_ok($$select public.move_bed('b0000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a3', 'Swap')$$,
  '42501', null, 'a student cannot move themselves');

select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select throws_ok($$select public.move_bed('b0000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a3', '')$$,
  '22023', null, 'a move needs a reason');
select throws_ok($$select public.move_bed('b0000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a1', 'Same bed')$$,
  '22023', null, 'a move needs a different bed');

-- A refused move changes nothing (criterion 2: still exactly one live allocation)
select throws_ok($$select public.move_bed('b0000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a2', 'Swap')$$,
  'AS409', null, 'moving onto an occupied bed is refused');
select is(tests.live_count('90000000-0000-4000-8000-0000000000a1'), 1, 'after a refused move the student still has exactly one bed');
select is((select status from public.bed_allocations where id = 'b0000000-0000-4000-8000-0000000000a1'), 'assigned', 'the original allocation is untouched');

-- ---------------------------------------------------------------------------------------------
-- Move before arrival
-- ---------------------------------------------------------------------------------------------
select isnt(public.move_bed('b0000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a3', 'Wants the window bed'), null,
  'the admin moves an assigned student');
select is(tests.live_count('90000000-0000-4000-8000-0000000000a1'), 1, 'after the move the student has exactly one live bed');
select is((select bed_id from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a1' and status = 'assigned'),
  '40000000-0000-4000-8000-0000000000a3'::uuid, 'the live bed is the new one');
select is((select status || ' / ' || ended_reason from public.bed_allocations where id = 'b0000000-0000-4000-8000-0000000000a1'),
  'cancelled / Moved: Wants the window bed', 'the old allocation is cancelled with the reason');
select is((select moved_from_id from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a1' and status = 'assigned'),
  'b0000000-0000-4000-8000-0000000000a1'::uuid, 'the new allocation links to the old one');
select is((select override_reason from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a1' and status = 'assigned'),
  null, 'a move within the same room type is not an override');
select throws_ok($$select public.move_bed('b0000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a1', 'Back again')$$,
  '55000', null, 'an ended allocation cannot be moved');

-- ---------------------------------------------------------------------------------------------
-- Move after arrival: the stay is split at today
-- ---------------------------------------------------------------------------------------------
select isnt(public.move_bed('b0000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a4', 'Upgrade to single'), null,
  'the admin moves a checked-in student to another room type with a reason');
select is(tests.live_count('90000000-0000-4000-8000-0000000000a2'), 1, 'the checked-in student has exactly one live bed');
select is((select status || ' ' || upper(stay)::text from public.bed_allocations where id = 'b0000000-0000-4000-8000-0000000000a2'),
  'vacated ' || current_date::text, 'the old bed is vacated from today');
select is((select lower(stay) from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a2' and status = 'occupied'),
  current_date, 'the new bed is occupied from today');
select is((select override_reason from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a2' and status = 'occupied'),
  'Upgrade to single', 'a move to another room type keeps the reason as the override');
select is((select count(*)::int from public.bed_allocations where bed_id = '40000000-0000-4000-8000-0000000000a2' and status in ('assigned', 'occupied')),
  0, 'the old bed is free again');

select tests.as_owner();
select * from finish();
rollback;
