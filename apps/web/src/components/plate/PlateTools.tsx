"use client";

import { useEffect, useId, useRef, useState } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt } from "@/i18n/format";
import type { Analysis, ExportFormat } from "@/lib/api/types";
import { api } from "@/lib/api/endpoints";
import { errorMessage } from "@/lib/api/errors";
import { downloadBlob } from "@/lib/download";
import { plateText } from "@/lib/regions";
import { usePrefs } from "@/lib/prefs";
import { useSpeech } from "@/lib/hooks/useSpeech";
import { useNotifier } from "@/components/providers/Notifier";
import { Button } from "@/components/ui/Button";
import styles from "./PlateTools.module.css";

const FORMATS: ExportFormat[] = ["txt", "md", "json"];

export function PlateTools({ analysis, sessionId }: { analysis: Analysis; sessionId: string }) {
  const { t } = useI18n();
  const { notify, announce } = useNotifier();
  const [prefs] = usePrefs();
  const speech = useSpeech(prefs.speechRate, prefs.voiceURI);
  const [exportOpen, setExportOpen] = useState(false);
  const [exporting, setExporting] = useState<ExportFormat | null>(null);
  const [speechNote, setSpeechNote] = useState<string | null>(null);
  const menuId = useId();
  const wrap = useRef<HTMLDivElement>(null);
  const text = plateText(analysis);

  useEffect(() => {
    if (!exportOpen) return;
    const onDown = (e: PointerEvent) => {
      if (wrap.current && !wrap.current.contains(e.target as Node)) setExportOpen(false);
    };
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") setExportOpen(false);
    };
    document.addEventListener("pointerdown", onDown);
    document.addEventListener("keydown", onKey);
    return () => {
      document.removeEventListener("pointerdown", onDown);
      document.removeEventListener("keydown", onKey);
    };
  }, [exportOpen]);

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(text);
      notify(t.plate.copied, "success");
    } catch {
      notify(t.plate.copyFailed, "danger");
    }
  };

  const doExport = async (format: ExportFormat) => {
    setExporting(format);
    try {
      const { blob, filename } = await api.exportSession(sessionId, format, analysis.id);
      downloadBlob(blob, filename);
      notify(t.plate.exported, "success");
      setExportOpen(false);
    } catch (e) {
      notify(`${t.plate.exportFailed} ${errorMessage(t, e)}`, "danger");
    } finally {
      setExporting(null);
    }
  };

  const speak = () => {
    setSpeechNote(null);
    if (!speech.supported) {
      setSpeechNote(t.plate.noSpeech);
      return;
    }
    const ok = speech.speak(text, analysis.language);
    if (ok) announce(t.plate.speaking);
    else {
      setSpeechNote(fmt(t.plate.noVoice, { lang: t.plate.langNames[analysis.language] }));
    }
  };

  return (
    <div className={styles.tools} role="group" aria-label={t.plate.tools}>
      <Button size="s" variant="ghost" icon="copy" onClick={copy} disabled={!text}>
        {t.plate.copy}
      </Button>
      <div className={styles.menuWrap} ref={wrap}>
        <Button
          size="s"
          variant="ghost"
          icon="download"
          aria-expanded={exportOpen}
          aria-controls={menuId}
          onClick={() => setExportOpen((o) => !o)}
        >
          {t.plate.export}
        </Button>
        {exportOpen && (
          <ul id={menuId} className={styles.menu}>
            {FORMATS.map((f) => (
              <li key={f}>
                <button
                  type="button"
                  className={styles.menuItem}
                  onClick={() => void doExport(f)}
                  aria-busy={exporting === f || undefined}
                  disabled={exporting !== null}
                  aria-label={fmt(t.plate.exportAs, { fmt: f.toUpperCase() })}
                >
                  <span className="t-mono">.{f}</span>
                </button>
              </li>
            ))}
          </ul>
        )}
      </div>
      {speech.status === "idle" ? (
        <Button size="s" variant="ghost" icon="speaker" onClick={speak} disabled={!text}>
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
      {speechNote && (
        <p className={`${styles.note} t-small`} role="status">
          {speechNote}
        </p>
      )}
    </div>
  );
}
