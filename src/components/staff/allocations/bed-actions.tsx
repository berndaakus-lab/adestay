"use client";

import { useId, useState } from "react";
import { FormDialog } from "@/components/staff/form-dialog";
import { Field, FieldDescription, FieldError, FieldLabel } from "@/components/ui/field";
import { Textarea } from "@/components/ui/textarea";
import type { StaffFormState } from "@/lib/server/actions/allocation-actions";

type Action = (prev: StaffFormState, formData: FormData) => Promise<StaffFormState>;
type Choice = { value: string; label: string; sameType: boolean };
const idle: StaffFormState = { status: "idle" };

export function ReasonField({ name, label, hint, error, required = true }: { name: string; label: string; hint: string; error?: string; required?: boolean }) {
  const id = `${useId()}-${name}`;
  return (
    <Field data-invalid={error ? true : undefined}>
      <FieldLabel htmlFor={id}>
        {label}
        {required ? null : <span className="font-normal text-muted-foreground"> (optional)</span>}
      </FieldLabel>
      <Textarea
        id={id}
        name={name}
        required={required}
        rows={3}
        maxLength={500}
        aria-invalid={error ? true : undefined}
        aria-describedby={`${id}-hint${error ? ` ${id}-error` : ""}`}
      />
      <FieldDescription id={`${id}-hint`}>{hint}</FieldDescription>
      {error ? <FieldError id={`${id}-error`}>{error}</FieldError> : null}
    </Field>
  );
}

/** Bed picker: beds of the booked room type first; any other type asks for a reason. */
function BedPicker({ choices, errors, reasonName }: { choices: Choice[]; errors: Record<string, string>; reasonName: string | null }) {
  const id = useId();
  const [bed, setBed] = useState(choices[0]?.value ?? "");
  const chosen = choices.find((c) => c.value === bed);
  const same = choices.filter((c) => c.sameType);
  const other = choices.filter((c) => !c.sameType);
  return (
    <>
      <Field data-invalid={errors.bedId ? true : undefined}>
        <FieldLabel htmlFor={id}>Bed</FieldLabel>
        <select
          id={id}
          name="bedId"
          value={bed}
          onChange={(event) => setBed(event.target.value)}
          aria-invalid={errors.bedId ? true : undefined}
          aria-describedby={errors.bedId ? `${id}-error` : undefined}
          className="h-11 w-full rounded-sm border border-input bg-card px-3 text-sm text-foreground focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring"
        >
          {same.length ? (
            <optgroup label="Booked room type">
              {same.map((c) => <option key={c.value} value={c.value}>{c.label}</option>)}
            </optgroup>
          ) : null}
          {other.length ? (
            <optgroup label="Other room types (reason needed)">
              {other.map((c) => <option key={c.value} value={c.value}>{c.label}</option>)}
            </optgroup>
          ) : null}
        </select>
        {errors.bedId ? <FieldError id={`${id}-error`}>{errors.bedId}</FieldError> : null}
      </Field>
      {reasonName && chosen && !chosen.sameType ? (
        <ReasonField
          name={reasonName}
          label="Reason for another room type"
          hint="Staff records only. The price the student agreed does not change."
          error={errors[reasonName]}
        />
      ) : null}
    </>
  );
}

export function AssignBedDialog({ action, reservationId, reference, choices }: { action: Action; reservationId: string; reference: string; choices: Choice[] }) {
  if (!choices.length) return <p className="text-sm text-muted-foreground">No free bed for this period.</p>;
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ reservationId }}
      trigger="Assign bed"
      triggerVariant="default"
      title={`Assign a bed to ${reference}`}
      description="Only beds free for the whole period are listed. The student sees their bed in their portal."
      confirm="Assign bed"
    >
      {(errors) => <BedPicker choices={choices} errors={errors} reasonName="overrideReason" />}
    </FormDialog>
  );
}

export function MoveBedDialog({ action, allocationId, student, occupied, choices }: { action: Action; allocationId: string; student: string; occupied: boolean; choices: Choice[] }) {
  if (!choices.length) return null;
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ id: allocationId }}
      trigger="Move"
      title={`Move ${student}?`}
      description={occupied ? "The student is checked in, so the move takes effect today. Their old bed is free from tomorrow." : "The new bed keeps the same stay dates. Moving to another room type is allowed; the reason below is kept."}
      confirm="Move student"
    >
      {(errors) => (
        <>
          <BedPicker choices={choices} errors={errors} reasonName={null} />
          <ReasonField name="reason" label="Reason" hint="Staff records only." error={errors.reason} />
        </>
      )}
    </FormDialog>
  );
}

export function ReleaseBedDialog({ action, allocationId, student }: { action: Action; allocationId: string; student: string }) {
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ id: allocationId }}
      trigger="Release"
      title={`Release ${student}'s bed?`}
      description="The booking stays; only the bed is freed so you can assign another one."
      confirm="Release bed"
      destructive
    >
      {(errors) => <ReasonField name="reason" label="Reason" hint="Staff records only." error={errors.reason} />}
    </FormDialog>
  );
}
