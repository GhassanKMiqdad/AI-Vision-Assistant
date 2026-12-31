"use client";

import { useI18n } from "@/i18n/I18nProvider";
import { techDate } from "@/i18n/format";
import { useCapabilities } from "@/components/providers/CapabilitiesProvider";
import type { ProviderStatus } from "@/lib/api/types";
import { providerHealth } from "@/lib/capabilityState";
import styles from "./InstrumentStatus.module.css";

/** What the configured AI stack can actually do, right now. `detailed` adds provider, model and check time. */
export function InstrumentStatus({ detailed = false, headingLevel = 2 }: { detailed?: boolean; headingLevel?: 2 | 3 }) {
  const { t } = useI18n();
  const { status, capabilities } = useCapabilities();
  const rows: { key: string; label: string; p: ProviderStatus | null }[] = [
    { key: "vision", label: t.capabilities.vision, p: capabilities?.vision ?? null },
    { key: "ocr", label: t.capabilities.ocr, p: capabilities?.ocr ?? null },
    { key: "detection", label: t.capabilities.detection, p: capabilities?.detection ?? null },
    { key: "agent", label: t.capabilities.agent, p: capabilities?.agent ?? null },
  ];
  const H = headingLevel === 2 ? "h2" : "h3";
  return (
    <section className={styles.status} aria-labelledby="instrument-status" data-detailed={detailed || undefined}>
      <H id="instrument-status" className={styles.heading}>
        {t.capabilities.statusTitle}
      </H>
      {status === "error" ? (
        <p className="t-small c-secondary">{t.capabilities.unreachable}</p>
      ) : (
        <dl className={styles.list}>
          {rows.map((r) => {
            const health = providerHealth(r.p);
            return (
              <div key={r.key} className={styles.row} data-mode={health ?? "loading"}>
                <dt>{r.label}</dt>
                <dd className={styles.mode}>
                  <span className={styles.dot} aria-hidden="true" />
                  {health ? t.capabilities.health[health] : t.capabilities.checking}
                </dd>
                {detailed && (
                  <dd className={`${styles.source} t-mono`}>
                    <bdi dir="ltr">{r.p ? [r.p.provider, r.p.model].filter(Boolean).join(" · ") : "—"}</bdi>
                    {r.p?.checked_at && (
                      <span className={styles.checked}>
                        {" "}
                        · <bdi dir="ltr">{techDate(r.p.checked_at)}</bdi>
                      </span>
                    )}
                  </dd>
                )}
              </div>
            );
          })}
        </dl>
      )}
    </section>
  );
}
