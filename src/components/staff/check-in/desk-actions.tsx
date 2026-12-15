"use client";

import { useId } from "react";
import { TextField } from "@/components/forms/form-bits";
import { ReasonField } from "@/components/staff/allocations/bed-actions";
import { FormDialog } from "@/components/staff/form-dialog";
import { FieldError } from "@/components/ui/field";
import type { StaffFormState } from "@/lib/server/actions/allocation-actions";

type Action = (prev: StaffFormState, formData: FormData) => Promise<StaffFormState>;
const idle: StaffFormState = { status: "idle" };

function Check({ name, label, error }: { name: string; label: string; error?: string }) {
  const id = `${useId()}-${name}`;
  return (
    <div className="flex flex-col gap-1">
      <label htmlFor={id} className="flex min-h-11 cursor-pointer items-center gap-3 text-sm">
        <input
          id={id}
          type="checkbox"
          name={name}
          className="size-5 accent-primary"
          aria-invalid={error ? true : undefined}
          aria-describedby={error ? `${id}-error` : undefined}
        />
        {label}
      </label>
      {error ? <FieldError id={`${id}-error`}>{error}</FieldError> : null}
    </div>
  );
}

export function CheckInDialog({ action, allocationId, student, isAdmin }: { action: Action; allocationId: string; student: string; isAdmin: boolean }) {
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ id: allocationId }}
      trigger="Check in"
      triggerVariant="default"
      title={`Check in ${student}`}
      description="Seeing the student's ID is required. The booking is then marked as fulfilled."
      confirm="Check in"
    >
      {(errors) => (
        <>
          <fieldset className="flex flex-col gap-1">
            <legend className="mb-1 text-sm font-semibold">Checklist</legend>
            <Check name="idSighted" label="I have seen the student's ID" error={errors.idSighted} />
            <Check name="keysIssued" label="Keys issued" />
          </fieldset>
          <TextField name="roomCondition" label="Room condition" required={false} maxLength={200} error={errors.roomCondition} />
          <ReasonField name="notes" label="Notes" hint="Staff records only." required={false} error={errors.notes} />
          {isAdmin ? (
            <ReasonField
              name="overrideReason"
              label="Payment override reason"
              hint="Only if the payment needed for check-in is not complete. Audited."
              required={false}
              error={errors.overrideReason}
            />
          ) : null}
        </>
      )}
    </FormDialog>
  );
}

export function CheckOutDialog({ action, allocationId, student }: { action: Action; allocationId: string; student: string }) {
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ id: allocationId }}
      trigger="Check out"
      title={`Check out ${student}`}
      description="The bed is free again from tomorrow."
      confirm="Check out"
    >
      {(errors) => (
        <>
          <Check name="keysReturned" label="Keys returned" />
          <TextField name="roomCondition" label="Room condition" required={false} maxLength={200} error={errors.roomCondition} />
          <TextField
            name="damage"
            label="Damage charge (GH₵)"
            inputMode="numeric"
            required={false}
            description="Recorded for billing later. Leave empty if none."
            error={errors.damage}
          />
          <ReasonField name="notes" label="Notes" hint="Staff records only." required={false} error={errors.notes} />
        </>
      )}
    </FormDialog>
  );
}

export function NoShowDialog({ action, allocationId, student }: { action: Action; allocationId: string; student: string }) {
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ id: allocationId }}
      trigger="Mark no-show"
      title={`Mark ${student} as a no-show?`}
      description="This cancels the booking and frees the bed. It cannot be undone."
      confirm="Mark no-show"
      destructive
    >
      {(errors) => <ReasonField name="notes" label="Notes" hint="Staff records only." required={false} error={errors.notes} />}
    </FormDialog>
  );
}
