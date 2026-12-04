"use client";

import { useEffect, useId, useMemo, useRef, useState, type FormEvent, type KeyboardEvent } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, techDate } from "@/i18n/format";
import { api } from "@/lib/api/endpoints";
import { ApiError, isApiError, type AnyErrorCode } from "@/lib/api/client";
import { errorMessage } from "@/lib/api/errors";
import type { AgentRun, CapabilityMode, Message } from "@/lib/api/types";
import { useNotifier } from "@/components/providers/Notifier";
import { ModeStamp } from "@/components/ui/Stamp";
import { Button } from "@/components/ui/Button";
import { Icon } from "@/components/ui/Icon";
import { Iris } from "@/components/iris/Iris";
import { IrisMarkGlyph } from "@/components/iris/IrisMarkGlyph";
import { AgentControls, type AnswerMode } from "@/components/agent/AgentControls";
import { AgentTrace } from "@/components/agent/AgentTrace";
import { AgentStamp } from "@/components/agent/AgentStamp";
import { AgentLog } from "@/components/agent/AgentLog";
import { isAgentMessage } from "@/components/agent/agentState";
import { useAgentRun } from "@/components/agent/useAgentRun";
import type { Dictionary } from "@/i18n/dictionaries";
import styles from "./Interview.module.css";

interface LocalTurn {
  key: string;
  content: string;
  state: "pending" | "failed";
  kind: AnswerMode;
  error?: unknown;
}

interface Turn {
  key: string;
  question: string;
  questionId: string | null;
  answer: Message | null;
  local?: LocalTurn;
}

function toTurns(messages: Message[], locals: LocalTurn[]): Turn[] {
  const turns: Turn[] = [];
  for (const m of messages) {
    if (m.role === "user") turns.push({ key: m.id, question: m.content, questionId: m.id, answer: null });
    else if (turns.length && !turns[turns.length - 1].answer) turns[turns.length - 1].answer = m;
    else turns.push({ key: m.id, question: "", questionId: null, answer: m });
  }
  for (const l of locals) turns.push({ key: l.key, question: l.content, questionId: null, answer: null, local: l });
  return turns;
}

/** Agent failures carry codes beyond the HTTP error set (empty_answer, cancelled, …). */
function failureText(t: Dictionary, code: string | null | undefined, fallback: unknown): string {
  const own = code ? (t.agent.errors as Record<string, string>)[code] : undefined;
  if (own) return own;
  if (code) return errorMessage(t, new ApiError({ status: 0, code: code as AnyErrorCode, message: code }));
  return errorMessage(t, fallback);
}

