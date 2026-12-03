-- Phase 4, task 4. Blocking a bed goes through an RPC that checks allocations.
-- Design: docs/BOOKING_AND_PAYMENT_FLOWS.md §4 (block_bed), §5 (scenario 10); Phase 4 acceptance
--         criterion 3; docs/DATABASE_DESIGN.md §4.3 (bed_blocks).
--
-- Until now staff with inventory.manage inserted and released bed_blocks rows directly (Phase 2).
-- A direct insert cannot see a student's bed allocation, so those grants are withdrawn: blocks are
-- written only by block_bed and release_bed_block. The bed row is locked, as in assign_bed, so a
-- block and an assignment of the same bed cannot pass each other.
--
-- Errors: 42501 not allowed, 22023 invalid input, 55000 already released, AS409 the bed is
-- allocated (move the student first) or already blocked for those dates.

revoke insert, update on public.bed_blocks from authenticated;
drop policy bed_blocks_insert on public.bed_blocks;
drop policy bed_blocks_update on public.bed_blocks;

create function public.block_bed(p_bed_id uuid, p_starts_on date, p_ends_on date, p_reason text)
returns table (block_id uuid, overcommitted boolean)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant uuid;
  v_room_type uuid;
  v_range daterange;
  v_reason text := nullif(btrim(p_reason), '');
  v_block uuid;
  v_over boolean;
begin
  if auth.uid() is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select b.tenant_id into v_tenant from public.beds b where b.id = p_bed_id;
  if v_tenant is null or not app.has_permission(v_tenant, 'inventory.manage') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if p_starts_on is null or p_ends_on is null or p_ends_on < p_starts_on then
    raise exception 'the end date must be on or after the start date' using errcode = '22023';
  end if;
  if v_reason is null or char_length(v_reason) not between 3 and 500 then
    raise exception 'the reason must be 3 to 500 characters' using errcode = '22023';
  end if;
  v_range := daterange(p_starts_on, p_ends_on, '[]');

  select rm.room_type_id into v_room_type
  from public.beds b join public.rooms rm on rm.tenant_id = b.tenant_id and rm.id = b.room_id
  where b.tenant_id = v_tenant and b.id = p_bed_id
  for update of b;

  -- Criterion 3: a bed a student holds cannot be blocked; staff move the student first.
  if exists (
    select 1 from public.bed_allocations ba
    where ba.tenant_id = v_tenant and ba.bed_id = p_bed_id
      and ba.status in ('assigned', 'occupied') and ba.stay && v_range
  ) then
    raise exception 'a student has this bed on some of those days; move them first' using errcode = 'AS409';
  end if;
  if exists (
    select 1 from public.bed_blocks bb
    where bb.tenant_id = v_tenant and bb.bed_id = p_bed_id and bb.released_at is null and bb.blocked && v_range
  ) then
    raise exception 'this bed is already blocked for some of those days' using errcode = 'AS409';
  end if;

  insert into public.bed_blocks (tenant_id, bed_id, blocked, reason)
  values (v_tenant, p_bed_id, v_range, v_reason)
  returning id into v_block;

  -- Warn (do not refuse) when the block leaves fewer sellable beds than live reservations.
  select coalesce(bool_or(a.overcommitted), false) into v_over
  from app.room_type_availability(v_tenant) a
  join public.booking_periods bp on bp.tenant_id = v_tenant and bp.id = a.booking_period_id
  where a.room_type_id = v_room_type
    and daterange(bp.starts_on, bp.ends_on, '[]') && v_range;

  return query select v_block, v_over;
end;
$$;

create function public.release_bed_block(p_block_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant uuid;
  v_released timestamptz;
begin
  if auth.uid() is null then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select bb.tenant_id into v_tenant from public.bed_blocks bb where bb.id = p_block_id;
  if v_tenant is null or not app.has_permission(v_tenant, 'inventory.manage') then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  select bb.released_at into v_released from public.bed_blocks bb
  where bb.tenant_id = v_tenant and bb.id = p_block_id
  for update;
  if v_released is not null then
    raise exception 'this block has already been released' using errcode = '55000';
  end if;

  -- app.bed_blocks_stamp records released_by from auth.uid().
  update public.bed_blocks bb set released_at = now()
  where bb.tenant_id = v_tenant and bb.id = p_block_id;
end;
$$;

revoke execute on function public.block_bed(uuid, date, date, text) from public, anon;
grant execute on function public.block_bed(uuid, date, date, text) to authenticated;
revoke execute on function public.release_bed_block(uuid) from public, anon;
grant execute on function public.release_bed_block(uuid) to authenticated;
