import { z } from "zod";
import { parseCedisToPesewas } from "@/lib/money";
import { normalizePhone } from "@/lib/phone";

/**
 * Phase 4 forms: beds, check-in/out, announcements and the student's own profile. The RPCs and
 * table constraints repeat every rule; these give clear form errors.
 */
const NO_CONTROL_CHARACTERS = /^[^\u0000-\u001f\u007f]*$/;

const reason = z.string("Give a short reason").trim().min(3, "Give a short reason").max(500, "Reason is too long");
const optionalReason = z
  .string()
  .trim()
  .max(500, "Reason is too long")
  .optional()
  .transform((v) => v || null)
  .refine((v) => v === null || v.length >= 3, "Give a short reason");
const notes = z
  .string()
  .trim()
  .max(1000, "Notes can be up to 1000 characters")
  .optional()
  .transform((v) => v || null);
const checkbox = z
  .string()
  .optional()
  .transform((v) => v === "on" || v === "true");
const optionalLine = (max: number, label: string) =>
  z
    .string()
    .trim()
    .max(max, `${label} is too long`)
    .regex(NO_CONTROL_CHARACTERS, `${label} contains characters that are not allowed`)
    .optional()
    .transform((v) => v || null);
const optionalPhone = (label: string) =>
  z
    .string()
    .optional()
    .transform((value, ctx) => {
      if (!value?.trim()) return null;
      const phone = normalizePhone(value);
      if (!phone) {
        ctx.addIssue({ code: "custom", message: `Enter a valid ${label}, e.g. 024 123 4567` });
        return z.NEVER;
      }
      return phone;
    });

// ---------------------------------------------------------------------------------------------
// Beds (allocations.manage)
// ---------------------------------------------------------------------------------------------
export const assignBedSchema = z.object({
  reservationId: z.uuid("Choose a booking"),
  bedId: z.uuid("Choose a bed"),
  overrideReason: optionalReason,
});
export const releaseBedSchema = z.object({ id: z.uuid("Choose a valid bed"), reason });
export const moveBedSchema = z.object({ id: z.uuid("Choose a valid bed"), bedId: z.uuid("Choose the new bed"), reason });

// ---------------------------------------------------------------------------------------------
// Arrivals and departures (checkin.manage)
// ---------------------------------------------------------------------------------------------
export const checkInSchema = z
  .object({
    id: z.uuid("Choose a valid stay"),
    idSighted: checkbox,
    keysIssued: checkbox,
    roomCondition: optionalLine(200, "Room condition"),
    notes,
    overrideReason: optionalReason,
  })
  .refine((v) => v.idSighted, { message: "Confirm that you have seen the student's ID", path: ["idSighted"] });

export const checkOutSchema = z.object({
  id: z.uuid("Choose a valid stay"),
  keysReturned: checkbox,
  roomCondition: optionalLine(200, "Room condition"),
  damage: z
    .string()
    .optional()
    .transform((value, ctx) => {
      if (!value?.trim()) return null;
      const pesewas = parseCedisToPesewas(value);
      if (pesewas === null || pesewas < 0 || pesewas > 100_000_000) {
        ctx.addIssue({ code: "custom", message: "Enter an amount in cedis, e.g. 150 or 150.50" });
        return z.NEVER;
      }
      return pesewas;
    }),
  notes,
});

export const noShowSchema = z.object({ id: z.uuid("Choose a valid stay"), notes });

// ---------------------------------------------------------------------------------------------
// Announcements (announcements.manage)
// ---------------------------------------------------------------------------------------------
export const announcementSchema = z
  .object({
    id: z.union([z.uuid(), z.literal("")]).optional().transform((v) => v || null),
    title: z
      .string("Enter a title")
      .trim()
      .min(3, "Enter a title of at least 3 characters")
      .max(120, "The title can be up to 120 characters")
      .regex(NO_CONTROL_CHARACTERS, "The title contains characters that are not allowed"),
    body: z.string("Write the announcement").trim().min(1, "Write the announcement").max(4000, "Keep it under 4000 characters"),
    audience: z.enum(["all_residents", "period"], "Choose who sees it"),
    periodId: z.union([z.uuid(), z.literal("")]).optional().transform((v) => v || null),
    publish: checkbox,
    expiresOn: z
      .string()
      .trim()
      .optional()
      .transform((v) => v || null)
      .refine((v) => v === null || /^\d{4}-\d{2}-\d{2}$/.test(v), "Enter a valid date"),
  })
  .refine((v) => v.audience === "all_residents" || v.periodId, { message: "Choose a period", path: ["periodId"] });

export const announcementIdSchema = z.object({ id: z.uuid("Choose a valid announcement") });

// ---------------------------------------------------------------------------------------------
// The student's own profile (portal)
// ---------------------------------------------------------------------------------------------
export const residentProfileSchema = z
  .object({
    phone: optionalPhone("phone number"),
    institution: optionalLine(120, "Institution"),
    programme: optionalLine(120, "Programme"),
    level: optionalLine(40, "Level"),
    emergencyName: optionalLine(120, "Emergency contact name"),
    emergencyPhone: optionalPhone("emergency contact phone"),
    emergencyRelationship: optionalLine(60, "Relationship"),
  })
  .refine((v) => !v.emergencyName === !v.emergencyPhone, {
    message: "Give both the emergency contact's name and phone",
    path: ["emergencyPhone"],
  });

export type ResidentProfileInput = z.output<typeof residentProfileSchema>;

// ---------------------------------------------------------------------------------------------
// Resident records (residents.manage; sensitive fields also residents.read_sensitive), task 12
// ---------------------------------------------------------------------------------------------
export const staffResidentSchema = z
  .object({
    id: z.uuid("Choose a valid resident"),
    fullName: z.string("Enter the full name").trim().min(2, "Enter the full name").max(120, "Name is too long").regex(NO_CONTROL_CHARACTERS, "Name contains characters that are not allowed"),
    email: z
      .string()
      .trim()
      .optional()
      .transform((v) => v?.toLowerCase() || null)
      .refine((v) => v === null || z.email().safeParse(v).success, "Enter a valid email address"),
    phone: optionalPhone("phone number"),
    institution: optionalLine(120, "Institution"),
    programme: optionalLine(120, "Programme"),
    level: optionalLine(40, "Level"),
  })
  .refine((v) => v.email !== null || v.phone !== null, { path: ["email"], message: "Give an email address or a phone number" });

export const residentSensitiveSchema = z
  .object({
    id: z.uuid("Choose a valid resident"),
    gender: z.enum(["", "female", "male", "undisclosed"], "Choose a listed option").optional().transform((v) => v || null),
    studentIdNumber: optionalLine(40, "Student ID number"),
    emergencyName: optionalLine(120, "Name"),
    emergencyPhone: optionalPhone("phone number"),
    emergencyRelationship: optionalLine(60, "Relationship"),
  })
  .refine((v) => (v.emergencyName === null) === (v.emergencyPhone === null), {
    path: ["emergencyPhone"],
    message: "Give both the emergency contact's name and phone, or neither",
  });

export const residentBlockSchema = z.object({
  id: z.uuid("Choose a valid resident"),
  blocked: z.enum(["true", "false"]).transform((v) => v === "true"),
  reason,
});