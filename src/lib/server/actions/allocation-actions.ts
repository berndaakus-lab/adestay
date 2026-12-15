"use server";

import { randomUUID } from "node:crypto";
import { revalidatePath } from "next/cache";
import type { z } from "zod";
import { dbErrorMessage, type DbError, type DbErrorMessages } from "@/lib/db-errors";
import type { Permission } from "@/lib/permissions";
import { authorizeStaffAction } from "@/lib/server/staff-action";
import { createSupabaseServerClient } from "@/lib/server/supabase/server";
import { fieldErrors } from "@/lib/validation/auth";
import {
  announcementIdSchema,
  announcementSchema,
  assignBedSchema,
  checkInSchema,
  checkOutSchema,
  moveBedSchema,
  noShowSchema,
  releaseBedSchema,
  residentBlockSchema,
  residentSensitiveSchema,
  staffResidentSchema,
} from "@/lib/validation/allocation";

/**
 * Staff actions for Phase 4 (task 10): beds, arrivals and departures, announcements. Bind the slug
 * in the page: `assignBed.bind(null, tenantSlug)` for useActionState.
 *
 * Every action repeats the session + MFA, membership and permission checks. The RPC runs with the
 * staff member's session and is the final authority. Because an RPC accepts any hostel the caller
 * works for, each action first confirms the record belongs to the hostel in this URL.
 */
export interface StaffFormState {
  status: "idle" | "error" | "success";
  message?: string;
  fieldErrors?: Record<string, string>;
}

const NO_PERMISSION: StaffFormState = { status: "error", message: "You do not have permission to do that." };
const NOT_FOUND: StaffFormState = { status: "error", message: "That record no longer exists. Refresh the page." };

function failure(error: DbError, messages: DbErrorMessages & { payment?: string }, context: string): StaffFormState {
  if (error.code === "AS402") {
    return { status: "error", message: messages.payment ?? "The payment needed for check-in has not been received." };
  }
  const message = dbErrorMessage(error, messages);
  if (message) return { status: "error", message };
  const reference = randomUUID().slice(0, 8);
  // Code only: database messages can contain submitted values (T15).
  console.error(`${context} failed`, { reference, code: error.code });
  return { status: "error", message: `Could not save. Try again, or quote reference ${reference}.` };
}

type Owned = "reservations" | "bed_allocations" | "bed_blocks" | "announcements" | "residents";

interface StaffRpc<S extends z.ZodType> {
  permission: Permission;
  schema: S;
  /** The record the form names, checked against the hostel in the URL first. */
  owned: (input: z.output<S>) => { table: Owned; id: string };
  rpc: string;
  args: (input: z.output<S>) => Record<string, unknown>;
  success: string;
  messages: DbErrorMessages & { payment?: string };
}

async function runRpc<S extends z.ZodType>(tenantSlug: string, formData: FormData, spec: StaffRpc<S>): Promise<StaffFormState> {
  const access = await authorizeStaffAction(tenantSlug, spec.permission);
  if (!access) return NO_PERMISSION;

  const parsed = spec.schema.safeParse(Object.fromEntries(formData.entries()));
  if (!parsed.success) return { status: "error", message: "Check the highlighted fields.", fieldErrors: fieldErrors(parsed.error) };
  const input = parsed.data as z.output<S>;

  const db = await createSupabaseServerClient();
  const target = spec.owned(input);
  const { data: owned, error: readError } = await db
    .from(target.table)
    .select("id")
    .eq("tenant_id", access.tenantId)
    .eq("id", target.id)
    .maybeSingle();
  if (readError) return failure(readError, spec.messages, spec.rpc);
  if (!owned) return NOT_FOUND;

  const { error } = await db.rpc(spec.rpc, spec.args(input));
  if (error) return failure(error, spec.messages, spec.rpc);
  revalidatePath(`/t/${tenantSlug}`, "layout");
  return { status: "success", message: spec.success };
}

// ---------------------------------------------------------------------------------------------
// Beds (allocations.manage)
// ---------------------------------------------------------------------------------------------
const BED_MESSAGES: DbErrorMessages = {
  conflict: "That bed was just assigned to someone else, or is blocked for these dates. Refresh and choose another.",
  overlap: "That bed was just assigned to someone else. Refresh and choose another.",
  invalid: "This bed is in a different room type. Give a reason to assign it anyway.",
  state: "This booking or bed has changed. Refresh the page and try again.",
};

export async function assignBed(tenantSlug: string, _prev: StaffFormState, formData: FormData) {
  return runRpc(tenantSlug, formData, {
    permission: "allocations.manage",
    schema: assignBedSchema,
    owned: (v) => ({ table: "reservations", id: v.reservationId }),
    rpc: "assign_bed",
    args: (v) => ({ p_reservation_id: v.reservationId, p_bed_id: v.bedId, p_override_reason: v.overrideReason }),
    success: "Bed assigned.",
    messages: BED_MESSAGES,
  });
}

