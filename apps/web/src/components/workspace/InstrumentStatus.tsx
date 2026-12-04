"use client";

import { useI18n } from "@/i18n/I18nProvider";
import { useCapabilities } from "@/components/providers/CapabilitiesProvider";
import type { ProviderStatus } from "@/lib/api/types";
import styles from "./InstrumentStatus.module.css";

/** Margin metadata: what the configured AI stack can actually do, right now. */
export function InstrumentStatus() {
  const { t } = useI18n();
  const { status, capabilities } = useCapabilities();
  const rows: { key: string; label: string; p: ProviderStatus | null }[] = [
    { key: "vision", label: t.capabilities.vision, p: capabilities?.vision ?? null },
    { key: "ocr", label: t.capabilities.ocr, p: capabilities?.ocr ?? null },
    { key: "detection", label: t.capabilities.detection, p: capabilities?.detection ?? null },
    { key: "agent", label: t.capabilities.agent, p: capabilities?.agent ?? null },
  ];
  return (
    <section className={styles.status} aria-labelledby="instrument-status">
      <h2 id="instrument-status" className="t-micro c-tertiary">
        {t.capabilities.statusTitle}
      </h2>
      {status === "error" ? (
        <p className="t-small c-secondary">{t.capabilities.unreachable}</p>
      ) : (
        <dl className={styles.list}>
          {rows.map((r) => (
            <div key={r.key} className={styles.row} data-mode={r.p?.mode ?? "loading"}>
              <dt>{r.label}</dt>
              <dd className={`${styles.source} t-mono`}>
                <bdi dir="ltr">{r.p ? [r.p.provider, r.p.model].filter(Boolean).join(" · ") : "—"}</bdi>
              </dd>
              <dd className={styles.mode}>
                <span className={styles.dot} aria-hidden="true" />
                {r.p ? t.capabilities.modes[r.p.mode] : t.capabilities.checking}
              </dd>
            </div>
          ))}
        </dl>
      )}
    </section>
  );
}
