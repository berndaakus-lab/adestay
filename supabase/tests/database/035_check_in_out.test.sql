-- Phase 4, task 7. check_in, check_out and mark_no_show: the check-in guard with the payment
-- threshold stub and audited admin override (Phase 4 criterion 5), resident status, no-show rule.
begin;
select plan(30);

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
  ('00000000-0000-4000-8000-0000000000a2', 'frontdesk@a.test'),
  ('00000000-0000-4000-8000-0000000000a3', 'maintenance@a.test'),
  ('00000000-0000-4000-8000-0000000000d1', 's1@a.test'),
  ('00000000-0000-4000-8000-0000000000d2', 's2@a.test'),
  ('00000000-0000-4000-8000-0000000000d3', 's3@a.test'),
  ('00000000-0000-4000-8000-0000000000d4', 's4@a.test'),
  ('00000000-0000-4000-8000-0000000000d5', 's5@a.test');

insert into public.tenants (id, slug, name, reference_prefix, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'hostel-a', 'Hostel A', 'HA', 'active');
insert into public.tenant_settings (tenant_id, min_paid_percent_for_checkin) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 100);
insert into public.tenant_memberships (tenant_id, user_id, role, permission_set_id, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a1', 'hostel_admin', null, 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a2', 'staff',
     (select id from public.permission_sets where key = 'front_desk' and is_system), 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a3', 'staff',
     (select id from public.permission_sets where key = 'maintenance' and is_system), 'active');

insert into public.residents (id, tenant_id, user_id, full_name, email)
select ('60000000-0000-4000-8000-0000000000a' || n)::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
       ('00000000-0000-4000-8000-0000000000d' || n)::uuid, 'Student ' || n, 's' || n || '@a.test'
from generate_series(1, 5) n;

insert into public.booking_periods (id, tenant_id, name, kind, starts_on, ends_on, status) values
  ('10000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Current', 'semester', current_date - 10, current_date + 110, 'open'),
  ('10000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Next', 'semester', current_date + 3, current_date + 120, 'open');
