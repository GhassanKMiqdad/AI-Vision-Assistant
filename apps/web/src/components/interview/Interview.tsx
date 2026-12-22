"use client";

import { useEffect, useId, useMemo, useRef, useState, type FormEvent, type KeyboardEvent } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, pad2, techDate } from "@/i18n/format";
import { api } from "@/lib/api/endpoints";
import { ApiError, isApiError, type AnyErrorCode } from "@/lib/api/client";
import { errorMessage } from "@/lib/api/errors";
import type { AgentRun, Analysis, CapabilityMode, Language, Message } from "@/lib/api/types";
import { readDraft, writeDraft } from "@/lib/drafts";
import { ContentActions } from "@/components/ui/ContentActions";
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

/** Voice selection only: the answer's script decides which installed voice can read it. */
function scriptLang(text: string, fallback: Language): Language {
  if (/[\u0600-\u06FF]/.test(text)) return "ar";
  if (/[A-Za-z]/.test(text)) return "en";
  return fallback;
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
  analyses = [],
  onShowPlate,
  onExchange,
  maxChars,
  onPendingChange,
  agentMode = "unavailable",
  onAgentBusy,
  onAgentSettled,
}: {
  sessionId: string;
  messages: Message[];
  /** For the grounding link: the analysis an answer was based on, when the server recorded it. */
  analyses?: Analysis[];
  onShowPlate?: (analysisId: string) => void;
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
  const [draft, setDraftState] = useState(() => (typeof window === "undefined" ? "" : readDraft(sessionId)));
  const setDraft = (v: string) => {
    setDraftState(v);
    writeDraft(sessionId, v);
  };
  const [answerLang, setAnswerLang] = useState<Language>(locale);
  const langId = useId();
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
      const ex = await api.sendMessage(sessionId, text, answerLang);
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
    const { state, error } = await agent.start(task, allowWrite, answerLang);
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
                        {(() => {
                          const gid = a.grounding_analysis_id;
                          const gi = gid ? analyses.findIndex((x) => x.id === gid) : -1;
                          if (!gid) return null;
                          return gi >= 0 && onShowPlate ? (
                            <button type="button" className={styles.grounding} onClick={() => onShowPlate(gid)} data-testid="grounding-link">
                              <Icon name="file" size={14} />
                              {fmt(t.interview.groundedIn, { plate: `PL. ${pad2(gi + 1)}`, kind: t.session.actions[analyses[gi].kind] })}
                            </button>
                          ) : (
                            <p className={styles.groundingMissing}>{t.interview.groundedMissing}</p>
                          );
                        })()}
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
                    {a && !failed && a.content && (
                      <ContentActions
                        text={a.content}
                        lang={scriptLang(a.content, locale)}
                        label={fmt(t.interview.answerN, { n: q })}
                        testId="answer-actions"
                      />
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
        <div className={styles.langRow}>
          <label htmlFor={langId} className={styles.langLabel}>
            {t.interview.answerLanguage}
          </label>
          <select
            id={langId}
            className={styles.langSelect}
            value={answerLang}
            onChange={(e) => setAnswerLang(e.target.value as Language)}
            disabled={pending}
            data-testid="answer-language"
          >
            <option value="ar" lang="ar">
              العربية
            </option>
            <option value="en" lang="en">
              English
            </option>
          </select>
        </div>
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
        <div className={styles.fieldWrap} data-invalid={tooLong || undefined}>
          <textarea
            id="interview-field"
            ref={field}
            className={styles.field}
            // `auto` resolves an empty field to LTR; the placeholder follows the interface instead.
            dir={draft ? "auto" : undefined}
            rows={1}
            value={draft}
            placeholder={effectiveMode === "agent" ? t.agent.placeholder : t.interview.placeholder}
            aria-describedby={hintId}
            aria-invalid={tooLong || undefined}
            onChange={(e) => setDraft(e.target.value)}
            onKeyDown={onKeyDown}
            enterKeyHint="send"
          />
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
        <div className={styles.row}>
          <p id={hintId} className={styles.hint} data-over={tooLong || undefined}>
            {tooLong ? fmt(t.interview.tooLong, { max: maxChars }) : effectiveMode === "agent" ? t.agent.hint : t.interview.hint}
          </p>
          {draft.length > maxChars * 0.8 && (
            <span className={`${styles.count} t-mono`} data-over={tooLong || undefined} dir="ltr">
              {draft.length}/{maxChars}
            </span>
          )}
        </div>
      </form>
    </section>
  );
}
