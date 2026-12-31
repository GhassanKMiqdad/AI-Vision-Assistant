"use client";

import { useState } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { useCapabilities } from "@/components/providers/CapabilitiesProvider";
import { Icon } from "@/components/ui/Icon";
import { providerHealth } from "@/lib/capabilityState";
import styles from "./CapabilityNotice.module.css";

const KEY = "ava.notice.dismissed";

function readDismissed(): string | null {
  try {
    return window.sessionStorage.getItem(KEY);
  } catch {
    return null;
  }
}

/**
 * A quiet, honest notice when the vision model is not live. It explains what
 * the product can do right now instead of alarming the user.
 */
export function CapabilityNotice() {
  const { t } = useI18n();
  const { capabilities } = useCapabilities();
  const [dismissed, setDismissed] = useState<string | null>(() =>
    typeof window === "undefined" ? null : readDismissed(),
  );
  // "live" is only claimed once verified; otherwise the notice says what is actually known.
  const mode = providerHealth(capabilities?.vision);
  if (!mode || mode === "live" || dismissed === mode) return null;

  const copy =
    mode === "unverified"
      ? { title: t.capabilities.unverifiedTitle, body: t.capabilities.unverifiedBody }
      : mode === "unreachable"
        ? { title: t.capabilities.unreachableTitle, body: t.capabilities.unreachableBody }
        : mode === "basic"
      ? { title: t.capabilities.basicTitle, body: t.capabilities.basicBody }
      : mode === "demo"
        ? { title: t.capabilities.demoTitle, body: t.capabilities.demoBody }
        : { title: t.capabilities.unavailableTitle, body: t.capabilities.unavailableBody };

  return (
    <aside className={styles.notice} data-mode={mode} aria-labelledby="capability-notice-title" data-testid="capability-notice">
      <div className={styles.inner}>
        <p className={`${styles.code} t-mono t-micro`} aria-hidden="true">
          VISION · {mode === "unverified" || mode === "unreachable" ? `LIVE · ${mode.toUpperCase()}` : mode.toUpperCase()}
        </p>
        <div className={styles.copy}>
          <h2 id="capability-notice-title" className={styles.title}>
            {copy.title}
          </h2>
          <p className={styles.body}>{copy.body}</p>
          {/* Server notes are English operator text: shown only when the specific reason matters. */}
          {(mode === "unavailable" || mode === "unreachable") && capabilities?.vision.note && (
            <p className={`${styles.note} t-small`} lang="en" dir="ltr">
              {capabilities.vision.note}
            </p>
          )}
        </div>
        <button
          type="button"
          className={styles.dismiss}
          aria-label={t.capabilities.dismiss}
          onClick={() => {
            try {
              window.sessionStorage.setItem(KEY, mode);
            } catch {
              /* ignore */
            }
            setDismissed(mode);
          }}
        >
          <Icon name="close" />
        </button>
      </div>
    </aside>
  );
}
