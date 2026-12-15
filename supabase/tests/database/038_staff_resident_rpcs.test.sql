-- Phase 4, task 12. update_resident, update_resident_sensitive and set_resident_blocked: only staff
-- with residents.manage (plus residents.read_sensitive for sensitive fields), only in their hostel.
begin;
select plan(22);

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
  ('00000000-0000-4000-8000-0000000000a2', 'desk@a.test'),
  ('00000000-0000-4000-8000-0000000000b1', 'admin@b.test'),
  ('00000000-0000-4000-8000-0000000000d1', 's1@a.test');

insert into public.tenants (id, slug, name, reference_prefix, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'hostel-a', 'Hostel A', 'HA', 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'hostel-b', 'Hostel B', 'HB', 'active');
insert into public.tenant_memberships (tenant_id, user_id, role, permission_set_id, status) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a1', 'hostel_admin', null, 'active'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000a2', 'staff',
     (select id from public.permission_sets where key = 'front_desk' and is_system), 'active'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '00000000-0000-4000-8000-0000000000b1', 'hostel_admin', null, 'active');

insert into public.residents (id, tenant_id, user_id, full_name, email, phone_e164) values
  ('60000000-0000-4000-8000-0000000000a1', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '00000000-0000-4000-8000-0000000000d1', 'Student One', 's1@a.test', '+233201234567');

-- ---------------------------------------------------------------------------------------------
-- Who may call
-- ---------------------------------------------------------------------------------------------
select tests.as_anon();
select throws_ok($$select public.update_resident('60000000-0000-4000-8000-0000000000a1', 'X Y', 'x@a.test', null, null, null, null)$$,
  '42501', null, 'anon cannot edit a resident');

select tests.as_user('00000000-0000-4000-8000-0000000000d1');
select throws_ok($$select public.update_resident('60000000-0000-4000-8000-0000000000a1', 'New Name', 's1@a.test', null, null, null, null)$$,
  '42501', null, 'a student cannot change their own name through the staff RPC');

select tests.as_user('00000000-0000-4000-8000-0000000000a2', 'aal2');
select throws_ok($$select public.update_resident('60000000-0000-4000-8000-0000000000a1', 'X Y', 'x@a.test', null, null, null, null)$$,
  '42501', null, 'front desk (no residents.manage) cannot edit');
select throws_ok($$select public.update_resident_sensitive('60000000-0000-4000-8000-0000000000a1', 'female', null, null, null, null)$$,
  '42501', null, 'front desk cannot edit sensitive fields either');
select throws_ok($$select public.set_resident_blocked('60000000-0000-4000-8000-0000000000a1', true, 'Unpaid fees')$$,
  '42501', null, 'front desk cannot block');

select tests.as_user('00000000-0000-4000-8000-0000000000b1', 'aal2');
select throws_ok($$select public.update_resident('60000000-0000-4000-8000-0000000000a1', 'X Y', 'x@a.test', null, null, null, null)$$,
  '42501', null, 'another hostel''s admin cannot edit');
select throws_ok($$select public.set_resident_blocked('60000000-0000-4000-8000-0000000000a1', true, 'Unpaid fees')$$,
  '42501', null, 'another hostel''s admin cannot block');
select throws_ok($$select public.update_resident('60000000-0000-4000-8000-00000000ffff', 'X Y', 'x@a.test', null, null, null, null)$$,
  '42501', null, 'an unknown resident gives the same error');

-- ---------------------------------------------------------------------------------------------
-- Edits by the hostel admin
-- ---------------------------------------------------------------------------------------------
select tests.as_user('00000000-0000-4000-8000-0000000000a1', 'aal2');
select lives_ok($$select public.update_resident('60000000-0000-4000-8000-0000000000a1', '  Ama Mensah ', 'AMA@Example.com', '+233241234567', 'KNUST', 'Nursing', '200')$$,
  'the hostel admin edits the record');
select is((select full_name || ' ' || email::text || ' ' || phone_e164 || ' ' || level from public.residents where id = '60000000-0000-4000-8000-0000000000a1'),
  'Ama Mensah ama@example.com +233241234567 200', 'values are trimmed and the email is lower case');
select throws_ok($$select public.update_resident('60000000-0000-4000-8000-0000000000a1', 'Ama', null, null, null, null, null)$$,
  '22023', null, 'an email or phone is required');
select throws_ok($$select public.update_resident('60000000-0000-4000-8000-0000000000a1', 'Ama', 'not-an-email', null, null, null, null)$$,
  '22023', null, 'the email is checked');
select throws_ok($$select public.update_resident('60000000-0000-4000-8000-0000000000a1', 'A', 'a@a.test', null, null, null, null)$$,
  '22023', null, 'the name needs 2 characters');

select lives_ok($$select public.update_resident_sensitive('60000000-0000-4000-8000-0000000000a1', 'female', 'UG-2027-001', 'Kojo Mensah', '+233200000001', 'Father')$$,
  'the hostel admin edits sensitive fields');
select is((select gender || ' ' || student_id_number || ' ' || emergency_contact_name from public.get_resident_sensitive('60000000-0000-4000-8000-0000000000a1')),
  'female UG-2027-001 Kojo Mensah', 'sensitive fields are saved');
select throws_ok($$select public.update_resident_sensitive('60000000-0000-4000-8000-0000000000a1', 'other', null, null, null, null)$$,
  '22023', null, 'gender must be a listed value');
select throws_ok($$select public.update_resident_sensitive('60000000-0000-4000-8000-0000000000a1', null, null, 'Kojo', null, null)$$,
  '22023', null, 'emergency name and phone go together');

-- ---------------------------------------------------------------------------------------------
-- Block and unblock
-- ---------------------------------------------------------------------------------------------
select is(public.set_resident_blocked('60000000-0000-4000-8000-0000000000a1', true, 'Damaged property twice'), 'blocked', 'the admin blocks with a reason');
select throws_ok($$select public.set_resident_blocked('60000000-0000-4000-8000-0000000000a1', true, 'Again')$$,
  '55000', null, 'blocking twice is refused');
select is(public.set_resident_blocked('60000000-0000-4000-8000-0000000000a1', false, 'Paid for the damage'), 'applicant',
  'unblocking a resident with no stay returns them to applicant');
select throws_ok($$select public.set_resident_blocked('60000000-0000-4000-8000-0000000000a1', true, 'x')$$,
  '22023', null, 'a block needs a real reason');

select tests.as_owner();
select is((select count(*)::int from public.audit_logs where entity_id = '60000000-0000-4000-8000-0000000000a1'
            and action in ('resident.block', 'resident.unblock')), 2, 'block and unblock are audited');

select * from finish();
rollback;
