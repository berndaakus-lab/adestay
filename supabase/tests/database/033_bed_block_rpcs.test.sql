-- Phase 4, task 4. block_bed / release_bed_block (Phase 4 acceptance criterion 3): blocking an
-- occupied bed is refused, blocking a free bed reduces capacity; direct writes are withdrawn.
begin;
select plan(16);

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

create function tests.remaining() returns int
language sql security definer as $$
  select remaining_beds from app.room_type_availability('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10000000-0000-4000-8000-0000000000a1')
  where room_type_id = '20000000-0000-4000-8000-0000000000a1'
$$;

grant execute on all functions in schema tests to anon, authenticated;

insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'admin@a.test'),
  ('00000000-0000-4000-8000-0000000000a2', 'frontdesk@a.test'),
  ('00000000-0000-4000-8000-0000000000b1', 'admin@b.test'),
  ('00000000-0000-4000-8000-0000000000d1', 's1@a.test');

insert into public.tenants (id, slug, name, reference_prefix, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'hostel-a', 'Hostel A', 'HA', 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'hostel-b', 'Hostel B', 'HB', 'active');
insert into public.tenant_settings (tenant_id) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');

insert into public.tenant_memberships (tenant_id, user_id, role, permission_set_id, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a1', 'hostel_admin', null, 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a2', 'staff',
     (select id from public.permission_sets where key = 'front_desk' and is_system), 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '00000000-0000-4000-8000-0000000000b1', 'hostel_admin', null, 'active');

insert into public.residents (id, tenant_id, user_id, full_name, email) values
  ('60000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d1', 'Student One', 's1@a.test');

insert into public.booking_periods (id, tenant_id, name, kind, starts_on, ends_on, status) values
  ('10000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'A Year', 'academic_year', '2026-09-01', '2027-07-31', 'open');

insert into public.room_types (id, tenant_id, name, slug, occupancy, is_published) values
  ('20000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '2 in a room', '2-in-a-room', 2, true);
insert into public.rooms (id, tenant_id, room_type_id, label) values
  ('30000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-0000000000a1', 'A101');
insert into public.beds (id, tenant_id, room_id, label) values
  ('40000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'A'),
  ('40000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'B');

insert into public.booking_requests
  (id, tenant_id, reference, resident_id, booking_period_id, room_type_id, status, quoted_amount_minor, decided_at, idempotency_key) values
  ('70000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA1', '60000000-0000-4000-8000-0000000000a1',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid());
insert into public.reservations (id, tenant_id, booking_request_id, room_type_id, booking_period_id, status, hold_expires_at, confirmed_at) values
  ('90000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a1',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'confirmed', null, now());
insert into public.bed_allocations (tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay, status, checked_in_at) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a1',
   '60000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', '[2026-09-01,2027-08-01)', 'occupied', now());

-- ---------------------------------------------------------------------------------------------
-- Direct writes are withdrawn
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select throws_ok($$insert into public.bed_blocks (tenant_id, bed_id, blocked, reason)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '40000000-0000-4000-8000-0000000000a2', '[2026-10-01,2026-10-05)', 'Direct')$$,
  '42501', null, 'staff can no longer insert bed blocks directly');
select is(tests.remaining(), 1, 'one of two beds is free before any block');

-- ---------------------------------------------------------------------------------------------
-- Permissions and input
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select throws_ok($$select * from public.block_bed('40000000-0000-4000-8000-0000000000a2', '2026-10-01', '2026-10-05', 'Leak')$$,
  '42501', null, 'front desk (no inventory.manage) cannot block beds');
select tests.as_user('00000000-0000-4000-8000-0000000000b1', 'aal2');
select throws_ok($$select * from public.block_bed('40000000-0000-4000-8000-0000000000a2', '2026-10-01', '2026-10-05', 'Leak')$$,
  '42501', null, 'another hostel''s admin cannot block beds');

select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select throws_ok($$select * from public.block_bed('40000000-0000-4000-8000-0000000000a2', '2026-10-05', '2026-10-01', 'Leak')$$,
  '22023', null, 'the end date cannot be before the start');
select throws_ok($$select * from public.block_bed('40000000-0000-4000-8000-0000000000a2', '2026-10-01', '2026-10-05', 'x')$$,
  '22023', null, 'a block needs a reason');

-- ---------------------------------------------------------------------------------------------
-- Criterion 3
-- ---------------------------------------------------------------------------------------------
select throws_ok($$select * from public.block_bed('40000000-0000-4000-8000-0000000000a1', '2026-10-01', '2026-10-05', 'Leak')$$,
  'AS409', null, 'blocking an occupied bed is refused');
select is((select overcommitted from public.block_bed('40000000-0000-4000-8000-0000000000a2', '2026-10-01', '2026-10-05', 'Ceiling leak')),
  false, 'blocking a free bed succeeds without overcommitting');
select is(tests.remaining(), 0, 'blocking a free bed reduces capacity');
select is((select created_by from public.bed_blocks where reason = 'Ceiling leak'), '00000000-0000-4000-8000-0000000000a1'::uuid,
  'the block records who made it');
select throws_ok($$select * from public.block_bed('40000000-0000-4000-8000-0000000000a2', '2026-10-03', '2026-10-09', 'Again')$$,
  'AS409', null, 'a second block over the same days is refused');
select throws_ok($$select public.assign_bed('90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a2')$$,
  '55000', null, 'a reservation with a bed cannot be assigned another (sanity)');

-- Release
select lives_ok($$select public.release_bed_block((select id from public.bed_blocks where reason = 'Ceiling leak'))$$,
  'the admin releases the block');
select is(tests.remaining(), 1, 'releasing the block restores capacity');
select throws_ok($$select public.release_bed_block((select id from public.bed_blocks where reason = 'Ceiling leak'))$$,
  '55000', null, 'a released block cannot be released again');

-- A block on a free bed when every bed is reserved is allowed, with a warning
select tests.as_owner();
with r as (
  insert into public.residents (tenant_id, full_name, email) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Student Two', 's2@a.test')
  returning id
)
insert into public.booking_requests
  (id, tenant_id, reference, resident_id, booking_period_id, room_type_id, status, quoted_amount_minor, decided_at, idempotency_key)
select '70000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA2', r.id,
  '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid()
from r;
insert into public.reservations (tenant_id, booking_request_id, room_type_id, booking_period_id, status, hold_expires_at) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a2', '20000000-0000-4000-8000-0000000000a1',
   '10000000-0000-4000-8000-0000000000a1', 'held', now() + interval '120 hours');
select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select is((select overcommitted from public.block_bed('40000000-0000-4000-8000-0000000000a2', '2026-11-01', '2026-11-03', 'Pest control')),
  true, 'a block that leaves fewer beds than reservations warns that the room type is overcommitted');

select tests.as_owner();
select * from finish();
rollback;
