"use client";

import { useState, type InputHTMLAttributes, type ReactNode } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { Icon } from "@/components/ui/Icon";
import styles from "./AuthScreen.module.css";

/** A labelled form field with hint, inline error and (for passwords) a reveal toggle. */
export function Field({
  id,
  label,
  aside,
  hint,
  error,
  password,
  ...input
}: {
  id: string;
  label: ReactNode;
  aside?: ReactNode;
  hint?: string;
  error?: string;
  password?: boolean;
} & InputHTMLAttributes<HTMLInputElement>) {
  const { t } = useI18n();
  const [show, setShow] = useState(false);
  const described = [hint ? `${id}-hint` : "", error ? `${id}-err` : ""].filter(Boolean).join(" ") || undefined;
  return (
    <div className={styles.field}>
      <div className={styles.labelRow}>
        <label htmlFor={id} className={styles.label}>
          {label}
        </label>
        {aside}
      </div>
      <div className={styles.inputWrap} data-invalid={error ? "" : undefined}>
        <input
          id={id}
          className={styles.input}
          aria-invalid={!!error || undefined}
          aria-describedby={described}
          {...input}
          type={password ? (show ? "text" : "password") : input.type}
        />
        {password && (
          <button
            type="button"
            className={styles.reveal}
            onClick={() => setShow((s) => !s)}
            aria-pressed={show}
            aria-label={show ? t.auth.hidePassword : t.auth.showPassword}
          >
            <span aria-hidden="true">{show ? t.auth.hide : t.auth.show}</span>
          </button>
        )}
      </div>
      {hint && (
        <p id={`${id}-hint`} className={styles.hint}>
          {hint}
        </p>
      )}
      {error && (
        <p id={`${id}-err`} className={styles.fieldError}>
          <Icon name="warn" />
          {error}
        </p>
      )}
    </div>
  );
}
