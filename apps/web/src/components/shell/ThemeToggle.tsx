"use client";

import { useI18n } from "@/i18n/I18nProvider";
import { usePrefs } from "@/lib/prefs";
import styles from "./Tools.module.css";

export function ThemeToggle() {
  const { t } = useI18n();
  const [prefs, setPrefs] = usePrefs();
  const toPaper = prefs.theme === "obsidian";
  return (
    <button
      type="button"
      className={styles.tool}
      aria-label={toPaper ? t.shell.themeToPaper : t.shell.themeToObsidian}
      title={toPaper ? t.shell.themeShortPaper : t.shell.themeShortObsidian}
      onClick={() => setPrefs({ theme: toPaper ? "paper" : "obsidian" })}
    >
      <svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" className={styles.themeGlyph}>
        <circle cx="8" cy="8" r="5.5" fill="none" stroke="currentColor" strokeWidth="1.25" />
        <path d="M8 2.5a5.5 5.5 0 010 11z" fill="currentColor" />
      </svg>
    </button>
  );
}
