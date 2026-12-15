-- Phase 4, task 12: staff edit resident records and block or unblock a resident (RBAC_MATRIX:
-- residents.manage "Edit resident records, block a resident"). residents has no write grant for
-- authenticated, so these are the only staff write paths. Sensitive fields (gender, student ID
-- number, emergency contact) also need residents.read_sensitive, so nobody edits what they cannot see.

create function app.lock_resident_for_staff(p_resident_id uuid, p_permission text)
returns public.residents
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.residents;
begin
  if auth.uid() is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into v_row from public.residents r where r.id = p_resident_id for update;
  -- Same error whether the resident is missing or in another hostel: no enumeration.
  if not found or not app.has_permission(v_row.tenant_id, 'residents.manage')
     or (p_permission is not null and not app.has_permission(v_row.tenant_id, p_permission)) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  return v_row;
end;
$$;

revoke execute on function app.lock_resident_for_staff(uuid, text) from public, anon, authenticated;

create function public.update_resident(
  p_resident_id uuid,
  p_full_name text,
  p_email text,
  p_phone_e164 text,
  p_institution text,
  p_programme text,
  p_level text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := btrim(coalesce(p_full_name, ''));
  v_email text := lower(nullif(btrim(p_email), ''));
  v_phone text := nullif(btrim(p_phone_e164), '');
  v_institution text := nullif(btrim(p_institution), '');
  v_programme text := nullif(btrim(p_programme), '');
  v_level text := nullif(btrim(p_level), '');
begin
  perform app.lock_resident_for_staff(p_resident_id, null);

  if char_length(v_name) not between 2 and 120 then
    raise exception 'enter the full name' using errcode = '22023';
  end if;
  if v_email is null and v_phone is null then
    raise exception 'give an email address or a phone number' using errcode = '22023';
  end if;
  if v_email is not null and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'enter a valid email address' using errcode = '22023';
  end if;
  if v_phone is not null and v_phone !~ '^\+[1-9][0-9]{7,14}$' then
    raise exception 'enter phone numbers in international format' using errcode = '22023';
  end if;
  if char_length(coalesce(v_institution, '')) > 120 or char_length(coalesce(v_programme, '')) > 120
     or char_length(coalesce(v_level, '')) > 40 then
    raise exception 'a value is too long' using errcode = '22023';
  end if;

  update public.residents r
  set full_name = v_name,
      email = v_email,
      phone_e164 = v_phone,
      institution = v_institution,
      programme = v_programme,
      level = v_level
  where r.id = p_resident_id;
end;
$$;

create function public.update_resident_sensitive(
  p_resident_id uuid,
  p_gender text,
  p_student_id_number text,
  p_emergency_contact_name text,
  p_emergency_contact_phone text,
  p_emergency_contact_relationship text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_gender text := nullif(btrim(p_gender), '');
  v_student_id text := nullif(btrim(p_student_id_number), '');
  v_ec_name text := nullif(btrim(p_emergency_contact_name), '');
  v_ec_phone text := nullif(btrim(p_emergency_contact_phone), '');
  v_ec_rel text := nullif(btrim(p_emergency_contact_relationship), '');
begin
  perform app.lock_resident_for_staff(p_resident_id, 'residents.read_sensitive');

  if v_gender is not null and v_gender not in ('female', 'male', 'undisclosed') then
    raise exception 'choose a listed gender' using errcode = '22023';
  end if;
  if v_ec_phone is not null and v_ec_phone !~ '^\+[1-9][0-9]{7,14}$' then
    raise exception 'enter phone numbers in international format' using errcode = '22023';
  end if;
  if char_length(coalesce(v_student_id, '')) > 40 or char_length(coalesce(v_ec_name, '')) > 120
     or char_length(coalesce(v_ec_rel, '')) > 60 then
    raise exception 'a value is too long' using errcode = '22023';
  end if;
  if (v_ec_name is null) <> (v_ec_phone is null) then
    raise exception 'give both the emergency contact''s name and phone, or neither' using errcode = '22023';
  end if;

  update public.residents r
  set gender = v_gender,
      student_id_number = v_student_id,
      emergency_contact_name = v_ec_name,
      emergency_contact_phone = v_ec_phone,
      emergency_contact_relationship = v_ec_rel
  where r.id = p_resident_id;
end;
$$;

-- Block: the resident can no longer book (a new request from them is refused by the booking flow's
-- status check). Unblock restores the status their stays imply: active while checked in, former
-- after a stay, otherwise applicant.
create function public.set_resident_blocked(p_resident_id uuid, p_blocked boolean, p_reason text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.residents;
  v_reason text := nullif(btrim(p_reason), '');
  v_status text;
begin
  v_row := app.lock_resident_for_staff(p_resident_id, null);
  if p_blocked is null then
    raise exception 'choose block or unblock' using errcode = '22023';
  end if;
  if char_length(coalesce(v_reason, '')) not between 3 and 500 then
    raise exception 'give a reason' using errcode = '22023';
  end if;

  if p_blocked then
    if v_row.status = 'blocked' then
      raise exception 'already blocked' using errcode = '55000';
    end if;
    v_status := 'blocked';
  else
    if v_row.status <> 'blocked' then
      raise exception 'not blocked' using errcode = '55000';
    end if;
    v_status := case
      when exists (select 1 from public.bed_allocations a
                   where a.tenant_id = v_row.tenant_id and a.resident_id = v_row.id and a.status = 'occupied') then 'active'
      when exists (select 1 from public.bed_allocations a
                   where a.tenant_id = v_row.tenant_id and a.resident_id = v_row.id and a.status = 'vacated') then 'former'
      else 'applicant'
    end;
  end if;

  update public.residents r
  set status = v_status,
      blocked_reason = case when p_blocked then v_reason else null end
  where r.id = p_resident_id;

  perform app.write_audit(v_row.tenant_id, case when p_blocked then 'resident.block' else 'resident.unblock' end,
                          'residents', v_row.id::text, jsonb_build_object('status', v_row.status),
                          jsonb_build_object('status', v_status, 'reason', v_reason));
  return v_status;
end;
$$;

revoke execute on function public.update_resident(uuid, text, text, text, text, text, text) from public, anon;
grant execute on function public.update_resident(uuid, text, text, text, text, text, text) to authenticated;
revoke execute on function public.update_resident_sensitive(uuid, text, text, text, text, text) from public, anon;
grant execute on function public.update_resident_sensitive(uuid, text, text, text, text, text) to authenticated;
revoke execute on function public.set_resident_blocked(uuid, boolean, text) from public, anon;
grant execute on function public.set_resident_blocked(uuid, boolean, text) to authenticated;
