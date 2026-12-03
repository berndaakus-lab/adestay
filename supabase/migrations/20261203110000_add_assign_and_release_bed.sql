-- Phase 4, task 2. Staff assign a specific bed to an approved reservation, or release it again.
-- Design: docs/BOOKING_AND_PAYMENT_FLOWS.md §2.3, §3 (bed assignment timing), §4, §5 (scenario 2);
--         docs/DATABASE_DESIGN.md §4.3-§4.4; docs/RBAC_MATRIX.md (allocations.manage); decision P4-C.
--
-- Lock order (shared with move_bed): reservation, then bed(s) in id order. The bed lock makes a second
-- assignment of the same bed wait and then see the first one; the EXCLUDE constraint on
-- bed_allocations is the final guard either way.
--
-- Errors: 42501 not allowed (also unknown ids), 22023 invalid input, 55000 not possible in the
-- current state, AS409 the bed is already taken or blocked for those dates.

-- The stay a reservation covers: its booking period, as a date range (end exclusive).
create function app.period_stay(p_tenant_id uuid, p_booking_period_id uuid)
returns daterange
language sql
stable
set search_path = ''
as $$
  select daterange(bp.starts_on, bp.ends_on, '[]')
  from public.booking_periods bp
  where bp.tenant_id = p_tenant_id and bp.id = p_booking_period_id
$$;

-- Checks shared by assign_bed and move_bed. Expects the reservation and bed to be locked already.
create function app.check_bed_assignable(
  p_tenant_id uuid,
  p_reservation_id uuid,
  p_bed_id uuid,
  p_stay daterange,
  p_override_reason text,
  p_ignore_allocation_id uuid default null
)
returns void
language plpgsql
stable
set search_path = ''
as $$
declare
  v_res_type uuid;
  v_resident uuid;
  v_bed_status text;
  v_room_status text;
  v_bed_type uuid;
  v_room_gender text;
  v_gender text;
  v_enforced boolean;
begin
  select r.room_type_id, br.resident_id into v_res_type, v_resident
  from public.reservations r
  join public.booking_requests br on br.tenant_id = r.tenant_id and br.id = r.booking_request_id
  where r.tenant_id = p_tenant_id and r.id = p_reservation_id;

  select b.status, rm.status, rm.room_type_id, coalesce(rm.gender_policy_override, rt.gender_policy)
    into v_bed_status, v_room_status, v_bed_type, v_room_gender
  from public.beds b
  join public.rooms rm on rm.tenant_id = b.tenant_id and rm.id = b.room_id
  join public.room_types rt on rt.tenant_id = rm.tenant_id and rt.id = rm.room_type_id
  where b.tenant_id = p_tenant_id and b.id = p_bed_id;

  if v_bed_status is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if v_bed_status <> 'active' or v_room_status <> 'active' then
    raise exception 'this bed is not in use' using errcode = '55000';
  end if;
  if v_bed_type <> v_res_type and nullif(btrim(p_override_reason), '') is null then
    raise exception 'this bed is in a different room type; give a reason to override' using errcode = '22023';
  end if;

  -- D-14: only hostels that separate rooms by gender check it.
  select s.gender_policy_enforced into v_enforced from public.tenant_settings s where s.tenant_id = p_tenant_id;
  if coalesce(v_enforced, false) and v_room_gender <> 'any' then
    select rs.gender into v_gender from public.residents rs where rs.tenant_id = p_tenant_id and rs.id = v_resident;
    if v_gender is distinct from v_room_gender then
      raise exception 'this room is for % students only', v_room_gender using errcode = '55000';
    end if;
  end if;

  if exists (
    select 1 from public.bed_blocks bb
    where bb.tenant_id = p_tenant_id and bb.bed_id = p_bed_id
      and bb.released_at is null and bb.blocked && p_stay
  ) then
    raise exception 'this bed is blocked for those dates' using errcode = 'AS409';
  end if;

  if exists (
    select 1 from public.bed_allocations ba
    where ba.tenant_id = p_tenant_id and ba.bed_id = p_bed_id
      and ba.status in ('assigned', 'occupied') and ba.stay && p_stay
      and ba.id is distinct from p_ignore_allocation_id
  ) then
    raise exception 'this bed was just assigned to someone else' using errcode = 'AS409';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- assign_bed