export async function moveBed(tenantSlug: string, _prev: StaffFormState, formData: FormData) {
  return runRpc(tenantSlug, formData, {
    permission: "allocations.manage",
    schema: moveBedSchema,
    owned: (v) => ({ table: "bed_allocations", id: v.id }),
    rpc: "move_bed",
    args: (v) => ({ p_allocation_id: v.id, p_new_bed_id: v.bedId, p_reason: v.reason }),
    success: "Student moved.",
    messages: { ...BED_MESSAGES, invalid: "Choose a different bed and give a reason." },
  });
}

export async function releaseBed(tenantSlug: string, _prev: StaffFormState, formData: FormData) {
  return runRpc(tenantSlug, formData, {
    permission: "allocations.manage",
    schema: releaseBedSchema,
    owned: (v) => ({ table: "bed_allocations", id: v.id }),
    rpc: "release_bed",
    args: (v) => ({ p_allocation_id: v.id, p_reason: v.reason }),
    success: "Bed released.",
    messages: { state: "This bed is no longer assigned, or the student has checked in (check them out instead)." },
  });
}

// ---------------------------------------------------------------------------------------------
// Arrivals and departures (checkin.manage)
// ---------------------------------------------------------------------------------------------
export async function checkInStudent(tenantSlug: string, _prev: StaffFormState, formData: FormData) {
  return runRpc(tenantSlug, formData, {
    permission: "checkin.manage",
    schema: checkInSchema,
    owned: (v) => ({ table: "bed_allocations", id: v.id }),
    rpc: "check_in",
    args: (v) => ({
      p_allocation_id: v.id,
      p_checklist: { id_sighted: v.idSighted, keys_issued: v.keysIssued, room_condition: v.roomCondition },
      p_notes: v.notes,
      p_override_reason: v.overrideReason,
    }),
    success: "Checked in.",
    messages: {
      payment:
        "The payment needed for check-in has not been received. A hostel admin can check the student in with a reason.",
      invalid: "Confirm the ID check, and give a reason of at least 3 characters if you are overriding.",
      state: "This student is not waiting to check in, or the booking is no longer active. Refresh the page.",
    },
  });
}

export async function checkOutStudent(tenantSlug: string, _prev: StaffFormState, formData: FormData) {
  return runRpc(tenantSlug, formData, {
    permission: "checkin.manage",
    schema: checkOutSchema,
    owned: (v) => ({ table: "bed_allocations", id: v.id }),
    rpc: "check_out",
    args: (v) => ({
      p_allocation_id: v.id,
      p_checklist: { keys_returned: v.keysReturned, room_condition: v.roomCondition },
      p_notes: v.notes,
      p_damage_minor: v.damage,
    }),
    success: "Checked out.",
    messages: { state: "This student is not checked in. Refresh the page." },
  });
}

export async function markNoShow(tenantSlug: string, _prev: StaffFormState, formData: FormData) {
  return runRpc(tenantSlug, formData, {
    permission: "checkin.manage",
    schema: noShowSchema,
    owned: (v) => ({ table: "bed_allocations", id: v.id }),
    rpc: "mark_no_show",
    args: (v) => ({ p_allocation_id: v.id, p_notes: v.notes }),
    success: "Marked as a no-show. The booking is cancelled and the bed is free.",
    messages: { state: "A no-show can be marked from 7 days after the stay starts, for a student who has not arrived." },
  });
}

// ---------------------------------------------------------------------------------------------
// Announcements (announcements.manage). Content, written directly under RLS.
// ---------------------------------------------------------------------------------------------
const ANNOUNCEMENT_MESSAGES: DbErrorMessages = {
  linked: "Choose a period from this hostel.",
  rule: "Check the title, text, audience and end date.",
};

export async function saveAnnouncement(tenantSlug: string, _prev: StaffFormState, formData: FormData): Promise<StaffFormState> {
  const access = await authorizeStaffAction(tenantSlug, "announcements.manage");
  if (!access) return NO_PERMISSION;
  const parsed = announcementSchema.safeParse(Object.fromEntries(formData.entries()));
  if (!parsed.success) return { status: "error", message: "Check the highlighted fields.", fieldErrors: fieldErrors(parsed.error) };
  const v = parsed.data;

  const db = await createSupabaseServerClient();
  let publishedAt: string | null = null;
  if (v.id) {
    const { data: current, error } = await db
      .from("announcements").select("published_at").eq("tenant_id", access.tenantId).eq("id", v.id).maybeSingle();
    if (error) return failure(error, ANNOUNCEMENT_MESSAGES, "save announcement");
    if (!current) return NOT_FOUND;
    publishedAt = (current as { published_at: string | null }).published_at;
  }
  if (v.publish && !publishedAt) publishedAt = new Date().toISOString();
  const expiresAt = v.expiresOn ? `${v.expiresOn}T23:59:59Z` : null;
  if (expiresAt && publishedAt && expiresAt <= publishedAt) {
    return { status: "error", message: "Check the highlighted fields.", fieldErrors: { expiresOn: "The end date must be after it is published" } };
  }

  const row = {
    title: v.title,
    body: v.body,
    audience: v.audience,
    booking_period_id: v.audience === "period" ? v.periodId : null,
    published_at: publishedAt,
    expires_at: expiresAt,
  };
  const { data, error } = v.id
    ? await db.from("announcements").update(row).eq("tenant_id", access.tenantId).eq("id", v.id).select("id")
    : await db.from("announcements").insert({ tenant_id: access.tenantId, ...row }).select("id");
  if (error) return failure(error, ANNOUNCEMENT_MESSAGES, "save announcement");
  if (!data?.length) return NOT_FOUND;
  revalidatePath(`/t/${tenantSlug}`, "layout");
  return { status: "success", message: publishedAt ? "Announcement published." : "Draft saved." };
}

