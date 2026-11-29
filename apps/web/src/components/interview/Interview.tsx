"use client";

import { useId, useRef, useState, type FormEvent, type KeyboardEvent } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, techDate } from "@/i18n/format";
import { api } from "@/lib/api/endpoints";
import { ApiError } from "@/lib/api/client";
import { errorMessage } from "@/lib/api/errors";
import type { Message } from "@/lib/api/types";
import { useNotifier } from "@/components/providers/Notifier";
import { ModeStamp } from "@/components/ui/Stamp";
import { Button } from "@/components/ui/Button";
import { Icon } from "@/components/ui/Icon";
import { Iris } from "@/components/iris/Iris";
import { IrisMarkGlyph } from "@/components/iris/IrisMarkGlyph";
import styles from "./Interview.module.css";

interface LocalTurn {
  key: string;
  content: string;
  state: "pending" | "failed";
  error?: unknown;
}

interface Turn {
  key: string;
  question: string;
  answer: Message | null;
  local?: LocalTurn;
}

function toTurns(messages: Message[], locals: LocalTurn[]): Turn[] {
  const turns: Turn[] = [];
  for (const m of messages) {
    if (m.role === "user") turns.push({ key: m.id, question: m.content, answer: null });
    else if (turns.length && !turns[turns.length - 1].answer) turns[turns.length - 1].answer = m;
    else turns.push({ key: m.id, question: "", answer: m });
  }
  for (const l of locals) turns.push({ key: l.key, question: l.content, answer: null, local: l });
  return turns;
}

export function Interview({
  sessionId,
  messages,
  onExchange,
  maxChars,
  onPendingChange,
}: {
  sessionId: string;
  messages: Message[];
  onExchange: (user: Message, assistant: Message) => void;
  maxChars: number;
  onPendingChange?: (pending: boolean) => void;
}) {
  const { t, locale } = useI18n();
  const { announce } = useNotifier();
  const [draft, setDraft] = useState("");
  const [locals, setLocals] = useState<LocalTurn[]>([]);
  const field = useRef<HTMLTextAreaElement>(null);
  const hintId = useId();
  const pending = locals.some((l) => l.state === "pending");
  const turns = toTurns(messages, locals);
  const tooLong = draft.length > maxChars;

  const ask = async (content: string, replaceKey?: string) => {
    const text = content.trim();
    if (!text || text.length > maxChars) return;
    const key = replaceKey ?? `local-${Date.now()}`;
    setLocals((ls) => [...ls.filter((l) => l.key !== key), { key, content: text, state: "pending" }]);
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

  const submit = (e?: FormEvent) => {
    e?.preventDefault();
    if (pending || !draft.trim() || tooLong) return;
    const content = draft;
    setDraft("");
    void ask(content);
  };

  const onKeyDown = (e: KeyboardEvent<HTMLTextAreaElement>) => {
    if (e.key === "Enter" && !e.shiftKey && !e.nativeEvent.isComposing) {
      e.preventDefault();
      submit();
    }
  };

  let q = 0;
  return (
    <section className={styles.interview} aria-labelledby="interview-title" data-testid="interview">
      <header className={styles.head}>
        <h2 id="interview-title" className="t-display-m">
          {t.interview.title}
        </h2>
        <p className={`${styles.lede} t-small`}>{t.interview.lede}</p>
      </header>

      {turns.length === 0 ? (
        <p className={`${styles.empty} t-small`}>{t.interview.empty}</p>
      ) : (
        <ol className={styles.thread}>
          {turns.map((turn) => {
            if (turn.question) q += 1;
            const a = turn.answer;
            const failed = a?.status === "failed" || turn.local?.state === "failed";
            const err = a?.error
              ? new ApiError({ status: 0, code: a.error.code, message: a.error.message })
              : turn.local?.error;
            return (
              <li key={turn.key} className={styles.turn} data-testid="turn">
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
                <div className={styles.a} data-state={turn.local?.state ?? (failed ? "failed" : "done")}>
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
                          <Icon name="warn" /> {t.interview.failed} {errorMessage(t, err)}
                        </p>
                        <Button
                          size="s"
                          variant="quiet"
                          icon="retry"
                          disabled={pending}
                          onClick={() => void ask(turn.question, turn.local?.key)}
                        >
                          {t.interview.retry}
                        </Button>
                      </div>
                    ) : a ? (
                      <>
                        <p className={styles.answer} dir="auto">
                          {a.content}
                        </p>
                        <p className={styles.prov}>
                          <span className="t-mono t-micro" dir="ltr">
                            {[a.provider?.provider, a.provider?.model, a.provider?.mode.toUpperCase(), techDate(a.created_at)]
                              .filter(Boolean)
                              .join(" · ")}
                          </span>
                          {a.provider && <ModeStamp mode={a.provider.mode} />}
                        </p>
                      </>
                    ) : null}
                  </div>
                </div>
              </li>
            );
          })}
        </ol>
      )}

      <form className={styles.composer} onSubmit={submit}>
        <label htmlFor="interview-field" className="sr-only">
          {t.interview.label}
        </label>
        <span className={`${styles.nextQ} t-mono`} aria-hidden="true" dir="ltr">
          Q{q + 1}
        </span>
        <textarea
          id="interview-field"
          ref={field}
          className={styles.field}
          dir="auto"
          rows={1}
          value={draft}
          placeholder={t.interview.placeholder}
          aria-describedby={hintId}
          aria-invalid={tooLong || undefined}
          onChange={(e) => setDraft(e.target.value)}
          onKeyDown={onKeyDown}
        />
        <div className={styles.row}>
          <p id={hintId} className={`${styles.hint} t-micro`}>
            {tooLong ? fmt(t.interview.tooLong, { max: maxChars }) : t.interview.hint}
          </p>
          {draft.length > maxChars * 0.8 && (
            <span className={`${styles.count} t-mono t-micro`} data-over={tooLong || undefined} dir="ltr">
              {draft.length}/{maxChars}
            </span>
          )}
          <Button type="submit" variant="primary" iconEnd="arrow" disabled={pending || !draft.trim() || tooLong} busy={pending}>
            {pending ? t.interview.sending : t.interview.send}
          </Button>
        </div>
      </form>
    </section>
  );
}
