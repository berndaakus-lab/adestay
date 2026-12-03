-- Phase 4, task 8. Student self-service: a student's own stays (with the bed) and their own
-- profile and emergency contact.
-- Design: docs/DATABASE_DESIGN.md §4.2 (residents: "resident ... updates own row (limited columns
--         through an RPC)"), §4.4 (bed label shown to the resident through a join); docs/RBAC_MATRIX.md
--         §4 (Student: R own booking/bed/check-in, RU own profile, limited fields); Phase 4
--         acceptance criterion 4 (a student sees only their own data).
--
-- Students cannot read rooms or beds (staff tables), so my_stays is SECURITY DEFINER and filters
-- by app.my_resident_id: it never takes a resident, request or allocation id from the caller.

create function public.my_stays(p_tenant_id uuid)
returns table (
  booking_request_id uuid,
  reference text,
  request_status text,
  submitted_at timestamptz,
  decided_at timestamptz,
  room_type_name text,
  period_name text,
  period_starts_on date,
  period_ends_on date,
  quoted_amount_minor bigint,
  quoted_deposit_minor bigint,
  currency text,
  reservation_status text,
  hold_expires_at timestamptz,
  confirmed_at timestamptz,
  allocation_status text,
  room_label text,
  room_block text,
  room_floor text,
  bed_label text,
  checked_in_at timestamptz,
  checked_out_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select br.id, br.reference, br.status, br.submitted_at, br.decided_at,
         rt.name, bp.name, bp.starts_on, bp.ends_on,
         br.quoted_amount_minor, br.quoted_deposit_minor, br.currency::text,
         r.status, r.hold_expires_at, r.confirmed_at,
         ba.status, rm.label, rm.block, rm.floor, b.label, ba.checked_in_at, ba.checked_out_at
  from public.booking_requests br
  join public.room_types rt on rt.tenant_id = br.tenant_id and rt.id = br.room_type_id
  join public.booking_periods bp on bp.tenant_id = br.tenant_id and bp.id = br.booking_period_id
  left join public.reservations r on r.tenant_id = br.tenant_id and r.booking_request_id = br.id
  -- The live allocation, or else the most recent one (a stay that has ended).
  left join lateral (
    select x.* from public.bed_allocations x
    where x.tenant_id = br.tenant_id and x.reservation_id = r.id and x.status <> 'cancelled'
    order by (x.status in ('assigned', 'occupied')) desc, x.created_at desc
    limit 1
  ) ba on true
  left join public.beds b on b.tenant_id = ba.tenant_id and b.id = ba.bed_id
  left join public.rooms rm on rm.tenant_id = b.tenant_id and rm.id = b.room_id
  where br.tenant_id = p_tenant_id
    and br.resident_id = app.my_resident_id(p_tenant_id)
  order by br.submitted_at desc
  limit 50
$$;

-- Fields a student may change themselves. Name, email, gender and student ID number are set at
-- booking and changed by staff (residents.manage), so a booking's identity cannot drift.
create function public.update_my_resident_profile(
  p_tenant_id uuid,
  p_phone_e164 text,
  p_institution text,
  p_programme text,
  p_level text,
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
  v_user uuid := auth.uid();
  v_resident uuid;
  v_phone text := nullif(btrim(p_phone_e164), '');
  v_institution text := nullif(btrim(p_institution), '');
  v_programme text := nullif(btrim(p_programme), '');
  v_level text := nullif(btrim(p_level), '');
  v_ec_name text := nullif(btrim(p_emergency_contact_name), '');
  v_ec_phone text := nullif(btrim(p_emergency_contact_phone), '');
  v_ec_rel text := nullif(btrim(p_emergency_contact_relationship), '');
begin
  if v_user is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  v_resident := app.my_resident_id(p_tenant_id);
  if v_resident is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not app.check_rate_limit('resident_profile:' || v_user::text, 20, interval '1 hour') then
    raise exception 'too many requests' using errcode = 'AS429';
  end if;

  if v_phone is not null and v_phone !~ '^\+[1-9][0-9]{7,14}$'
     or v_ec_phone is not null and v_ec_phone !~ '^\+[1-9][0-9]{7,14}$' then
    raise exception 'enter phone numbers in international format' using errcode = '22023';
  end if;
  if char_length(coalesce(v_institution, '')) > 120 or char_length(coalesce(v_programme, '')) > 120
     or char_length(coalesce(v_level, '')) > 40 or char_length(coalesce(v_ec_name, '')) > 120
     or char_length(coalesce(v_ec_rel, '')) > 60 then
    raise exception 'a value is too long' using errcode = '22023';
  end if;
  if (v_ec_name is null) <> (v_ec_phone is null) then
    raise exception 'give both the emergency contact''s name and phone, or neither' using errcode = '22023';
  end if;

  update public.residents r
  set phone_e164 = v_phone,
      institution = v_institution,
      programme = v_programme,
      level = v_level,
      emergency_contact_name = v_ec_name,
      emergency_contact_phone = v_ec_phone,
      emergency_contact_relationship = v_ec_rel
  where r.tenant_id = p_tenant_id and r.id = v_resident;
end;
$$;

revoke execute on function public.my_stays(uuid) from public, anon;
grant execute on function public.my_stays(uuid) to authenticated;
revoke execute on function public.update_my_resident_profile(uuid, text, text, text, text, text, text, text) from public, anon;
grant execute on function public.update_my_resident_profile(uuid, text, text, text, text, text, text, text) to authenticated;