export function Interview({
  sessionId,
  messages,
  onExchange,
  maxChars,
  onPendingChange,
  agentMode = "unavailable",
  onAgentBusy,
  onAgentSettled,
}: {
  sessionId: string;
  messages: Message[];
  onExchange: (user: Message, assistant: Message) => void;
  maxChars: number;
  onPendingChange?: (pending: boolean) => void;
  /** capabilities.agent.mode; null while capabilities load. */
  agentMode?: CapabilityMode | null;
  /** True while an agent run is in flight (a real request). */
  onAgentBusy?: (busy: boolean) => void;
  /** After a run: tools may have created analyses, tags or a new title. */
  onAgentSettled?: () => Promise<void> | void;
}) {
  const { t, locale } = useI18n();
  const { announce, notify } = useNotifier();
  const [draft, setDraft] = useState("");
  const [locals, setLocals] = useState<LocalTurn[]>([]);
  const [mode, setMode] = useState<AnswerMode>("ask");
  const [allowWrite, setAllowWrite] = useState(false);
  const [runs, setRuns] = useState<AgentRun[]>([]);
  const [runsVersion, setRunsVersion] = useState(0);
  const [focusAnswer, setFocusAnswer] = useState<string | null>(null);
  const field = useRef<HTMLTextAreaElement>(null);
  const traceRef = useRef<HTMLDivElement>(null);
  const hintId = useId();
  const agent = useAgentRun(sessionId);

  const agentAvailable = agentMode !== null && agentMode !== "unavailable";
  const effectiveMode: AnswerMode = mode === "agent" && agentAvailable ? "agent" : "ask";
  const agentLive = agent.state !== null;
  const pending = locals.some((l) => l.state === "pending") || agentLive;
  const turns = toTurns(messages, locals);
  const tooLong = draft.length > maxChars;

  // Runs give agent answers their stamp (tool count, duration) and their log id.
  const needRuns = messages.some(isAgentMessage) || runsVersion > 0;
  useEffect(() => {
    if (!needRuns) return;
    const ctrl = new AbortController();
    api
      .listAgentRuns(sessionId, ctrl.signal)
      .then(setRuns)
      .catch(() => {
        /* stamps fall back to the message's own provenance */
      });
    return () => ctrl.abort();
  }, [sessionId, needRuns, runsVersion]);
  const byAssistant = useMemo(() => new Map(runs.filter((r) => r.assistant_message_id).map((r) => [r.assistant_message_id!, r])), [runs]);
  const byUser = useMemo(() => new Map(runs.filter((r) => r.user_message_id).map((r) => [r.user_message_id!, r])), [runs]);

  useEffect(() => {
    if (!focusAnswer) return;
    document.getElementById(`answer-${focusAnswer}`)?.focus();
    setFocusAnswer(null);
  }, [focusAnswer, messages]);

  const ask = async (content: string, replaceKey?: string) => {
    const text = content.trim();
    if (!text || text.length > maxChars) return;
    const key = replaceKey ?? `local-${Date.now()}`;
    setLocals((ls) => [...ls.filter((l) => l.key !== key), { key, content: text, state: "pending", kind: "ask" }]);
    onPendingChange?.(true);
    announce(t.interview.pending);
    try {
      const ex = await api.sendMessage(sessionId, text, locale);
      setLocals((ls) => ls.filter((l) => l.key !== key));
      onExchange(ex.user_message, ex.assistant_message);
      announce(
        ex.assistant_message.status === "failed"
          ? t.interview.failed
          : `${t.interview.answerReceived} ${ex.assistant_message.content}`,
      );
    } catch (error) {
      setLocals((ls) => ls.map((l) => (l.key === key ? { ...l, state: "failed", error } : l)));
      announce(`${t.interview.failed} ${errorMessage(t, error)}`);
    } finally {
      onPendingChange?.(false);
    }
  };

  const runAgent = async (content: string, replaceKey?: string) => {
    const task = content.trim();
    if (!task || task.length > maxChars || agentLive) return;
    if (replaceKey) setLocals((ls) => ls.filter((l) => l.key !== replaceKey));
    onPendingChange?.(true);
    onAgentBusy?.(true);
    const { state, error } = await agent.start(task, allowWrite);
    onPendingChange?.(false);
    onAgentBusy?.(false);
    const focusWasInTrace = !!traceRef.current?.contains(document.activeElement) || document.activeElement === document.body;
    agent.clear();

    if (state.userMessage && state.assistantMessage) {
      // final or error: both messages are stored; the answer joins the interview.
      onExchange(state.userMessage, state.assistantMessage);
      const run = state.run;
      if (run) setRuns((rs) => [run, ...rs.filter((r) => r.id !== run.id)]);
      if (focusWasInTrace) setFocusAnswer(state.assistantMessage.id);
      await onAgentSettled?.();
    } else if (state.userMessage) {
      // Started but no terminal event (cancelled or dropped): the task is stored, unanswered.
      if (state.phase === "failed") notify(`${t.agent.failed} ${errorMessage(t, error)}`, "danger");
      if (focusWasInTrace) field.current?.focus();
      setRunsVersion((v) => v + 1);
      await onAgentSettled?.();
    } else {
      // Refused before the stream started (503, 429, 404, network) or cancelled while connecting.
      const key = replaceKey ?? `agent-${Date.now()}`;
      setLocals((ls) => [...ls, { key, content: task, state: "failed", kind: "agent", error }]);
      if (focusWasInTrace) field.current?.focus();
    }
  };

  const submit = (e?: FormEvent) => {
    e?.preventDefault();
    if (pending || !draft.trim() || tooLong) return;
    const content = draft;
    setDraft("");
    void (effectiveMode === "agent" ? runAgent(content) : ask(content));
  };

  const onKeyDown = (e: KeyboardEvent<HTMLTextAreaElement>) => {
    if (e.key === "Enter" && !e.shiftKey && !e.nativeEvent.isComposing) {
      e.preventDefault();
      submit();
    }
  };

  const retry = (turn: Turn, kind: AnswerMode) =>
    void (kind === "agent" && agentAvailable ? runAgent(turn.question, turn.local?.key) : ask(turn.question, turn.local?.key));

  let q = 0;
  const live = agent.state;
  return (
    <section className={styles.interview} aria-labelledby="interview-title" data-testid="interview">
      <header className={styles.head}>
        <h2 id="interview-title" className="t-display-m">
          {t.interview.title}
        </h2>
        <p className={`${styles.lede} t-small`}>{t.interview.lede}</p>
      </header>

      {turns.length === 0 && !live ? (
        <p className={`${styles.empty} t-small`}>{t.interview.empty}</p>
      ) : (
        <ol className={styles.thread}>
          {turns.map((turn) => {
            if (turn.question) q += 1;
            const a = turn.answer;
            const agentAnswer = isAgentMessage(a);
            const run = a ? (byAssistant.get(a.id) ?? null) : turn.questionId ? (byUser.get(turn.questionId) ?? null) : null;
            const failed = a?.status === "failed" || turn.local?.state === "failed";
            const kind: AnswerMode = turn.local?.kind ?? (agentAnswer || run ? "agent" : "ask");
            const err = a?.error ? new ApiError({ status: 0, code: a.error.code, message: a.error.message }) : turn.local?.error;
            const unanswered = !a && !turn.local;
            const cancelled = unanswered && run?.status === "failed";
            return (
              <li key={turn.key} className={styles.turn} data-testid="turn" data-agent={kind === "agent" || undefined}>
                {turn.question && (
                  <p className={styles.q}>
                    <span className={`${styles.qIndex} t-mono`} dir="ltr">
                      Q{q}
                    </span>
                    <span className={styles.qText} dir="auto">
                      {turn.question}
                    </span>
                  </p>
                )}
                <div
                  className={styles.a}
                  data-state={turn.local?.state ?? (failed ? "failed" : unanswered ? "empty" : "done")}
                  id={a ? `answer-${a.id}` : undefined}
                  tabIndex={a ? -1 : undefined}
                >
                  <span className={styles.glyph}>
                    {turn.local?.state === "pending" ? <Iris state="analysing" size={16} /> : <IrisMarkGlyph size={16} />}
                  </span>
                  <div className={styles.aBody}>
                    <span className="sr-only">{t.interview.answerBy}: </span>
                    {turn.local?.state === "pending" ? (
                      <p className={styles.pending}>{t.interview.pending}</p>
                    ) : failed ? (
                      <div className={styles.failed} role="alert">
                        <p>
                          <Icon name="warn" />{" "}
                          {kind === "agent"
                            ? `${t.agent.failed} ${failureText(t, a?.error?.code ?? (isApiError(err) ? err.code : null), err)}`
                            : `${t.interview.failed} ${errorMessage(t, err)}`}
                        </p>
                        <Button size="s" variant="quiet" icon="retry" disabled={pending} onClick={() => retry(turn, kind)}>
                          {kind === "agent" ? t.agent.retry : t.interview.retry}
                        </Button>
                      </div>
                    ) : a ? (
                      <>
                        <p className={styles.answer} dir="auto">
                          {a.content}
                        </p>
                        {agentAnswer ? (
                          <>
                            {run?.status === "step_limit" && <p className={styles.note}>{t.agent.stepLimit}</p>}
                            <AgentStamp message={a} run={run} />
                          </>
                        ) : (
                          <p className={styles.prov}>
                            <span className="t-mono t-micro" dir="ltr">
                              {[a.provider?.provider, a.provider?.model, a.provider?.mode.toUpperCase(), techDate(a.created_at)]
                                .filter(Boolean)
                                .join(" · ")}
                            </span>
                            {a.provider && <ModeStamp mode={a.provider.mode} />}
                          </p>
                        )}
                      </>
                    ) : cancelled ? (
                      <div className={styles.failed} data-tone="muted">
                        <p>{run?.error?.code === "cancelled" ? t.agent.cancelledNote : t.agent.failed}</p>
                        {agentAvailable && (
                          <Button size="s" variant="quiet" icon="retry" disabled={pending} onClick={() => retry(turn, "agent")}>
                            {t.agent.retry}
                          </Button>
                        )}
                      </div>
                    ) : (
                      <p className={styles.pending}>{t.interview.noAnswer}</p>
                    )}
                    {a && kind === "agent" && agentAnswer && <AgentLog sessionId={sessionId} messageId={a.id} runId={run?.id ?? null} />}
                  </div>
                </div>
              </li>
            );
          })}
          {live && (
            <li className={styles.turn} data-testid="turn" data-agent="true" data-live="true">
              <p className={styles.q}>
                <span className={`${styles.qIndex} t-mono`} dir="ltr">
                  Q{q + 1}
                </span>
                <span className={styles.qText} dir="auto">
                  {live.task}
                </span>
              </p>
              <div className={styles.a} data-state="pending">
                <span className={styles.glyph}>
                  <Iris state="analysing" size={16} />
                </span>
                <div className={styles.aBody} ref={traceRef}>
                  <AgentTrace state={live} onCancel={agent.cancel} />
                </div>
              </div>
            </li>
          )}
        </ol>
      )}

      {/* Mode controls sit above the sticky composer so the pinned part stays one field tall on phones. */}
      <div className={styles.tools}>
        <AgentControls
          mode={effectiveMode}
          onMode={setMode}
          allowWrite={allowWrite}
          onAllowWrite={setAllowWrite}
          agentMode={agentMode}
          disabled={pending}
        />
      </div>
      <form className={styles.composer} onSubmit={submit} data-mode={effectiveMode}>
        <label htmlFor="interview-field" className="sr-only">
          {effectiveMode === "agent" ? t.agent.placeholder : t.interview.label}
        </label>
        <span className={`${styles.nextQ} t-mono`} aria-hidden="true" dir="ltr">
          Q{q + (live ? 2 : 1)}
        </span>
        <textarea
          id="interview-field"
          ref={field}
          className={styles.field}
          dir="auto"
          rows={1}
          value={draft}
          placeholder={effectiveMode === "agent" ? t.agent.placeholder : t.interview.placeholder}
          aria-describedby={hintId}
          aria-invalid={tooLong || undefined}
          onChange={(e) => setDraft(e.target.value)}
          onKeyDown={onKeyDown}
        />
        <div className={styles.row}>
          <p id={hintId} className={`${styles.hint} t-micro`} data-over={tooLong || undefined}>
            {tooLong ? fmt(t.interview.tooLong, { max: maxChars }) : effectiveMode === "agent" ? t.agent.hint : t.interview.hint}
          </p>
          {draft.length > maxChars * 0.8 && (
            <span className={`${styles.count} t-mono t-micro`} data-over={tooLong || undefined} dir="ltr">
              {draft.length}/{maxChars}
            </span>
          )}
          <Button
            type="submit"
            variant="primary"
            iconEnd="arrow"
            disabled={pending || !draft.trim() || tooLong}
            busy={pending}
            data-testid="interview-submit"
          >
            {effectiveMode === "agent"
              ? agentLive
                ? t.agent.sending
                : t.agent.send
              : pending
                ? t.interview.sending
                : t.interview.send}
          </Button>
        </div>
      </form>
    </section>
  );
}
