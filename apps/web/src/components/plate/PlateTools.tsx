"use client";

import { useEffect, useId, useRef, useState } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt } from "@/i18n/format";
import type { Analysis, ExportFormat } from "@/lib/api/types";
import { api } from "@/lib/api/endpoints";
import { errorMessage } from "@/lib/api/errors";
import { downloadBlob } from "@/lib/download";
import { useNotifier } from "@/components/providers/Notifier";
import { Button } from "@/components/ui/Button";
import styles from "./PlateTools.module.css";

const FORMATS: ExportFormat[] = ["txt", "md", "json"];

export function PlateTools({ analysis, sessionId }: { analysis: Analysis; sessionId: string }) {
  const { t } = useI18n();
  const { notify } = useNotifier();
  const [exportOpen, setExportOpen] = useState(false);
  const [exporting, setExporting] = useState<ExportFormat | null>(null);
  const menuId = useId();
  const wrap = useRef<HTMLDivElement>(null);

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

  return (
    <div className={styles.tools} role="group" aria-label={t.plate.tools}>
      <div className={styles.menuWrap} ref={wrap}>
        <Button
          size="s"
          variant="quiet"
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
    </div>
  );
}
