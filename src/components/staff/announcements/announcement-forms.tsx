"use client";

import { useId, useState } from "react";
import { SelectField, TextField } from "@/components/forms/form-bits";
import { FormDialog } from "@/components/staff/form-dialog";
import { Field, FieldDescription, FieldError, FieldLabel } from "@/components/ui/field";
import { Textarea } from "@/components/ui/textarea";
import type { StaffFormState } from "@/lib/server/actions/allocation-actions";

type Action = (prev: StaffFormState, formData: FormData) => Promise<StaffFormState>;
const idle: StaffFormState = { status: "idle" };

export interface AnnouncementDraft {
  id: string;
  title: string;
  body: string;
  audience: "all_residents" | "period";
  booking_period_id: string | null;
  published_at: string | null;
  expires_on: string | null;
}

function Fields({ errors, periods, value }: { errors: Record<string, string>; periods: { id: string; name: string }[]; value?: AnnouncementDraft }) {
  const bodyId = `${useId()}-body`;
  const publishId = `${useId()}-publish`;
  const [audience, setAudience] = useState<string>(value?.audience ?? "all_residents");
  return (
    <>
      <TextField name="title" label="Title" defaultValue={value?.title} maxLength={120} autoComplete="off" error={errors.title} />
      <Field data-invalid={errors.body ? true : undefined}>
        <FieldLabel htmlFor={bodyId}>Message</FieldLabel>
        <Textarea
          id={bodyId}
          name="body"
          required
          rows={6}
          maxLength={4000}
          defaultValue={value?.body}
          aria-invalid={errors.body ? true : undefined}
          aria-describedby={`${bodyId}-hint${errors.body ? ` ${bodyId}-error` : ""}`}
        />
        <FieldDescription id={`${bodyId}-hint`}>Plain text. Residents see it in their portal.</FieldDescription>
        {errors.body ? <FieldError id={`${bodyId}-error`}>{errors.body}</FieldError> : null}
      </Field>
      <SelectField
        name="audience"
        label="Who sees it"
        defaultValue={audience}
        onValueChange={setAudience}
        options={[
          { value: "all_residents", label: "All current residents" },
          { value: "period", label: "Residents of one booking period" },
        ]}
        error={errors.audience}
      />
      {audience === "period" ? (
        <SelectField
          name="periodId"
          label="Booking period"
          defaultValue={value?.booking_period_id ?? periods[0]?.id}
          options={periods.map((p) => ({ value: p.id, label: p.name }))}
          error={errors.periodId}
        />
      ) : null}
      <TextField
        name="expiresOn"
        label="Show until"
        type="date"
        required={false}
        defaultValue={value?.expires_on ?? ""}
        description="Leave empty to show it until you withdraw it."
        error={errors.expiresOn}
      />
      {value?.published_at ? null : (
        <label htmlFor={publishId} className="flex min-h-11 cursor-pointer items-center gap-3 text-sm">
          <input id={publishId} type="checkbox" name="publish" className="size-5 accent-primary" />
          Publish now (otherwise it is saved as a draft)
        </label>
      )}
    </>
  );
}

export function AnnouncementDialog({ action, periods, value }: { action: Action; periods: { id: string; name: string }[]; value?: AnnouncementDraft }) {
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={value ? { id: value.id } : {}}
      trigger={value ? "Edit" : "New announcement"}
      triggerVariant={value ? "outline" : "default"}
      title={value ? "Edit announcement" : "New announcement"}
      description={value?.published_at ? "Changes show to residents straight away." : "Drafts are visible only to staff."}
      confirm="Save"
    >
      {(errors) => <Fields errors={errors} periods={periods} value={value} />}
    </FormDialog>
  );
}

export function WithdrawAnnouncementDialog({ action, id, title }: { action: Action; id: string; title: string }) {
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ id }}
      trigger="Withdraw"
      title={`Withdraw "${title}"?`}
      description="Residents stop seeing it now. It stays in the list for your records."
      confirm="Withdraw"
      destructive
    />
  );
}

export function DeleteDraftDialog({ action, id, title }: { action: Action; id: string; title: string }) {
  return (
    <FormDialog
      action={action}
      initial={idle}
      hidden={{ id }}
      trigger="Delete draft"
      title={`Delete "${title}"?`}
      description="The draft is removed. This cannot be undone."
      confirm="Delete draft"
      destructive
    />
  );
}
