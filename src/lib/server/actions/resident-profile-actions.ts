"use server";

import { randomUUID } from "node:crypto";
import { revalidatePath } from "next/cache";
import { getSessionUser } from "@/lib/server/auth";
import { createSupabaseServerClient } from "@/lib/server/supabase/server";
import { getSiteTenant, sitePath } from "@/lib/server/tenant/site";
import { fieldErrors } from "@/lib/validation/auth";
import { residentProfileSchema } from "@/lib/validation/allocation";

/**
 * A student updates their own contact details and emergency contact (Phase 4, task 10). The hostel
 * comes from the site being served, never from the form, and the RPC finds the student's record
 * from their session: no resident id is ever sent.
 */
export interface ProfileFormState {
  status: "idle" | "error" | "success";
  message?: string;
  fieldErrors?: Record<string, string>;
}

export async function updateMyProfile(_prev: ProfileFormState, formData: FormData): Promise<ProfileFormState> {
  const site = await getSiteTenant(String(formData.get("site") ?? ""));
  if (!site || site.tenant.status !== "active") return { status: "error", message: "This hostel is not available right now." };
  if (!(await getSessionUser())) return { status: "error", message: "Sign in again to save your details." };

  const parsed = residentProfileSchema.safeParse(Object.fromEntries(formData.entries()));
  if (!parsed.success) return { status: "error", message: "Check the highlighted fields.", fieldErrors: fieldErrors(parsed.error) };
  const v = parsed.data;

  const db = await createSupabaseServerClient();
  const { error } = await db.rpc("update_my_resident_profile", {
    p_tenant_id: site.tenant.id,
    p_phone_e164: v.phone,
    p_institution: v.institution,
    p_programme: v.programme,
    p_level: v.level,
    p_emergency_contact_name: v.emergencyName,
    p_emergency_contact_phone: v.emergencyPhone,
    p_emergency_contact_relationship: v.emergencyRelationship,
  });
  if (error) {
    switch (error.code) {
      case "42501":
        return { status: "error", message: "We could not find a booking for you at this hostel." };
      case "AS429":
        return { status: "error", message: "Too many changes. Please try again in an hour." };
      case "22023":
      case "23514":
        return { status: "error", message: "Check your details and try again." };
      default: {
        const reference = randomUUID().slice(0, 8);
        console.error("profile update failed", { reference, code: error.code });
        return { status: "error", message: `Could not save. Try again, or quote reference ${reference}.` };
      }
    }
  }
  revalidatePath(sitePath(site, "/portal"), "layout");
  return { status: "success", message: "Your details are saved." };
}
