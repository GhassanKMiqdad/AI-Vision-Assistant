"use client";

import { useI18n } from "@/i18n/I18nProvider";
import { Iris } from "@/components/iris/Iris";
import { Button } from "@/components/ui/Button";
import styles from "./status.module.css";

export default function ErrorBoundary({ reset }: { error: Error & { digest?: string }; reset: () => void }) {
  const { t } = useI18n();
  return (
    <main id="main" className={styles.page} role="alert">
      <Iris state="error" size={120} detailed />
      <h1 className="t-display-l">{t.fatal.title}</h1>
      <p className="c-secondary">{t.fatal.lede}</p>
      <Button variant="quiet" icon="retry" onClick={reset}>
        {t.fatal.retry}
      </Button>
    </main>
  );
}