export async function withdrawAnnouncement(tenantSlug: string, _prev: StaffFormState, formData: FormData): Promise<StaffFormState> {
  const access = await authorizeStaffAction(tenantSlug, "announcements.manage");
  if (!access) return NO_PERMISSION;
  const parsed = announcementIdSchema.safeParse(Object.fromEntries(formData.entries()));
  if (!parsed.success) return NOT_FOUND;
  const db = await createSupabaseServerClient();
  const { data, error } = await db
    .from("announcements")
    .update({ expires_at: new Date().toISOString() })
    .eq("tenant_id", access.tenantId)
    .eq("id", parsed.data.id)
    .not("published_at", "is", null)
    .select("id");
  if (error) return failure(error, ANNOUNCEMENT_MESSAGES, "withdraw announcement");
  if (!data?.length) return NOT_FOUND;
  revalidatePath(`/t/${tenantSlug}`, "layout");
  return { status: "success", message: "Announcement withdrawn. Residents no longer see it." };
}

export async function deleteAnnouncementDraft(tenantSlug: string, _prev: StaffFormState, formData: FormData): Promise<StaffFormState> {
  const access = await authorizeStaffAction(tenantSlug, "announcements.manage");
  if (!access) return NO_PERMISSION;
  const parsed = announcementIdSchema.safeParse(Object.fromEntries(formData.entries()));
  if (!parsed.success) return NOT_FOUND;
  const db = await createSupabaseServerClient();
  // RLS lets only drafts be deleted.
  const { data, error } = await db
    .from("announcements").delete().eq("tenant_id", access.tenantId).eq("id", parsed.data.id).is("published_at", null).select("id");
  if (error) return failure(error, ANNOUNCEMENT_MESSAGES, "delete announcement");
  if (!data?.length) return { status: "error", message: "Only drafts can be deleted. Withdraw a published announcement instead." };
  revalidatePath(`/t/${tenantSlug}`, "layout");
  return { status: "success", message: "Draft deleted." };
}

// ---------------------------------------------------------------------------------------------
// Resident records (task 12)
// ---------------------------------------------------------------------------------------------
const RESIDENT_MESSAGES: DbErrorMessages = {
  invalid: "Check the details: a name, and an email address or phone number, are needed.",
  state: "This resident's status has changed. Refresh the page.",
};

export async function updateResident(tenantSlug: string, _prev: StaffFormState, formData: FormData) {
  return runRpc(tenantSlug, formData, {
    permission: "residents.manage",
    schema: staffResidentSchema,
    owned: (input) => ({ table: "residents", id: input.id }),
    rpc: "update_resident",
    args: (input) => ({
      p_resident_id: input.id,
      p_full_name: input.fullName,
      p_email: input.email,
      p_phone_e164: input.phone,
      p_institution: input.institution,
      p_programme: input.programme,
      p_level: input.level,
    }),
    success: "Resident details saved.",
    messages: RESIDENT_MESSAGES,
  });
}

export async function updateResidentSensitive(tenantSlug: string, _prev: StaffFormState, formData: FormData) {
  const access = await authorizeStaffAction(tenantSlug, "residents.read_sensitive");
  if (!access) return NO_PERMISSION;
  return runRpc(tenantSlug, formData, {
    permission: "residents.manage",
    schema: residentSensitiveSchema,
    owned: (input) => ({ table: "residents", id: input.id }),
    rpc: "update_resident_sensitive",
    args: (input) => ({
      p_resident_id: input.id,
      p_gender: input.gender,
      p_student_id_number: input.studentIdNumber,
      p_emergency_contact_name: input.emergencyName,
      p_emergency_contact_phone: input.emergencyPhone,
      p_emergency_contact_relationship: input.emergencyRelationship,
    }),
    success: "Private details saved.",
    messages: { invalid: "Check the private details and try again." },
  });
}

export async function setResidentBlocked(tenantSlug: string, _prev: StaffFormState, formData: FormData) {
  const blocking = formData.get("blocked") === "true";
  return runRpc(tenantSlug, formData, {
    permission: "residents.manage",
    schema: residentBlockSchema,
    owned: (input) => ({ table: "residents", id: input.id }),
    rpc: "set_resident_blocked",
    args: (input) => ({ p_resident_id: input.id, p_blocked: input.blocked, p_reason: input.reason }),
    success: blocking ? "Resident blocked. They cannot send new booking requests." : "Resident unblocked.",
    messages: { state: blocking ? "This resident is already blocked." : "This resident is not blocked.", invalid: "Give a reason." },
  });
}