"use client";

import { SelectField, TextField } from "@/components/forms/form-bits";
import { ReasonField } from "@/components/staff/allocations/bed-actions";
import { FormDialog } from "@/components/staff/form-dialog";
import type { StaffFormState } from "@/lib/server/actions/allocation-actions";

type Action = (prev: StaffFormState, formData: FormData) => Promise<StaffFormState>;
const idle: StaffFormState = { status: "idle" };

export interface ResidentDetails {
  id: string;
  full_name: string;
  email: string | null;
  phone_e164: string | null;
  institution: string | null;
  programme: string | null;
  level: string | null;
}

export interface ResidentSensitive {
  gender: string | null;
  student_id_number: string | null;
  emergency_contact_name: string | null;
  emergency_contact_phone: string | null;
  emergency_contact_relationship: string | null;
}

const GENDERS = [
  { value: "", label: "Not recorded" },
  { value: "female", label: "Female" },
  { value: "male", label: "Male" },
  { value: "undisclosed", label: "Prefers not to say" },
] as const;

export function EditResidentDialog({ action, resident }: { action: Action; resident: ResidentDetails }) {
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ id: resident.id }}
      trigger="Edit details"
      title="Edit resident details"
      description="An email address or a phone number is needed so the hostel can reach them."
      confirm="Save details"
    >
      {(errors) => (
        <>
          <TextField name="fullName" label="Full name" defaultValue={resident.full_name} maxLength={120} autoComplete="off" error={errors.fullName} />
          <TextField name="email" label="Email" type="email" defaultValue={resident.email ?? ""} required={false} autoComplete="off" error={errors.email} />
          <TextField name="phone" label="Phone" type="tel" defaultValue={resident.phone_e164 ?? ""} required={false} autoComplete="off" error={errors.phone} />
          <TextField name="institution" label="Institution" defaultValue={resident.institution ?? ""} required={false} maxLength={120} error={errors.institution} />
          <TextField name="programme" label="Programme" defaultValue={resident.programme ?? ""} required={false} maxLength={120} error={errors.programme} />
          <TextField name="level" label="Level" defaultValue={resident.level ?? ""} required={false} maxLength={40} error={errors.level} />
        </>
      )}
    </FormDialog>
  );
}

export function EditSensitiveDialog({ action, residentId, sensitive }: { action: Action; residentId: string; sensitive: ResidentSensitive }) {
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ id: residentId }}
      trigger="Edit private details"
      title="Edit private details"
      description="Only staff allowed to see private details can see or change these."
      confirm="Save private details"
    >
      {(errors) => (
        <>
          <SelectField name="gender" label="Gender" options={GENDERS} defaultValue={sensitive.gender ?? ""} error={errors.gender} />
          <TextField name="studentIdNumber" label="Student ID number" defaultValue={sensitive.student_id_number ?? ""} required={false} maxLength={40} autoComplete="off" error={errors.studentIdNumber} />
          <TextField name="emergencyName" label="Emergency contact name" defaultValue={sensitive.emergency_contact_name ?? ""} required={false} maxLength={120} autoComplete="off" error={errors.emergencyName} />
          <TextField name="emergencyPhone" label="Emergency contact phone" type="tel" defaultValue={sensitive.emergency_contact_phone ?? ""} required={false} autoComplete="off" error={errors.emergencyPhone} />
          <TextField name="emergencyRelationship" label="Relationship" defaultValue={sensitive.emergency_contact_relationship ?? ""} required={false} maxLength={60} autoComplete="off" error={errors.emergencyRelationship} />
        </>
      )}
    </FormDialog>
  );
}

export function BlockResidentDialog({ action, residentId, name, blocked }: { action: Action; residentId: string; name: string; blocked: boolean }) {
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ id: residentId, blocked: blocked ? "false" : "true" }}
      trigger={blocked ? "Unblock" : "Block"}
      title={blocked ? `Unblock ${name}?` : `Block ${name}?`}
      description={blocked ? "They will be able to send booking requests again." : "They will not be able to send new booking requests. A current stay is not affected."}
      confirm={blocked ? "Unblock resident" : "Block resident"}
      destructive={!blocked}
    >
      {(errors) => <ReasonField name="reason" label="Reason" hint="Staff records only. Audited." error={errors.reason} />}
    </FormDialog>
  );
}
