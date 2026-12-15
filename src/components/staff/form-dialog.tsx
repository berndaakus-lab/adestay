"use client";

import { useState, type ReactNode } from "react";
import { toast } from "sonner";
import { FormMessage, useActionForm, type ActionFormState } from "@/components/forms/form-bits";
import { Button } from "@/components/ui/button";
import { Dialog, DialogClose, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle, DialogTrigger } from "@/components/ui/dialog";

/**
 * A staff action in a dialog (UI_UX_DESIGN_SYSTEM §4): the trigger opens a form and errors show in
 * it. On success the dialog closes and the message is announced as a toast (a live region), because
 * the row holding the trigger often leaves the list once the action is done. Fields come from
 * `children`, which gets the field errors of the last attempt.
 */
export function FormDialog<S extends ActionFormState>(props: {
  action: (prev: S, formData: FormData) => Promise<S>;
  initial: S;
  hidden: Record<string, string>;
  trigger: string;
  triggerVariant?: "default" | "outline" | "destructive" | "ghost";
  title: string;
  description: ReactNode;
  confirm: string;
  destructive?: boolean;
  children?: (errors: Record<string, string>) => ReactNode;
}) {
  const { action, initial, hidden, trigger, triggerVariant, title, description, confirm, destructive, children } = props;
  const [open, setOpen] = useState(false);
  const { state, pending, formProps } = useActionForm(action, initial, {
    resetOnSuccess: true,
    onSuccess: (next) => {
      setOpen(false);
      if (next.message) toast.success(next.message);
    },
  });
  const errors = state.status === "error" ? (state.fieldErrors ?? {}) : {};

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>
        <Button type="button" variant={triggerVariant ?? (destructive ? "destructive" : "outline")}>
          {trigger}
        </Button>
      </DialogTrigger>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>{title}</DialogTitle>
          <DialogDescription>{description}</DialogDescription>
        </DialogHeader>
        <form {...formProps} className="flex flex-col gap-4" noValidate>
          {state.status === "error" ? <FormMessage state={state} /> : null}
          {Object.entries(hidden).map(([name, value]) => (
            <input key={name} type="hidden" name={name} value={value} />
          ))}
          {children?.(errors)}
          <DialogFooter>
            <DialogClose asChild>
              <Button type="button" variant="outline">
                Go back
              </Button>
            </DialogClose>
            <Button type="submit" variant={destructive ? "destructive" : "default"} disabled={pending}>
              {pending ? "Saving…" : confirm}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
