-- Phase 4, task 9. Announcements: staff with announcements.manage write them; current residents
-- read published, unexpired items for their hostel and period; nobody else does.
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

insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'admin@a.test'),
  ('00000000-0000-4000-8000-0000000000a2', 'frontdesk@a.test'),
  ('00000000-0000-4000-8000-0000000000b1', 'admin@b.test'),
  ('00000000-0000-4000-8000-0000000000d1', 'year@a.test'),
  ('00000000-0000-4000-8000-0000000000d2', 'semester@a.test'),
  ('00000000-0000-4000-8000-0000000000d3', 'applicant@a.test');

insert into public.tenants (id, slug, name, reference_prefix, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'hostel-a', 'Hostel A', 'HA', 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'hostel-b', 'Hostel B', 'HB', 'active');
insert into public.tenant_memberships (tenant_id, user_id, role, permission_set_id, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a1', 'hostel_admin', null, 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a2', 'staff',
     (select id from public.permission_sets where key = 'front_desk' and is_system), 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '00000000-0000-4000-8000-0000000000b1', 'hostel_admin', null, 'active');

insert into public.residents (id, tenant_id, user_id, full_name, email)
select ('60000000-0000-4000-8000-0000000000a' || n)::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
       ('00000000-0000-4000-8000-0000000000d' || n)::uuid, 'Student ' || n, 's' || n || '@a.test'
from generate_series(1, 3) n;

insert into public.booking_periods (id, tenant_id, name, kind, starts_on, ends_on, status) values
  ('10000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Year', 'academic_year', current_date - 30, current_date + 300, 'open'),
  ('10000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Semester', 'semester', current_date - 30, current_date + 90, 'open'),
  ('10000000-0000-4000-8000-0000000000b1', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'B Year', 'academic_year', current_date - 30, current_date + 300, 'open');
insert into public.room_types (id, tenant_id, name, slug, occupancy, is_published) values
  ('20000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Room', 'room', 4, true);

-- Student 1: confirmed for the year. Student 2: held for the semester. Student 3: request only.
insert into public.booking_requests
  (id, tenant_id, reference, resident_id, booking_period_id, room_type_id, status, quoted_amount_minor, decided_at, idempotency_key) values
  ('70000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA1', '60000000-0000-4000-8000-0000000000a1',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 1000, now(), gen_random_uuid()),
  ('70000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA2', '60000000-0000-4000-8000-0000000000a2',
   '10000000-0000-4000-8000-0000000000a2', '20000000-0000-4000-8000-0000000000a1', 'approved', 1000, now(), gen_random_uuid()),
  ('70000000-0000-4000-8000-0000000000a3', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA3', '60000000-0000-4000-8000-0000000000a3',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'submitted', 1000, null, gen_random_uuid());
insert into public.reservations (tenant_id, booking_request_id, room_type_id, booking_period_id, status, hold_expires_at, confirmed_at) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1',
   '10000000-0000-4000-8000-0000000000a1', 'confirmed', null, now()),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a2', '20000000-0000-4000-8000-0000000000a1',
   '10000000-0000-4000-8000-0000000000a2', 'held', now() + interval '100 hours', null);

-- ---------------------------------------------------------------------------------------------
-- Staff
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a2');
select throws_ok($$insert into public.announcements (tenant_id, title, body) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Water', 'Off on Monday')$$,
  '42501', null, 'front desk (no announcements.manage) cannot publish');

select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select throws_ok($$insert into public.announcements (tenant_id, title, body, audience) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Exams', 'Quiet hours', 'period')$$,
  '23514', null, 'a period audience needs a period');
select throws_ok($$insert into public.announcements (tenant_id, title, body, audience, booking_period_id)
  values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Exams', 'Quiet hours', 'period', '10000000-0000-4000-8000-0000000000b1')$$,
  '23503', null, 'a period from another hostel is refused');
