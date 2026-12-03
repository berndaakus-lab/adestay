-- Phase 4, task 5. Ending a reservation (cancel, expiry) cancels its assigned bed and frees it.
begin;
select plan(10);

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

grant execute on all functions in schema tests to anon, authenticated;

insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'admin@a.test'),
  ('00000000-0000-4000-8000-0000000000d1', 's1@a.test'),
  ('00000000-0000-4000-8000-0000000000d2', 's2@a.test'),
  ('00000000-0000-4000-8000-0000000000d3', 's3@a.test');

insert into public.tenants (id, slug, name, reference_prefix, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'hostel-a', 'Hostel A', 'HA', 'active');
insert into public.tenant_settings (tenant_id) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
insert into public.tenant_memberships (tenant_id, user_id, role, permission_set_id, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a1', 'hostel_admin', null, 'active');

insert into public.residents (id, tenant_id, user_id, full_name, email) values
  ('60000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d1', 'Student One', 's1@a.test'),
  ('60000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d2', 'Student Two', 's2@a.test'),
  ('60000000-0000-4000-8000-0000000000a3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d3', 'Student Three', 's3@a.test');

insert into public.booking_periods (id, tenant_id, name, kind, starts_on, ends_on, status) values
  ('10000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Next year', 'academic_year',
   current_date + 60, current_date + 400, 'open');
insert into public.room_types (id, tenant_id, name, slug, occupancy, is_published) values
  ('20000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '4 in a room', '4-in-a-room', 4, true);
insert into public.rooms (id, tenant_id, room_type_id, label) values
  ('30000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-0000000000a1', 'A101');
insert into public.beds (id, tenant_id, room_id, label) values
  ('40000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'A'),
  ('40000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'B'),
  ('40000000-0000-4000-8000-0000000000a3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'C');

insert into public.booking_requests
  (id, tenant_id, reference, resident_id, booking_period_id, room_type_id, status, quoted_amount_minor, decided_at, idempotency_key)
select ('70000000-0000-4000-8000-0000000000a' || n)::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA' || n,
       ('60000000-0000-4000-8000-0000000000a' || n)::uuid, '10000000-0000-4000-8000-0000000000a1',
       '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid()
from generate_series(1, 3) n;

-- 1: held (to cancel); 2: held and overdue (to expire); 3: confirmed with the student checked in.
insert into public.reservations (id, tenant_id, booking_request_id, room_type_id, booking_period_id, status, hold_expires_at, confirmed_at) values
  ('90000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a1',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'held', now() + interval '100 hours', null),
  ('90000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a2',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'held', now() + interval '1 hour', null),
  ('90000000-0000-4000-8000-0000000000a3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a3',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'confirmed', null, now());

select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select public.assign_bed('90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a1');
select public.assign_bed('90000000-0000-4000-8000-0000000000a2', '40000000-0000-4000-8000-0000000000a2');
select public.assign_bed('90000000-0000-4000-8000-0000000000a3', '40000000-0000-4000-8000-0000000000a3');

-- ---------------------------------------------------------------------------------------------
-- Cancellation
-- ---------------------------------------------------------------------------------------------
select lives_ok($$select public.cancel_booking_request('70000000-0000-4000-8000-0000000000a1', 'Student changed plans')$$,
  'staff cancel a booking that has a bed');
select is((select status || ' / ' || ended_reason from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a1'),
  'cancelled / Booking cancelled', 'cancelling the booking cancels its bed');
select is((select count(*)::int from public.bed_allocations where bed_id = '40000000-0000-4000-8000-0000000000a1' and status in ('assigned', 'occupied')),
  0, 'the bed is free again');

-- ---------------------------------------------------------------------------------------------
-- Expiry (the job runs as the owner with a controlled clock)
-- ---------------------------------------------------------------------------------------------
select tests.as_owner();
select ok((select count(*) from app.expire_reservations(now() + interval '2 hours')) >= 0, 'the expiry job runs');
select is((select status from public.reservations where id = '90000000-0000-4000-8000-0000000000a2'), 'expired', 'the overdue hold expired');
select is((select status || ' / ' || ended_reason from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a2'),
  'cancelled / Hold expired', 'the expired hold''s bed is cancelled');
select is((select status from public.reservations where id = '90000000-0000-4000-8000-0000000000a1'), 'cancelled',
  'the cancelled reservation is left alone by the job');

-- ---------------------------------------------------------------------------------------------
-- A checked-in student's bed is never dropped silently
-- ---------------------------------------------------------------------------------------------
update public.bed_allocations set status = 'occupied', checked_in_at = now()
  where reservation_id = '90000000-0000-4000-8000-0000000000a3';
select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select throws_ok($$select public.cancel_booking_request('70000000-0000-4000-8000-0000000000a3', 'Wrong student')$$,
  '55000', null, 'a booking whose student has checked in cannot be cancelled');
select is((select status from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a3'),
  'occupied', 'the checked-in student keeps the bed');

select tests.as_owner();
select is((select count(*)::int from public.audit_logs where action = 'bed_allocations.updated' and after ->> 'status' = 'cancelled'),
  2, 'both automatic cancellations are audited');

select * from finish();
rollback;
