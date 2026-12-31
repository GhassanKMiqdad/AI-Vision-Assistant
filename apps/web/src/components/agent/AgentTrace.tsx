"use client";

import { useEffect, useState } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt } from "@/i18n/format";
import { Button } from "@/components/ui/Button";
import { isKnownTool, seconds, summarizeArgs, type ArgPart, type Detent, type DetentStatus, type RunState } from "./agentState";
import styles from "./Agent.module.css";

/** The detent mark: a lens-barrel ring with seven notches. Running = steps 1/7 turn per click. */
export function DetentMark({ status }: { status: DetentStatus | "thinking" }) {
  const notches = Array.from({ length: 7 }, (_, i) => {
    const a = (i / 7) * Math.PI * 2 - Math.PI / 2;
    return { x1: 6.2 * Math.cos(a), y1: 6.2 * Math.sin(a), x2: 8 * Math.cos(a), y2: 8 * Math.sin(a) };
  });
  return (
    <svg className={styles.mark} data-status={status} viewBox="-10 -10 20 20" width="20" height="20" aria-hidden="true" focusable="false">
      <circle r="8.6" className={styles.markBed} />
      <g className={styles.markRotor}>
        <circle r="5" className={styles.markRing} />
        {notches.map((n, i) => (
          <line key={i} {...n} className={styles.markNotch} data-index={i} />
        ))}
      </g>
      {status === "done" && <path d="M-2.6 0.2l1.8 1.8 3.4-3.6" className={styles.markGlyph} />}
      {status === "error" && <path d="M-2 -2l4 4M2 -2l-4 4" className={styles.markGlyph} />}
    </svg>
  );
}

export function ArgSummary({ parts }: { parts: ArgPart[] }) {
  if (!parts.length) return null;
  return (
    <span className={styles.args}>
      {parts.map((p, i) =>
        p.tech ? (
          <bdi key={i} dir="ltr" className="t-mono">
            {p.text}
          </bdi>
        ) : (
          <bdi key={i} dir="auto">
            {p.text}
          </bdi>
        ),
      )}
    </span>
  );
}

export function useToolLabel() {
  const { t } = useI18n();
  return (name: string) => (isKnownTool(name) ? t.agent.tools[name] : t.agent.tools.unknown);
}

function DetentRow({ d, index }: { d: Detent; index: number }) {
  const { t } = useI18n();
  const label = useToolLabel();
  return (
    <li className={styles.detent} data-status={d.status} data-testid="detent" data-tool={d.name}>
      <DetentMark status={d.status} />
      <div className={styles.detentBody}>
        <p className={styles.detentHead}>
          <span className={`${styles.detentN} t-mono`} dir="ltr">
            {String(index + 1).padStart(2, "0")}
          </span>
          <span className={styles.detentLabel}>{label(d.name)}</span>
          {!isKnownTool(d.name) && (
            <bdi dir="ltr" className={`${styles.toolId} t-mono`}>
              {d.name}
            </bdi>
          )}
          <ArgSummary parts={summarizeArgs(d.name, d.args)} />
          <span className={styles.detentStatus}>
            <span className="sr-only">{t.agent.status[d.status]}</span>
            {d.status !== "running" && (
              <span className="t-mono" dir="ltr" aria-hidden={d.durationMs === null || undefined}>
                {seconds(d.durationMs)}
              </span>
            )}
          </span>
        </p>
        {d.duplicate && <p className={styles.detentNote}>{t.agent.status.duplicate}</p>}
        {d.status === "error" && d.code !== "cancelled" && (
          <p className={styles.detentError}>
            <bdi dir="ltr" className="t-mono">
              {d.code}
            </bdi>{" "}
            {d.message && <bdi dir="auto">{d.message}</bdi>}
          </p>
        )}
      </div>
    </li>
  );
}

/** Live elapsed time, frozen once the run settles. */
function useElapsed(running: boolean, finalMs: number | null) {
  const [startedAt] = useState(() => Date.now());
  const [now, setNow] = useState(startedAt);
  useEffect(() => {
    if (!running) return;
    const id = window.setInterval(() => setNow(Date.now()), 100);
    return () => window.clearInterval(id);
  }, [running]);
  return finalMs ?? now - startedAt;
}

/**
 * A live run as a vertical lens-detent timeline: one detent per tool call, in Lumen
 * (machine perception), with the model's thinking as the trailing, rotating detent.
 */
export function AgentTrace({ state, onCancel }: { state: RunState; onCancel: () => void }) {
  const { t } = useI18n();
  const live = state.phase === "connecting" || state.phase === "thinking" || state.phase === "working";
  const elapsed = useElapsed(live, live ? null : (state.run?.duration_ms ?? null));
  const step = Math.max(1, state.modelSteps + (state.phase === "thinking" && !state.answering ? 1 : 0));
  const phase =
    state.phase === "thinking" && state.answering
      ? fmt(t.agent.phases.answering, { n: step })
      : fmt(t.agent.phases[state.phase], { n: step });

  return (
    <div className={styles.trace} data-phase={state.phase} data-testid="agent-trace" aria-busy={live || undefined}>
      <div className={styles.traceHead}>
        <p className={styles.phase} data-testid="agent-phase">
          {live ? t.agent.traceLabel : phase}
        </p>
        <p className={`${styles.elapsed} t-mono`} dir="ltr">
          <span className="sr-only">{t.agent.elapsed} </span>
          {seconds(elapsed)}
        </p>
        {live && (
          <Button size="s" variant="ghost" icon="close" onClick={onCancel} data-testid="agent-cancel">
            {t.agent.cancel}
          </Button>
        )}
      </div>
      <ol className={styles.detents} aria-label={t.agent.traceLabel}>
        {state.detents.map((d, i) => (
          <DetentRow key={d.id} d={d} index={i} />
        ))}
        {(state.phase === "connecting" || state.phase === "thinking") && (
          <li className={styles.detent} data-status="thinking" aria-hidden="true">
            <DetentMark status="thinking" />
            <div className={styles.detentBody}>
              <p className={`${styles.detentHead} ${styles.thinking}`}>{phase}</p>
            </div>
          </li>
        )}
      </ol>
    </div>
  );
}
