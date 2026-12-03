-- Phase 4, task 7. Check-in, check-out and no-show.
-- Design: docs/BOOKING_AND_PAYMENT_FLOWS.md §2.1-§2.5 (check-in guard, no-show), §4; Phase 4
--         acceptance criterion 5; docs/RBAC_MATRIX.md (checkin.manage); decisions D-5, P4-A, P4-B,
--         P4-D, P4-E (product owner, 2026-12-03).
--
-- Check-in guard (§2.5): the allocation is assigned, ID has been sighted (checklist), and the
-- payment threshold is met: paid_percent >= tenant_settings.min_paid_percent_for_checkin. Until
-- invoices exist (Phase 5a), app.reservation_paid_percent is a stub: a confirmed reservation counts
-- as fully paid (P4-A). Below the threshold, only a hostel admin may check the student in, with a
-- reason that is kept on the check event and in the audit log (P4-B).
--
-- Errors: 42501 not allowed, 22023 invalid input, 55000 not possible now, AS402 payment threshold
-- not met (give an override reason as a hostel admin).

-- Stub until Phase 5a replaces it with invoice payments.
create function app.reservation_paid_percent(p_tenant_id uuid, p_reservation_id uuid)
returns integer
language sql
stable
set search_path = ''
as $$
  select case when r.status in ('confirmed', 'fulfilled') then 100 else 0 end
  from public.reservations r
  where r.tenant_id = p_tenant_id and r.id = p_reservation_id
$$;

-- Locks and returns an allocation for check-in staff. Permission is checked before the lock.
create function app.lock_allocation_for_checkin(p_allocation_id uuid)
returns public.bed_allocations
language plpgsql
set search_path = ''
as $$
declare
  v_tenant uuid;
  v_row public.bed_allocations;
begin
  if auth.uid() is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select ba.tenant_id into v_tenant from public.bed_allocations ba where ba.id = p_allocation_id;
  if v_tenant is null or not app.has_permission(v_tenant, 'checkin.manage') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  -- Reservation first, then the allocation: the same order as assign_bed and move_bed.
  perform 1 from public.reservations r
  where r.tenant_id = v_tenant
    and r.id = (select ba.reservation_id from public.bed_allocations ba where ba.id = p_allocation_id)
  for update;
  select * into v_row from public.bed_allocations ba where ba.tenant_id = v_tenant and ba.id = p_allocation_id for update;
  return v_row;
end;
$$;

create function app.clean_checklist(p_checklist jsonb)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_checklist is null then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_checklist) <> 'object' or pg_column_size(p_checklist) > 4096 then
    raise exception 'the checklist is not valid' using errcode = '22023';
  end if;
  return p_checklist;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- check_in
