-- Phase 4, task 5. A bed allocation ends when its reservation ends.
-- Design: docs/BOOKING_AND_PAYMENT_FLOWS.md §2.1 (cancelled: "allocation cancelled"), §2.3
--         (assigned -> cancelled: reservation expired/cancelled), §3 (expiry action).
--
-- One trigger on reservations covers every path that ends a hold: cancel_booking_request,
-- the expiry job (app.expire_reservations) and any later RPC. Replacing each of those functions
-- would copy their bodies into a new migration and leave the next one to remember the rule too.
-- reject_booking_request needs nothing: a request is rejected before it has a reservation.
--
-- Only an `assigned` allocation (the student has not arrived) is cancelled. A reservation whose
-- student has checked in is `fulfilled` and cannot be cancelled or expire; if that ever happened
-- with an occupied bed, the change is refused so staff check the student out first.

create function app.end_allocation_with_reservation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if exists (
    select 1 from public.bed_allocations ba
    where ba.tenant_id = new.tenant_id and ba.reservation_id = new.id and ba.status = 'occupied'
  ) then
    raise exception 'this student has checked in; check them out first' using errcode = '55000';
  end if;

  update public.bed_allocations ba
  set status = 'cancelled',
      ended_at = coalesce(new.ended_at, now()),
      ended_reason = case new.status
        when 'expired' then 'Hold expired'
        when 'cancelled' then 'Booking cancelled'
        else 'Reservation released'
      end
  where ba.tenant_id = new.tenant_id and ba.reservation_id = new.id and ba.status = 'assigned';

  return new;
end;
$$;

create trigger reservations_end_allocation
  after update of status on public.reservations
  for each row
  when (old.status in ('held', 'confirmed') and new.status in ('expired', 'cancelled', 'released'))
  execute function app.end_allocation_with_reservation();

revoke execute on all functions in schema app from public;
