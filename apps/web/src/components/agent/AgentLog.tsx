"use client";

import { useEffect, useId, useState } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, techPlural } from "@/i18n/format";
import { api } from "@/lib/api/endpoints";
import { errorMessage } from "@/lib/api/errors";
import type { AgentRunDetail } from "@/lib/api/types";
import { Icon } from "@/components/ui/Icon";
import { ArgSummary, DetentMark, useToolLabel } from "./AgentTrace";
import { buildLog, prettyObservation, seconds, summarizeArgs } from "./agentState";
import styles from "./Agent.module.css";

type Load =
  | { status: "idle" | "loading" | "missing" }
  | { status: "ready"; run: AgentRunDetail }
  | { status: "error"; error: unknown };

/**
 * "Show execution log": loads GET /sessions/{id}/agent/runs/{run_id} on first open.
 * When the run id is not known (an older answer), it is found via the run list by
 * `assistant_message_id`.
 */
export function AgentLog({
  sessionId,
  messageId,
  runId,
}: {
  sessionId: string;
  messageId: string;
  runId: string | null;
}) {
  const { t, locale } = useI18n();
  const label = useToolLabel();
  const [open, setOpen] = useState(false);
  const [load, setLoad] = useState<Load>({ status: "idle" });
  const [attempt, setAttempt] = useState(0);
  const panelId = useId();

  useEffect(() => {
    if (!open || load.status === "ready" || load.status === "missing") return;
    const ctrl = new AbortController();
    (async () => {
      setLoad({ status: "loading" });
      try {
        let id = runId;
        if (!id) {
          const runs = await api.listAgentRuns(sessionId, ctrl.signal);
          id = runs.find((r) => r.assistant_message_id === messageId)?.id ?? null;
        }
        if (!id) return setLoad({ status: "missing" });
        const run = await api.getAgentRun(sessionId, id, ctrl.signal);
        setLoad({ status: "ready", run });
      } catch (error) {
        if (!ctrl.signal.aborted) setLoad({ status: "error", error });
      }
    })();
    return () => ctrl.abort();
    // `load` is intentionally not a dependency: it is the effect's own output.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, attempt, sessionId, messageId, runId]);

  const log = load.status === "ready" ? buildLog(load.run.steps) : null;

  return (
    <div className={styles.log}>
      <button
        type="button"
        className={styles.logToggle}
        aria-expanded={open}
        aria-controls={panelId}
        onClick={() => setOpen((o) => !o)}
        data-testid="agent-log-toggle"
      >
        <Icon name="layers" size={14} />
        {open ? t.agent.log.hide : t.agent.log.show}
      </button>
      <div id={panelId} hidden={!open} className={styles.logPanel} data-testid="agent-log">
        {open && load.status === "loading" && (
          <p className={styles.logStatus} role="status">
            {t.agent.log.loading}
          </p>
        )}
        {open && load.status === "missing" && <p className={styles.logStatus}>{t.agent.log.missing}</p>}
        {open && load.status === "error" && (
          <p className={styles.logError} role="alert">
            {t.agent.log.failed} {errorMessage(t, load.error)}{" "}
            <button type="button" className={styles.inlineAction} onClick={() => setAttempt((a) => a + 1)}>
              {t.common.retry}
            </button>
          </p>
        )}
        {open && load.status === "ready" && log && (
          <>
            <h3 className="sr-only">{t.agent.log.title}</h3>
            <dl className={styles.logMeta}>
              <div>
                <dt>{t.agent.log.permissions}</dt>
                <dd>
                  {load.run.permissions
                    .map((p) => (t.agent.log.permission as Record<string, string>)[p] ?? p)
                    .join(" · ")}
                </dd>
              </div>
              <div>
                <dt>{t.agent.log.model}</dt>
                <dd>
                  <bdi dir="ltr" className="t-mono">
                    {[load.run.provider, load.run.model].filter(Boolean).join(" · ")}
                  </bdi>
                </dd>
              </div>
              <div>
                <dt>{t.agent.elapsed}</dt>
                <dd>
                  <bdi dir="ltr" className="t-mono">
                    {seconds(load.run.duration_ms)}
                  </bdi>{" "}
                  · {techPlural(locale, t.agent.toolCount, load.run.tool_call_count)}
                </dd>
              </div>
            </dl>
            <ol className={styles.logTurns}>
              {log.turns.map((turn) => (
                <li key={turn.step} className={styles.logTurn} data-testid="agent-log-step">
                  <h4 className={`${styles.logStep} t-micro`}>{fmt(t.agent.log.step, { n: turn.step })}</h4>
                  {turn.reply?.content && (
                    <p className={styles.logReply} dir="auto">
                      {turn.reply.content}
                    </p>
                  )}
                  {turn.calls.length === 0 && turn.reply && !turn.reply.content && (
                    <p className={styles.logStatus}>{t.agent.log.noTools}</p>
                  )}
                  {turn.calls.length > 0 && (
                    <ol className={styles.logCalls}>
                      {turn.calls.map((c) => {
                        const args = summarizeArgs(c.name, c.args);
                        return (
                          <li key={c.id} className={styles.logCall} data-status={c.status}>
                            <DetentMark status={c.status} />
                            <div className={styles.detentBody}>
                              <p className={styles.detentHead}>
                                <span className={styles.detentLabel}>{label(c.name)}</span>
                                <bdi dir="ltr" className={`${styles.toolId} t-mono`}>
                                  {c.name}
                                </bdi>
                                <span className={styles.detentStatus}>
                                  <span className="sr-only">{t.agent.status[c.status]}</span>
                                  <span className="t-mono" dir="ltr">
                                    {seconds(c.durationMs)}
                                  </span>
                                </span>
                              </p>
                              {args.length > 0 && (
                                <p className={styles.logArgs}>
                                  <span className={styles.logKey}>{t.agent.log.args}</span>
                                  <ArgSummary parts={args} />
                                </p>
                              )}
                              {c.status === "error" ? (
                                <p className={styles.detentError}>
                                  <span className={styles.logKey}>{t.agent.log.error}</span>
                                  <bdi dir="ltr" className="t-mono">
                                    {c.code}
                                  </bdi>{" "}
                                  {c.message && <bdi dir="auto">{c.message}</bdi>}
                                </p>
                              ) : c.observation ? (
                                <div className={styles.logResult}>
                                  <span className={styles.logKey}>{t.agent.log.result}</span>
                                  {c.duplicate && <span className={styles.detentNote}>{t.agent.status.duplicate}</span>}
                                  <pre dir="ltr" tabIndex={0} aria-label={`${t.agent.log.result}: ${label(c.name)}`}>
                                    {prettyObservation(c.observation)}
                                  </pre>
                                </div>
                              ) : null}
                            </div>
                          </li>
                        );
                      })}
                    </ol>
                  )}
                </li>
              ))}
            </ol>
            {log.outcome && (
              <p className={styles.logOutcome} data-type={log.outcome.type}>
                <span className={styles.logKey}>{log.outcome.type === "final" ? t.agent.log.answer : t.agent.log.error}</span>
                {log.outcome.type === "error" && log.outcome.code && (
                  <bdi dir="ltr" className="t-mono">
                    {log.outcome.code}
                  </bdi>
                )}
                {log.outcome.type === "final" && log.outcome.code === "step_limit" && <span>{t.agent.stepLimit}</span>}
              </p>
            )}
          </>
        )}
      </div>
    </div>
  );
}
