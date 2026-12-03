-- Phase 4, task 3. Staff move a student to another bed in one transaction.
-- Design: docs/BOOKING_AND_PAYMENT_FLOWS.md §2.3 (moved), §4 (move_bed); acceptance criterion 2 of
--         Phase 4 (no moment with 0 or 2 live allocations); docs/RBAC_MATRIX.md (allocations.manage).
--
-- The old allocation is ended and the new one inserted in the same transaction, so other sessions
-- see either the old bed or the new one, never both or neither. Lock order as in assign_bed:
-- reservation, then both beds in id order.
--
-- Before arrival (assigned): the old allocation is cancelled and the new one covers the same stay.
-- After arrival (occupied): the old allocation is vacated from today and the new one is occupied
-- from today to the end of the stay.
--
-- Errors: 42501 not allowed, 22023 invalid input, 55000 not possible now, AS409 bed taken or blocked.

create function public.move_bed(p_allocation_id uuid, p_new_bed_id uuid, p_reason text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_tenant uuid;
  v_reservation uuid;
  v_old public.bed_allocations%rowtype;
  v_reason text := nullif(btrim(p_reason), '');
  v_today date := current_date;
  v_new_stay daterange;
  v_old_stay daterange;
  v_type_differs boolean;
  v_new uuid;
begin
  if v_user is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select ba.tenant_id, ba.reservation_id into v_tenant, v_reservation
  from public.bed_allocations ba where ba.id = p_allocation_id;
  if v_tenant is null or not app.has_permission(v_tenant, 'allocations.manage') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if v_reason is null or char_length(v_reason) not between 3 and 500 then
    raise exception 'the reason must be 3 to 500 characters' using errcode = '22023';
  end if;

  perform 1 from public.reservations r where r.tenant_id = v_tenant and r.id = v_reservation for update;

  select * into v_old from public.bed_allocations ba
  where ba.tenant_id = v_tenant and ba.id = p_allocation_id
  for update;

  if v_old.status not in ('assigned', 'occupied') then
    raise exception 'this allocation has ended' using errcode = '55000';
  end if;
  if v_old.bed_id = p_new_bed_id then
    raise exception 'choose a different bed' using errcode = '22023';
  end if;

  perform 1 from public.beds b
  where b.tenant_id = v_tenant and b.id in (v_old.bed_id, p_new_bed_id)
  order by b.id
  for update;

  if v_old.status = 'occupied' and v_today > lower(v_old.stay) then
    if v_today >= upper(v_old.stay) then
      raise exception 'this stay has finished' using errcode = '55000';
    end if;
    v_new_stay := daterange(v_today, upper(v_old.stay));
    v_old_stay := daterange(lower(v_old.stay), v_today);
  else
    v_new_stay := v_old.stay;
    v_old_stay := v_old.stay;
  end if;

  perform app.check_bed_assignable(v_tenant, v_reservation, p_new_bed_id, v_new_stay, v_reason, p_allocation_id);

  select rm.room_type_id <> r.room_type_id into v_type_differs
  from public.beds b
  join public.rooms rm on rm.tenant_id = b.tenant_id and rm.id = b.room_id
  join public.reservations r on r.tenant_id = v_tenant and r.id = v_reservation
  where b.tenant_id = v_tenant and b.id = p_new_bed_id;

  update public.bed_allocations ba
  set status = case when v_old.status = 'occupied' then 'vacated' else 'cancelled' end,
      stay = v_old_stay,
      checked_out_at = case when v_old.status = 'occupied' then now() else ba.checked_out_at end,
      ended_at = now(),
      ended_reason = left('Moved: ' || v_reason, 500)
  where ba.tenant_id = v_tenant and ba.id = p_allocation_id;

  insert into public.bed_allocations
    (tenant_id, reservation_id, bed_id, resident_id, booking_period_id, stay, status, assigned_by,
     override_reason, moved_from_id, checked_in_at)
  values (v_tenant, v_reservation, p_new_bed_id, v_old.resident_id, v_old.booking_period_id, v_new_stay, v_old.status, v_user,
          case when v_type_differs then v_reason end, p_allocation_id,
          case when v_old.status = 'occupied' then v_old.checked_in_at end)
  returning id into v_new;

  return v_new;
end;
$$;

revoke execute on function public.move_bed(uuid, uuid, text) from public, anon;
grant execute on function public.move_bed(uuid, uuid, text) to authenticated;
