import type { Mode } from "@/lib/api/types";
import { useI18n } from "@/i18n/I18nProvider";
import styles from "./Stamp.module.css";

/** BASIC / DEMO stamps are part of the design, not footnotes. Live shows no stamp. */
export function ModeStamp({ mode, className }: { mode: Mode; className?: string }) {
  const { t } = useI18n();
  if (mode === "live") return null;
  const label = mode === "basic" ? t.plate.stampBasic : t.plate.stampDemo;
  return (
    <span className={[styles.stamp, className].filter(Boolean).join(" ")} data-mode={mode} data-testid={`stamp-${mode}`}>
      <span className={styles.inner}>{label}</span>
    </span>
  );
}
