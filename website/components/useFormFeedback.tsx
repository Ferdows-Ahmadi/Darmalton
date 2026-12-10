"use client";

import { useId, useState } from "react";
import { fieldFeedback } from "@/lib/account-feedback";
import type { Locale } from "@/lib/locale";

export function useFormFeedback(locale: Locale) {
  const id = useId();
  const [issues, setIssues] = useState<Record<string, unknown>>({});

  function show(form: HTMLFormElement, fields?: Record<string, unknown>) {
    const next: Record<string, unknown> = {};
    let first: HTMLInputElement | undefined;
    for (const input of Array.from(form.elements)) {
      if (!(input instanceof HTMLInputElement) || !fields || !Object.hasOwn(fields, input.name)) continue;
      next[input.name] = fields[input.name];
      first ??= input;
    }
    setIssues(next);
    first?.focus();
    return Boolean(first);
  }

  function clear(name?: string) {
    if (!name) return setIssues({});
    setIssues(current => {
      if (!(name in current)) return current;
      const next = { ...current };
      delete next[name];
      return next;
    });
  }

  function props(name: string) {
    return {
      "aria-invalid": Object.hasOwn(issues, name) ? true : undefined,
      "aria-describedby": Object.hasOwn(issues, name) ? `${id}-${name}` : undefined,
      onInput: () => clear(name)
    };
  }
  function message(name: string) {
    return Object.hasOwn(issues, name) && <span className="field-error" id={`${id}-${name}`}>{fieldFeedback(name, issues[name], locale)}</span>;
  }
  return { clear, show, props, message };
}
