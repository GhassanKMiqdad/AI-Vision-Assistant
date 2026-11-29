"use client";

import { useEffect, useId, useRef, type ReactNode } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { Icon } from "./Icon";
import styles from "./Dialog.module.css";

export interface DialogProps {
  open: boolean;
  onClose: () => void;
  title: string;
  eyebrow?: string;
  children: ReactNode;
  /** Footer actions. */
  actions?: ReactNode;
  size?: "s" | "m" | "l";
  /** Role alertdialog for destructive confirmations. */
  alert?: boolean;
}

/**
 * Native modal <dialog>: the rest of the page becomes inert (focus is contained),
 * Escape closes, and focus returns to whatever opened it.
 */
export function Dialog({ open, onClose, title, eyebrow, children, actions, size = "s", alert }: DialogProps) {
  const ref = useRef<HTMLDialogElement>(null);
  const opener = useRef<Element | null>(null);
  const titleId = useId();
  const { t } = useI18n();

  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) {
      opener.current = document.activeElement;
      if (typeof d.showModal === "function") d.showModal();
      else d.setAttribute("open", "");
    } else if (!open && d.open) {
      d.close();
      const el = opener.current as HTMLElement | null;
      if (el && typeof el.focus === "function" && el.isConnected) el.focus();
    }
  }, [open]);

  return (
    <dialog
      ref={ref}
      className={styles.dialog}
      data-size={size}
      role={alert ? "alertdialog" : undefined}
      aria-labelledby={titleId}
      onCancel={(e) => {
        e.preventDefault();
        onClose();
      }}
      onClick={(e) => {
        if (e.target === ref.current) onClose();
      }}
    >
      {open && (
        <div className={styles.inner}>
          <header className={styles.head}>
            <div>
              {eyebrow && <p className="t-micro c-tertiary">{eyebrow}</p>}
              <h2 id={titleId} className={`t-display-m ${styles.title}`}>
                {title}
              </h2>
            </div>
            <button type="button" className={styles.close} onClick={onClose} aria-label={t.common.close}>
              <Icon name="close" />
            </button>
          </header>
          <div className={styles.body}>{children}</div>
          {actions && <footer className={styles.actions}>{actions}</footer>}
        </div>
      )}
    </dialog>
  );
}