select lives_ok($$insert into public.announcements (id, tenant_id, title, body, published_at)
  values ('a0000000-0000-4000-8000-000000000001', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Water outage', 'Water is off on Monday morning.', now() - interval '1 minute')$$,
  'the admin publishes to all residents');
select lives_ok($$insert into public.announcements (id, tenant_id, title, body, audience, booking_period_id, published_at)
  values ('a0000000-0000-4000-8000-000000000002', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Semester exams', 'Quiet hours from 9 pm.', 'period',
          '10000000-0000-4000-8000-0000000000a2', now() - interval '1 minute')$$,
  'the admin publishes to one period');
insert into public.announcements (id, tenant_id, title, body) values
  ('a0000000-0000-4000-8000-000000000003', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Draft notice', 'Not yet.');
insert into public.announcements (id, tenant_id, title, body, published_at, expires_at) values
  ('a0000000-0000-4000-8000-000000000004', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Old notice', 'Gone.', now() - interval '2 days', now() - interval '1 day'),
  ('a0000000-0000-4000-8000-000000000005', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Scheduled', 'Tomorrow.', now() + interval '1 day', null);
select is((select created_by from public.announcements where id = 'a0000000-0000-4000-8000-000000000001'),
  '00000000-0000-4000-8000-0000000000a1'::uuid, 'the author is taken from the session');
select is((select count(*)::int from public.announcements), 5, 'the admin sees drafts, scheduled and expired notices');
select throws_ok($$update public.announcements set created_by = '00000000-0000-4000-8000-0000000000a2' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', null, 'the author cannot be changed');
delete from public.announcements where id = 'a0000000-0000-4000-8000-000000000001';
select is((select count(*)::int from public.announcements where id = 'a0000000-0000-4000-8000-000000000001'), 1,
  'a published notice cannot be deleted');
delete from public.announcements where id = 'a0000000-0000-4000-8000-000000000003';
select is((select count(*)::int from public.announcements where id = 'a0000000-0000-4000-8000-000000000003'), 0,
  'a draft can be deleted');

select tests.as_user('00000000-0000-4000-8000-0000000000b1', 'aal2');
select is((select count(*)::int from public.announcements), 0, 'another hostel''s admin sees none of them');
select throws_ok($$insert into public.announcements (tenant_id, title, body) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Spoof', 'Hello')$$,
  '42501', null, 'another hostel''s admin cannot post to this hostel');

-- ---------------------------------------------------------------------------------------------
-- Residents
-- ---------------------------------------------------------------------------------------------
select tests.as_anon();
select throws_ok('select * from public.announcements', '42501', null, 'anon cannot read announcements');

select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select is((select array_agg(title order by title) from public.announcements), array['Water outage'],
  'a year resident sees the all-residents notice only (not the semester one, drafts, scheduled or expired)');
select throws_ok($$insert into public.announcements (tenant_id, title, body) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Party', 'Tonight')$$,
  '42501', null, 'a resident cannot post');

select tests.as_user('00000000-0000-4000-8000-0000000000d2');
select is((select array_agg(title order by title) from public.announcements), array['Semester exams', 'Water outage'],
  'a semester resident also sees the notice for their period');

select tests.as_user('00000000-0000-4000-8000-0000000000d3');
select is((select count(*)::int from public.announcements), 0, 'a student with only a request sees nothing');

-- Withdrawing a notice hides it at once
select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
update public.announcements set expires_at = now() - interval '1 second' where id = 'a0000000-0000-4000-8000-000000000001';
select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select is((select count(*)::int from public.announcements), 0, 'a withdrawn notice is no longer shown');

select tests.as_owner();
select is((select count(*)::int from public.audit_logs where entity_type = 'announcements' and action = 'announcements.created'), 5,
  'creating notices is audited');
select ok(has_function_privilege('authenticated', 'app.is_current_resident(uuid, uuid)', 'execute')
  and not has_function_privilege('anon', 'app.is_current_resident(uuid, uuid)', 'execute'),
  'the resident helper is callable by signed-in users only');

select * from finish();
rollback;
