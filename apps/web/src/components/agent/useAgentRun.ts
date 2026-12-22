"use client";

import type { Language } from "@/lib/api/types";
import { useCallback, useEffect, useReducer, useRef } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, techPlural } from "@/i18n/format";
import { streamAgentRun } from "@/lib/api/agent";
import { isApiError } from "@/lib/api/client";
import { useNotifier } from "@/components/providers/Notifier";
import { initialRun, isKnownTool, runReducer, type RunAction, type RunState } from "./agentState";

type Action = RunAction | { type: "reset"; state: RunState | null };

function reducer(s: RunState | null, a: Action): RunState | null {
  if (a.type === "reset") return a.state;
  return s ? runReducer(s, a) : s;
}

/** Polite announcements no more often than this; the terminal one is never throttled. */
const ANNOUNCE_GAP_MS = 1500;

export interface AgentOutcome {
  state: RunState;
  /** The thrown error when the stream failed outside a terminal event. */
  error: unknown;
}

/**
 * Runs one agent task at a time: streams events into `runReducer`, exposes the live
 * state for the trace, announces progress (throttled) and supports cancel.
 */
export function useAgentRun(sessionId: string) {
  const { t, locale } = useI18n();
  const { announce } = useNotifier();
  const [state, dispatch] = useReducer(reducer, null);
  const ctrl = useRef<AbortController | null>(null);
  const last = useRef(0);
  const queued = useRef<number | undefined>(undefined);

  const say = useCallback(
    (message: string, urgent = false) => {
      window.clearTimeout(queued.current);
      const wait = urgent ? 0 : last.current + ANNOUNCE_GAP_MS - Date.now();
      if (wait <= 0) {
        last.current = Date.now();
        announce(message);
      } else {
        // Keep only the latest pending progress line.
        queued.current = window.setTimeout(() => {
          last.current = Date.now();
          announce(message);
        }, wait);
      }
    },
    [announce],
  );

  useEffect(
    () => () => {
      window.clearTimeout(queued.current);
      ctrl.current?.abort();
    },
    [],
  );

  const toolName = useCallback(
    (name: string) => (isKnownTool(name) ? t.agent.tools[name] : t.agent.tools.unknown),
    [t],
  );

  const start = useCallback(
    async (task: string, allowWrite: boolean, language?: Language): Promise<AgentOutcome> => {
      ctrl.current?.abort();
      const controller = new AbortController();
      ctrl.current = controller;
      let local = initialRun(task, allowWrite);
      dispatch({ type: "reset", state: local });
      const apply = (a: RunAction) => {
        local = runReducer(local, a);
        dispatch(a);
      };
      let error: unknown = null;
      try {
        for await (const event of streamAgentRun(
          sessionId,
          { task, language: language ?? locale, allow_write: allowWrite },
          { signal: controller.signal },
        )) {
          apply({ type: "event", event });
          if (event.event === "run_started") say(t.agent.announce.started);
          else if (event.event === "tool_call")
            say(fmt(t.agent.announce.tool, { n: event.data.step, tool: toolName(event.data.name) }));
          else if (event.event === "tool_error") say(fmt(t.agent.announce.toolFailed, { tool: toolName(event.data.name) }));
          else if (event.event === "final") {
            const count = techPlural(locale, t.agent.toolCount, event.data.run.tool_call_count);
            const answer = event.data.assistant_message?.content ?? "";
            say(`${fmt(t.agent.announce.finished, { count })} ${answer}`, true);
          } else if (event.event === "error") say(t.agent.announce.failed, true);
        }
      } catch (e) {
        error = e;
        if (controller.signal.aborted || (isApiError(e) && e.code === "aborted")) {
          apply({ type: "cancel" });
          say(t.agent.announce.cancelled, true);
        } else {
          apply({
            type: "fail",
            code: isApiError(e) ? e.code : "unknown",
            message: e instanceof Error ? e.message : String(e),
          });
          say(t.agent.announce.failed, true);
        }
      } finally {
        if (ctrl.current === controller) ctrl.current = null;
      }
      return { state: local, error };
    },
    [sessionId, locale, say, t, toolName],
  );

  const cancel = useCallback(() => ctrl.current?.abort(), []);
  const clear = useCallback(() => dispatch({ type: "reset", state: null }), []);

  return { state, start, cancel, clear };
}