-- ---------------------------------------------------------------------------------------------
create function public.check_in(
  p_allocation_id uuid,
  p_checklist jsonb,
  p_notes text default null,
  p_override_reason text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_alloc public.bed_allocations;
  v_res public.reservations;
  v_checklist jsonb := app.clean_checklist(p_checklist);
  v_notes text := nullif(btrim(p_notes), '');
  v_override text := nullif(btrim(p_override_reason), '');
  v_required integer;
  v_paid integer;
  v_event uuid;
begin
  v_alloc := app.lock_allocation_for_checkin(p_allocation_id);

  if v_notes is not null and char_length(v_notes) > 1000 then
    raise exception 'notes are too long' using errcode = '22023';
  end if;
  if v_override is not null and char_length(v_override) not between 3 and 500 then
    raise exception 'the reason must be 3 to 500 characters' using errcode = '22023';
  end if;
  if v_alloc.status <> 'assigned' then
    raise exception 'this bed is not waiting for an arrival' using errcode = '55000';
  end if;
  if current_date >= upper(v_alloc.stay) then
    raise exception 'this stay has finished' using errcode = '55000';
  end if;
  if coalesce((v_checklist ->> 'id_sighted')::boolean, false) is not true then
    raise exception 'confirm that you have seen the student''s ID' using errcode = '22023';
  end if;

  select * into v_res from public.reservations r where r.tenant_id = v_alloc.tenant_id and r.id = v_alloc.reservation_id;
  if v_res.status not in ('held', 'confirmed') or (v_res.status = 'held' and v_res.hold_expires_at < now()) then
    raise exception 'this booking is no longer active' using errcode = '55000';
  end if;

  select s.min_paid_percent_for_checkin into v_required from public.tenant_settings s where s.tenant_id = v_alloc.tenant_id;
  v_paid := app.reservation_paid_percent(v_alloc.tenant_id, v_res.id);
  if v_paid >= coalesce(v_required, 100) then
    v_override := null;  -- nothing to override
  elsif v_override is null or not app.is_hostel_admin(v_alloc.tenant_id) then
    raise exception 'the payment threshold for check-in is not met' using errcode = 'AS402';
  end if;

  update public.bed_allocations ba
  set status = 'occupied', checked_in_at = now()
  where ba.tenant_id = v_alloc.tenant_id and ba.id = v_alloc.id;

  update public.reservations r
  set status = 'fulfilled', confirmed_at = coalesce(r.confirmed_at, now()), hold_expires_at = null
  where r.tenant_id = v_alloc.tenant_id and r.id = v_res.id;

  -- P4-E: the student becomes an active resident (a blocked student stays blocked).
  update public.residents rs set status = 'active'
  where rs.tenant_id = v_alloc.tenant_id and rs.id = v_alloc.resident_id and rs.status in ('applicant', 'former');

  insert into public.check_events (tenant_id, bed_allocation_id, kind, performed_by, notes, checklist, override_reason)
  values (v_alloc.tenant_id, v_alloc.id, 'check_in', auth.uid(), v_notes, v_checklist, v_override)
  returning id into v_event;

  if v_override is not null then
    perform app.write_audit(v_alloc.tenant_id, 'checkin.override', 'bed_allocations', v_alloc.id::text,
      jsonb_build_object('paid_percent', v_paid, 'required_percent', v_required),
      jsonb_build_object('reason', v_override, 'check_event_id', v_event));
  end if;

  return v_event;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- check_out
-- ---------------------------------------------------------------------------------------------
create function public.check_out(
  p_allocation_id uuid,
  p_checklist jsonb,
  p_notes text default null,
  p_damage_minor bigint default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_alloc public.bed_allocations;
  v_checklist jsonb := app.clean_checklist(p_checklist);
  v_notes text := nullif(btrim(p_notes), '');
  v_event uuid;
begin
  v_alloc := app.lock_allocation_for_checkin(p_allocation_id);

  if v_notes is not null and char_length(v_notes) > 1000 then
    raise exception 'notes are too long' using errcode = '22023';
  end if;
  if p_damage_minor is not null and (p_damage_minor < 0 or p_damage_minor > 100000000) then
    raise exception 'the damage amount is not valid' using errcode = '22023';
  end if;
  if v_alloc.status <> 'occupied' then
    raise exception 'this student is not checked in' using errcode = '55000';
  end if;

  update public.bed_allocations ba
  set status = 'vacated', checked_out_at = now(), ended_at = now(), ended_reason = 'Checked out'
  where ba.tenant_id = v_alloc.tenant_id and ba.id = v_alloc.id;

  -- P4-E: former once no other stay is live.
  update public.residents rs set status = 'former'
  where rs.tenant_id = v_alloc.tenant_id and rs.id = v_alloc.resident_id and rs.status = 'active'
    and not exists (
      select 1 from public.bed_allocations ba
      where ba.tenant_id = v_alloc.tenant_id and ba.resident_id = v_alloc.resident_id and ba.status in ('assigned', 'occupied')
    );

  insert into public.check_events (tenant_id, bed_allocation_id, kind, performed_by, notes, checklist, damage_minor)
  values (v_alloc.tenant_id, v_alloc.id, 'check_out', auth.uid(), v_notes, v_checklist, p_damage_minor)
  returning id into v_event;

  return v_event;
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- mark_no_show (D-5: from 7 days after the stay starts; P4-D)
-- ---------------------------------------------------------------------------------------------
create function public.mark_no_show(p_allocation_id uuid, p_notes text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_alloc public.bed_allocations;
  v_res public.reservations;
  v_notes text := nullif(btrim(p_notes), '');
  v_event uuid;
begin
  v_alloc := app.lock_allocation_for_checkin(p_allocation_id);

  if v_notes is not null and char_length(v_notes) > 1000 then
    raise exception 'notes are too long' using errcode = '22023';
  end if;
  if v_alloc.status <> 'assigned' then
    raise exception 'this bed is not waiting for an arrival' using errcode = '55000';
  end if;
  if current_date < lower(v_alloc.stay) + 7 then
    raise exception 'a no-show can be marked from %', to_char(lower(v_alloc.stay) + 7, 'DD Mon YYYY') using errcode = '55000';
  end if;

  select * into v_res from public.reservations r where r.tenant_id = v_alloc.tenant_id and r.id = v_alloc.reservation_id;

  -- The allocation first, so the reservation trigger finds nothing left to cancel.
  update public.bed_allocations ba
  set status = 'cancelled', ended_at = now(), ended_reason = 'No-show'
  where ba.tenant_id = v_alloc.tenant_id and ba.id = v_alloc.id;

  insert into public.check_events (tenant_id, bed_allocation_id, kind, performed_by, notes)
  values (v_alloc.tenant_id, v_alloc.id, 'no_show', auth.uid(), v_notes)
  returning id into v_event;

  if v_res.status in ('held', 'confirmed') then
    update public.reservations r
    set status = 'cancelled', ended_at = now(), end_reason = 'No-show'
    where r.tenant_id = v_alloc.tenant_id and r.id = v_res.id;

    update public.booking_requests br
    set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(), cancel_reason = 'No-show'
    where br.tenant_id = v_alloc.tenant_id and br.id = v_res.booking_request_id and br.status = 'approved';
  end if;

  return v_event;
end;
$$;

revoke execute on function public.check_in(uuid, jsonb, text, text) from public, anon;
grant execute on function public.check_in(uuid, jsonb, text, text) to authenticated;
revoke execute on function public.check_out(uuid, jsonb, text, bigint) from public, anon;
grant execute on function public.check_out(uuid, jsonb, text, bigint) to authenticated;
revoke execute on function public.mark_no_show(uuid, text) from public, anon;
grant execute on function public.mark_no_show(uuid, text) to authenticated;

revoke execute on all functions in schema app from public;