insert into public.room_types (id, tenant_id, name, slug, occupancy, is_published) values
  ('20000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '6 in a room', '6-in-a-room', 6, true);
insert into public.rooms (id, tenant_id, room_type_id, label) values
  ('30000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-0000000000a1', 'A101');
insert into public.beds (id, tenant_id, room_id, label)
select ('40000000-0000-4000-8000-0000000000a' || n)::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'B' || n
from generate_series(1, 5) n;

-- 1 confirmed, 2 held, 3 held, 4 confirmed (no-show), 5 held in the next period (too early for a no-show).
insert into public.booking_requests
  (id, tenant_id, reference, resident_id, booking_period_id, room_type_id, status, quoted_amount_minor, decided_at, idempotency_key)
select ('70000000-0000-4000-8000-0000000000a' || n)::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA' || n,
       ('60000000-0000-4000-8000-0000000000a' || n)::uuid,
       case when n = 5 then '10000000-0000-4000-8000-0000000000a2'::uuid else '10000000-0000-4000-8000-0000000000a1'::uuid end,
       '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, now(), gen_random_uuid()
from generate_series(1, 5) n;
insert into public.reservations (id, tenant_id, booking_request_id, room_type_id, booking_period_id, status, hold_expires_at, confirmed_at)
select ('90000000-0000-4000-8000-0000000000a' || n)::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', ('70000000-0000-4000-8000-0000000000a' || n)::uuid,
       '20000000-0000-4000-8000-0000000000a1',
       case when n = 5 then '10000000-0000-4000-8000-0000000000a2'::uuid else '10000000-0000-4000-8000-0000000000a1'::uuid end,
       case when n in (1, 4) then 'confirmed' else 'held' end,
       case when n in (1, 4) then null else now() + interval '100 hours' end,
       case when n in (1, 4) then now() end
from generate_series(1, 5) n;

select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select public.assign_bed(('90000000-0000-4000-8000-0000000000a' || n)::uuid, ('40000000-0000-4000-8000-0000000000a' || n)::uuid)
from generate_series(1, 5) n;
select tests.as_owner();

create function tests.alloc(n int) returns uuid language sql security definer as $$
  select id from public.bed_allocations where reservation_id = ('90000000-0000-4000-8000-0000000000a' || n)::uuid and status <> 'cancelled'
  order by created_at desc limit 1
$$;
grant execute on function tests.alloc(int) to authenticated;

-- ---------------------------------------------------------------------------------------------
-- Who may check students in
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select throws_ok($$select public.check_in(tests.alloc(1), '{"id_sighted": true}')$$, '42501', null, 'a student cannot check themselves in');
select tests.as_user('00000000-0000-4000-8000-0000000000a3');
select throws_ok($$select public.check_in(tests.alloc(1), '{"id_sighted": true}')$$, '42501', null, 'maintenance staff cannot check students in');

-- ---------------------------------------------------------------------------------------------
-- Check-in (front desk)
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select throws_ok($$select public.check_in(tests.alloc(1), '{"id_sighted": false}')$$, '22023', null, 'check-in needs the ID to be sighted');
select throws_ok($$select public.check_in(tests.alloc(1), '[1, 2]')$$, '22023', null, 'the checklist must be an object');
select isnt(public.check_in(tests.alloc(1), '{"id_sighted": true, "keys": 1}', 'Arrived with parent'), null,
  'front desk checks in a confirmed booking');
select throws_ok($$select public.check_in(tests.alloc(1), '{"id_sighted": true}')$$, '55000', null, 'a student cannot be checked in twice');

select tests.as_owner();
select is((select status from public.bed_allocations where id = tests.alloc(1)), 'occupied', 'the bed is occupied');
select is((select status from public.reservations where id = '90000000-0000-4000-8000-0000000000a1'), 'fulfilled', 'the reservation is fulfilled');
select is((select status from public.residents where id = '60000000-0000-4000-8000-0000000000a1'), 'active', 'the student is now an active resident');
select is((select checklist ->> 'keys' from public.check_events where bed_allocation_id = tests.alloc(1) and kind = 'check_in'), '1',
  'the checklist is kept on the check-in event');

-- ---------------------------------------------------------------------------------------------
-- Criterion 5: payment threshold (stub: held = 0 % paid) and the audited admin override
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select throws_ok($$select public.check_in(tests.alloc(2), '{"id_sighted": true}')$$, 'AS402', null,
  'an unpaid (held) booking cannot be checked in');
select throws_ok($$select public.check_in(tests.alloc(2), '{"id_sighted": true}', null, 'Paying at the desk')$$, 'AS402', null,
  'front desk cannot override the payment threshold');
select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select throws_ok($$select public.check_in(tests.alloc(2), '{"id_sighted": true}', null, 'x')$$, '22023', null,
  'the override reason must be at least 3 characters');
select isnt(public.check_in(tests.alloc(2), '{"id_sighted": true}', null, 'Sponsor letter received'), null,
  'the hostel admin overrides the threshold with a reason');
select tests.as_owner();
select is((select override_reason from public.check_events where bed_allocation_id = tests.alloc(2) and kind = 'check_in'),
  'Sponsor letter received', 'the override reason is kept on the check-in event');
select is((select count(*)::int from public.audit_logs where action = 'checkin.override' and entity_id = tests.alloc(2)::text
  and after ->> 'reason' = 'Sponsor letter received' and actor_user_id = '00000000-0000-4000-8000-0000000000a1'), 1,
  'the override is audited with who and why');
select is((select confirmed_at is not null from public.reservations where id = '90000000-0000-4000-8000-0000000000a2'), true,
  'an overridden booking is fulfilled with a confirmation time');

update public.tenant_settings set min_paid_percent_for_checkin = 0 where tenant_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select isnt(public.check_in(tests.alloc(3), '{"id_sighted": true}'), null, 'with a 0 % threshold front desk checks in without an override');
select tests.as_owner();
select is((select override_reason from public.check_events where bed_allocation_id = tests.alloc(3) and kind = 'check_in'),
  null, 'no override is recorded when none was needed');

-- ---------------------------------------------------------------------------------------------
-- Check-out
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select throws_ok($$select public.check_out(tests.alloc(4), '{}')$$, '55000', null, 'a student who has not arrived cannot be checked out');
select throws_ok($$select public.check_out(tests.alloc(1), '{}', null, -5)$$, '22023', null, 'damage cannot be negative');
select isnt(public.check_out(tests.alloc(1), '{"keys_returned": true}', 'Room clean', 2500), null, 'front desk checks a student out');
select tests.as_owner();
select is((select status from public.bed_allocations where id = tests.alloc(1)), 'vacated', 'the bed is vacated');
select is((select status from public.residents where id = '60000000-0000-4000-8000-0000000000a1'), 'former', 'with no other stay the student becomes a former resident');
select is((select damage_minor from public.check_events where bed_allocation_id = tests.alloc(1) and kind = 'check_out'), 2500::bigint,
  'damage is recorded on the check-out event');

-- ---------------------------------------------------------------------------------------------
-- No-show (D-5: from 7 days after the stay starts)
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select throws_ok($$select public.mark_no_show(tests.alloc(5))$$, '55000', null, 'a no-show cannot be marked before 7 days after the start');
select isnt(public.mark_no_show(tests.alloc(4), 'No contact'), null, 'front desk marks a no-show 10 days after the start');
select tests.as_owner();
select is((select status || ' / ' || ended_reason from public.bed_allocations where reservation_id = '90000000-0000-4000-8000-0000000000a4'),
  'cancelled / No-show', 'the no-show''s bed is cancelled');
select is((select r.status || ' / ' || br.status from public.reservations r join public.booking_requests br on br.id = r.booking_request_id
  where r.id = '90000000-0000-4000-8000-0000000000a4'), 'cancelled / cancelled', 'the reservation and request are cancelled');

-- Students see their own arrival but not no-show records
select tests.as_user('00000000-0000-4000-8000-0000000000d4');
select is((select count(*)::int from public.check_events), 0, 'a student does not see their no-show record');

select tests.as_owner();
select * from finish();
rollback;