-- ---------------------------------------------------------------------------------------------
create function public.assign_bed(p_reservation_id uuid, p_bed_id uuid, p_override_reason text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_tenant uuid;
  v_status text;
  v_hold_until timestamptz;
  v_period uuid;
  v_resident uuid;
  v_require_paid boolean;
  v_stay daterange;
  v_override text := nullif(btrim(p_override_reason), '');
  v_allocation uuid;
begin
  if v_user is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  -- Check permission before taking any lock.
  select r.tenant_id into v_tenant from public.reservations r where r.id = p_reservation_id;
  if v_tenant is null or not app.has_permission(v_tenant, 'allocations.manage') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if v_override is not null and char_length(v_override) not between 3 and 500 then
    raise exception 'the reason must be 3 to 500 characters' using errcode = '22023';
  end if;

  select r.status, r.hold_expires_at, r.booking_period_id
    into v_status, v_hold_until, v_period
  from public.reservations r
  where r.tenant_id = v_tenant and r.id = p_reservation_id
  for update;

  select br.resident_id into v_resident
  from public.reservations r
  join public.booking_requests br on br.tenant_id = r.tenant_id and br.id = r.booking_request_id
  where r.tenant_id = v_tenant and r.id = p_reservation_id;

  -- P4-C: from approval (held) unless the hostel requires payment first.
  select s.require_payment_before_allocation into v_require_paid from public.tenant_settings s where s.tenant_id = v_tenant;
  if v_status = 'held' and v_hold_until < now() then
    raise exception 'this hold has run out' using errcode = '55000';
  end if;
  if v_status not in ('held', 'confirmed') or (coalesce(v_require_paid, false) and v_status <> 'confirmed') then
    raise exception 'a bed cannot be assigned to this reservation now' using errcode = '55000';
  end if;
  if exists (
    select 1 from public.bed_allocations ba
    where ba.reservation_id = p_reservation_id and ba.status in ('assigned', 'occupied')
  ) then
    raise exception 'this reservation already has a bed; move it instead' using errcode = '55000';
  end if;

  perform 1 from public.beds b where b.tenant_id = v_tenant and b.id = p_bed_id for update;

  v_stay := app.period_stay(v_tenant, v_period);
  perform app.check_bed_assignable(v_tenant, p_reservation_id, p_bed_id, v_stay, v_override);

  insert into public.bed_allocations
    (tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay, assigned_by, override_reason)
  values (v_tenant, p_reservation_id, p_bed_id, v_resident, v_period, v_stay, v_user,
          case when exists (
            select 1 from public.beds b join public.rooms rm on rm.tenant_id = b.tenant_id and rm.id = b.room_id
            join public.reservations r on r.tenant_id = rm.tenant_id and r.id = p_reservation_id
            where b.tenant_id = v_tenant and b.id = p_bed_id and rm.room_type_id <> r.room_type_id
          ) then v_override end)
  returning id into v_allocation;

  return v_allocation;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- release_bed: undo an assignment before arrival. An occupied bed is ended by check-out instead.
-- ---------------------------------------------------------------------------------------------
create function public.release_bed(p_allocation_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_tenant uuid;
  v_status text;
  v_reason text := nullif(btrim(p_reason), '');
begin
  if v_user is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select ba.tenant_id into v_tenant from public.bed_allocations ba where ba.id = p_allocation_id;
  if v_tenant is null or not app.has_permission(v_tenant, 'allocations.manage') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if v_reason is null or char_length(v_reason) not between 3 and 500 then
    raise exception 'the reason must be 3 to 500 characters' using errcode = '22023';
  end if;

  select ba.status into v_status
  from public.bed_allocations ba
  where ba.tenant_id = v_tenant and ba.id = p_allocation_id
  for update;

  if v_status = 'occupied' then
    raise exception 'this student has checked in; check them out instead' using errcode = '55000';
  end if;
  if v_status <> 'assigned' then
    raise exception 'this bed is no longer assigned' using errcode = '55000';
  end if;

  update public.bed_allocations ba
  set status = 'cancelled', ended_at = now(), ended_reason = v_reason
  where ba.tenant_id = v_tenant and ba.id = p_allocation_id;
end;
$$;

revoke execute on function public.assign_bed(uuid, uuid, text) from public, anon;
grant execute on function public.assign_bed(uuid, uuid, text) to authenticated;
revoke execute on function public.release_bed(uuid, text) from public, anon;
grant execute on function public.release_bed(uuid, text) to authenticated;

revoke execute on all functions in schema app from public;
