-- Phase 4, task 8. my_stays and update_my_resident_profile: a student sees and changes only their
-- own data (Phase 4 acceptance criterion 4), within the allowed fields.
begin;
select plan(18);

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
  ('00000000-0000-4000-8000-0000000000d1', 's1@a.test'),
  ('00000000-0000-4000-8000-0000000000d2', 's2@a.test');

insert into public.tenants (id, slug, name, reference_prefix, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'hostel-a', 'Hostel A', 'HA', 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'hostel-b', 'Hostel B', 'HB', 'active');
insert into public.tenant_settings (tenant_id) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
insert into public.tenant_memberships (tenant_id, user_id, role, permission_set_id, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a1', 'hostel_admin', null, 'active');

insert into public.residents (id, tenant_id, user_id, full_name, email, phone_e164) values
  ('60000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d1', 'Student One', 's1@a.test', '+233201234567'),
  ('60000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d2', 'Student Two', 's2@a.test', null),
  ('60000000-0000-4000-8000-0000000000b1', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '00000000-0000-4000-8000-0000000000d1', 'Student One', 's1@a.test', null);

insert into public.booking_periods (id, tenant_id, name, kind, starts_on, ends_on, status) values
  ('10000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'A Year', 'academic_year', '2026-09-01', '2027-07-31', 'open');
insert into public.room_types (id, tenant_id, name, slug, occupancy, is_published) values
  ('20000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '2 in a room', '2-in-a-room', 2, true);
insert into public.rooms (id, tenant_id, room_type_id, label, block, floor) values
  ('30000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20000000-0000-4000-8000-0000000000a1', 'A101', 'Block A', '1');
insert into public.beds (id, tenant_id, room_id, label) values
  ('40000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30000000-0000-4000-8000-0000000000a1', 'A');

insert into public.booking_requests
  (id, tenant_id, reference, resident_id, booking_period_id, room_type_id, status, quoted_amount_minor, quoted_deposit_minor, decided_at, idempotency_key) values
  ('70000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA1', '60000000-0000-4000-8000-0000000000a1',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'approved', 450000, 100000, now(), gen_random_uuid()),
  ('70000000-0000-4000-8000-0000000000a2', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'HA-AAAAA2', '60000000-0000-4000-8000-0000000000a2',
   '10000000-0000-4000-8000-0000000000a1', '20000000-0000-4000-8000-0000000000a1', 'submitted', 450000, 100000, null, gen_random_uuid());
insert into public.reservations (id, tenant_id, booking_request_id, room_type_id, booking_period_id, status, hold_expires_at) values
  ('90000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '70000000-0000-4000-8000-0000000000a1',
   '20000000-0000-4000-8000-0000000000a1', '10000000-0000-4000-8000-0000000000a1', 'held', now() + interval '100 hours');

select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select public.assign_bed('90000000-0000-4000-8000-0000000000a1', '40000000-0000-4000-8000-0000000000a1');

-- ---------------------------------------------------------------------------------------------
-- my_stays
-- ---------------------------------------------------------------------------------------------
select tests.as_anon();
select throws_ok($$select * from public.my_stays('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$, '42501', null, 'anon cannot call my_stays');

select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select is((select count(*)::int from public.my_stays('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')), 1, 'a student sees their own booking');
select is((select reference || ' ' || request_status || ' ' || reservation_status || ' ' || allocation_status
           from public.my_stays('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')), 'HA-AAAAA1 approved held assigned',
  'the stay shows the request, hold and bed status');
select is((select room_block || ' / ' || room_label || ' / ' || bed_label from public.my_stays('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')),
  'Block A / A101 / A', 'the student sees their room and bed although they cannot read the beds table');
select is((select count(*)::int from public.beds), 0, 'the beds table itself stays hidden from students');
select is((select count(*)::int from public.my_stays('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')), 0,
  'the same student sees nothing of hostel A when asking about hostel B');

select tests.as_user('00000000-0000-4000-8000-0000000000d2');
select is((select string_agg(reference, ',') from public.my_stays('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')), 'HA-AAAAA2',
  'another student sees only their own request');

select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select is((select count(*)::int from public.my_stays('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')), 0,
  'staff without a resident record get no stays from the student function');

-- ---------------------------------------------------------------------------------------------
-- update_my_resident_profile
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select throws_ok($$update public.residents set phone_e164 = '+233200000000' where id = '60000000-0000-4000-8000-0000000000a1'$$,
  '42501', null, 'a student cannot update their row directly');
select throws_ok($$select public.update_my_resident_profile('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '0201234567', null, null, null, null, null, null)$$,
  '22023', null, 'phones must be in international format');
select throws_ok($$select public.update_my_resident_profile('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '+233201234567', null, null, null, 'Mum', null, null)$$,
  '22023', null, 'an emergency contact needs a phone');
select lives_ok($$select public.update_my_resident_profile('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '+233201234568',
  'University of Ghana', 'BSc Computer Science', '200', 'Ama Mensah', '+233241112222', 'Mother')$$,
  'a student updates their own profile and emergency contact');
select is((select phone_e164 || ' ' || programme from public.residents where id = '60000000-0000-4000-8000-0000000000a1'),
  '+233201234568 BSc Computer Science', 'the profile fields are saved');
select is((select emergency_contact_name || ' ' || emergency_contact_phone || ' ' || emergency_contact_relationship
           from public.get_resident_sensitive('60000000-0000-4000-8000-0000000000a1')),
  'Ama Mensah +233241112222 Mother', 'the emergency contact is saved and readable by the student');
select is((select full_name from public.residents where id = '60000000-0000-4000-8000-0000000000a1'), 'Student One',
  'the name is not something the student can change here');

select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select throws_ok($$select public.update_my_resident_profile('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '+233201234568', null, null, null, null, null, null)$$,
  '42501', null, 'someone who is not a resident of the hostel cannot use it');

select tests.as_owner();
select is((select after ->> 'emergency_contact_phone' from public.audit_logs where action = 'residents.updated'
           and entity_id = '60000000-0000-4000-8000-0000000000a1' order by id desc limit 1), '***222',
  'the audit log masks the emergency phone');
select is((select after ->> 'emergency_contact_name' from public.audit_logs where action = 'residents.updated'
           and entity_id = '60000000-0000-4000-8000-0000000000a1' order by id desc limit 1), '[redacted]',
  'the audit log redacts the emergency contact''s name');

select * from finish();
rollback;
