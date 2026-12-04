"use client";

import { useI18n } from "@/i18n/I18nProvider";
import { techDate, techPlural } from "@/i18n/format";
import type { AgentRun, Message } from "@/lib/api/types";
import { seconds } from "./agentState";
import styles from "./Agent.module.css";

/**
 * Provenance of an agent answer: AGENT · model · N tools · 3.2 s (date in the title).
 * Iris violet (machine voice). Technical parts are LTR mono islands; the tool count
 * is prose in the interface language with Western digits.
 */
export function AgentStamp({ message, run }: { message: Message; run: AgentRun | null }) {
  const { t, locale } = useI18n();
  const model = run?.model ?? message.provider?.model ?? null;
  const mode = run?.mode ?? message.provider?.mode ?? "live";
  const parts = [
    model && (
      <bdi dir="ltr" className="t-mono t-micro">
        {model}
      </bdi>
    ),
    mode !== "live" && (
      <bdi dir="ltr" className="t-mono t-micro">
        {mode}
      </bdi>
    ),
    run && <span className={`${styles.count} t-micro`}>{techPlural(locale, t.agent.toolCount, run.tool_call_count)}</span>,
    run?.duration_ms != null && (
      <bdi dir="ltr" className="t-mono t-micro">
        {seconds(run.duration_ms)}
      </bdi>
    ),
  ].filter(Boolean);
  return (
    <p className={styles.stampLine} data-testid="agent-stamp" title={techDate(message.created_at)}>
      <span className="sr-only">{t.agent.stampLabel}: </span>
      <span className={styles.stamp} aria-hidden="true">
        <span className={styles.stampInner}>{t.agent.stamp}</span>
      </span>
      {parts.map((p, i) => (
        <span key={i} className={styles.stampPart}>
          {i > 0 && (
            <span className={styles.sep} aria-hidden="true">
              ·{" "}
            </span>
          )}
          {p}
        </span>
      ))}
    </p>
  );
}
