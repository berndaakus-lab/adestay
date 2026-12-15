"use client";

import { FormMessage, TextField, useActionForm } from "@/components/forms/form-bits";
import { Button } from "@/components/ui/button";
import { updateMyProfile, type ProfileFormState } from "@/lib/server/actions/resident-profile-actions";

const idle: ProfileFormState = { status: "idle" };

export interface MyProfile {
  phone_e164: string | null;
  institution: string | null;
  programme: string | null;
  level: string | null;
  emergency_contact_name: string | null;
  emergency_contact_phone: string | null;
  emergency_contact_relationship: string | null;
}

/** The student's own contact details and emergency contact. No resident id is sent (task 10). */
export function ProfileForm({ site, profile }: { site: string; profile: MyProfile }) {
  const { state, pending, formProps } = useActionForm(updateMyProfile, idle);
  const errors = state.status === "error" ? (state.fieldErrors ?? {}) : {};
  return (
    <form {...formProps} className="flex flex-col gap-4" noValidate>
      <FormMessage state={state} />
      <input type="hidden" name="site" value={site} />
      <TextField name="phone" label="Phone" type="tel" autoComplete="tel" required={false} defaultValue={profile.phone_e164 ?? ""} error={errors.phone} />
      <TextField name="institution" label="Institution" required={false} maxLength={120} defaultValue={profile.institution ?? ""} error={errors.institution} />
      <div className="grid gap-4 sm:grid-cols-2">
        <TextField name="programme" label="Programme" required={false} maxLength={120} defaultValue={profile.programme ?? ""} error={errors.programme} />
        <TextField name="level" label="Level" required={false} maxLength={40} defaultValue={profile.level ?? ""} error={errors.level} />
      </div>
      <fieldset className="flex flex-col gap-4">
        <legend className="mb-1 text-sm font-semibold">Emergency contact</legend>
        <TextField name="emergencyName" label="Name" required={false} maxLength={120} autoComplete="off" defaultValue={profile.emergency_contact_name ?? ""} error={errors.emergencyName} />
        <div className="grid gap-4 sm:grid-cols-2">
          <TextField name="emergencyPhone" label="Phone" type="tel" required={false} autoComplete="off" defaultValue={profile.emergency_contact_phone ?? ""} error={errors.emergencyPhone} />
          <TextField name="emergencyRelationship" label="Relationship" required={false} maxLength={60} autoComplete="off" defaultValue={profile.emergency_contact_relationship ?? ""} error={errors.emergencyRelationship} />
        </div>
      </fieldset>
      <p className="text-sm text-muted-foreground">To change your name, email or student ID number, contact the hostel.</p>
      <Button type="submit" disabled={pending} className="self-start">
        {pending ? "Saving…" : "Save details"}
      </Button>
    </form>
  );
}
