"use client";

import { useId } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import type { CapabilityMode } from "@/lib/api/types";
import { Icon } from "@/components/ui/Icon";
import styles from "./Agent.module.css";

export type AnswerMode = "ask" | "agent";

const ENV = /(AVA_AGENT_PROVIDER=\w+)/;

/** Ask vs Agent switch and, for the agent, the write permission. Lives in the composer. */
export function AgentControls({
  mode,
  onMode,
  allowWrite,
  onAllowWrite,
  agentMode,
  disabled,
}: {
  mode: AnswerMode;
  onMode: (m: AnswerMode) => void;
  allowWrite: boolean;
  onAllowWrite: (v: boolean) => void;
  /** capabilities.agent.mode; null while capabilities load. */
  agentMode: CapabilityMode | null;
  disabled?: boolean;
}) {
  const { t } = useI18n();
  const name = useId();
  const noteId = useId();
  const writeNoteId = useId();
  const available = agentMode !== null && agentMode !== "unavailable";

  return (
    <>
      <div className={styles.controls}>
        <fieldset className={styles.modes} data-testid="answer-mode" disabled={disabled}>
          <legend>{t.agent.modeLabel}</legend>
          <label className={styles.mode} data-mode="ask">
            <input type="radio" name={name} value="ask" checked={mode === "ask"} onChange={() => onMode("ask")} data-testid="mode-ask" />
            <span className={styles.modeTick} aria-hidden="true" />
            <span className={styles.modeName}>{t.agent.ask}</span>
            <span className={styles.modeHint}>{t.agent.askHint}</span>
          </label>
          <label className={styles.mode} data-mode="agent">
            <input
              type="radio"
              name={name}
              value="agent"
              checked={mode === "agent"}
              disabled={!available}
              aria-describedby={!available ? noteId : undefined}
              onChange={() => onMode("agent")}
              data-testid="mode-agent"
            />
            <span className={styles.modeTick} aria-hidden="true" />
            <span className={styles.modeName}>{t.agent.agent}</span>
            <span className={styles.modeHint}>{t.agent.agentHint}</span>
          </label>
        </fieldset>
        {mode === "agent" && available && (
          <label className={styles.write}>
            <input
              type="checkbox"
              role="switch"
              checked={allowWrite}
              disabled={disabled}
              aria-describedby={writeNoteId}
              onChange={(e) => onAllowWrite(e.target.checked)}
              data-testid="allow-write"
            />
            <span className={styles.switch} aria-hidden="true" />
            <span className={styles.writeLabel}>{t.agent.allowWrite}</span>
          </label>
        )}
      </div>
      {!available ? (
        <p id={noteId} className={styles.controlNote} data-tone="off" data-testid="agent-unavailable">
          <Icon name="warn" size={14} />
          <span>
            {agentMode === null
              ? t.agent.checking
              : t.agent.unavailable.split(ENV).map((part, i) =>
                  ENV.test(part) ? (
                    <code key={i} dir="ltr" className={`${styles.envVar} t-mono`}>
                      {part}
                    </code>
                  ) : (
                    part
                  ),
                )}
          </span>
        </p>
      ) : mode === "agent" ? (
        <p id={writeNoteId} className={styles.controlNote} data-tone={allowWrite ? "write" : undefined}>
          {allowWrite ? t.agent.allowWriteOn : t.agent.allowWriteOff}
        </p>
      ) : null}
    </>
  );
}
