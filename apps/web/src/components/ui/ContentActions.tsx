"use client";

import { useState } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt } from "@/i18n/format";
import type { Language } from "@/lib/api/types";
import { usePrefs } from "@/lib/prefs";
import { useSpeech } from "@/lib/hooks/useSpeech";
import { useNotifier } from "@/components/providers/Notifier";
import { Button } from "./Button";
import styles from "./ContentActions.module.css";

/**
 * Copy and read-aloud for one piece of content, placed next to it. `label` names the
 * content for assistive tech ("Copy summary", "Read the answer aloud").
 */
export function ContentActions({
  text,
  lang,
  label,
  compact,
  testId,
}: {
  text: string;
  lang: Language;
  label: string;
  compact?: boolean;
  testId?: string;
}) {
  const { t } = useI18n();
  const { notify, announce } = useNotifier();
  const [prefs] = usePrefs();
  const speech = useSpeech(prefs.speechRate ?? 1, prefs.voiceURI ?? null);
  const [note, setNote] = useState<string | null>(null);

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(text);
      notify(t.plate.copied, "success");
    } catch {
      notify(t.plate.copyFailed, "danger");
    }
  };

  const speak = () => {
    setNote(null);
    if (!speech.supported) return setNote(t.plate.noSpeech);
    if (speech.speak(text, lang)) announce(t.plate.speaking);
    else setNote(fmt(t.plate.noVoice, { lang: t.plate.langNames[lang] }));
  };

  return (
    <div className={styles.actions} role="group" aria-label={label} data-compact={compact || undefined} data-testid={testId}>
      <Button size="s" variant="ghost" icon="copy" onClick={copy} disabled={!text} aria-label={fmt(t.content.copyWhat, { what: label })}>
        {t.plate.copy}
      </Button>
      {speech.status === "idle" ? (
        <Button size="s" variant="ghost" icon="speaker" onClick={speak} disabled={!text} aria-label={fmt(t.content.speakWhat, { what: label })}>
          {t.plate.speak}
        </Button>
      ) : (
        <>
          {speech.status === "speaking" ? (
            <Button size="s" variant="ghost" icon="pause" onClick={speech.pause}>
              {t.plate.pause}
            </Button>
          ) : (
            <Button size="s" variant="ghost" icon="play" onClick={speech.resume}>
              {t.plate.resume}
            </Button>
          )}
          <Button size="s" variant="ghost" icon="stop" onClick={speech.stop}>
            {t.plate.stop}
          </Button>
        </>
      )}
      {note && (
        <p className={styles.note} role="status">
          {note}
        </p>
      )}
    </div>
  );
}
