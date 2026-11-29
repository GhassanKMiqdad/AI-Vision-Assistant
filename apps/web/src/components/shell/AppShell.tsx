"use client";

import type { ReactNode } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { InstrumentBar } from "./InstrumentBar";
import { CapabilityNotice } from "./CapabilityNotice";
import { RequireAuth } from "./RequireAuth";
import { IrisStateProvider } from "./IrisStateContext";
import styles from "./AppShell.module.css";

export function AppShell({ children }: { children: ReactNode }) {
  const { t } = useI18n();
  return (
    <IrisStateProvider>
      <a href="#main" className={styles.skip}>
        {t.shell.skip}
      </a>
      <InstrumentBar />
      <CapabilityNotice />
      <main id="main" tabIndex={-1} className={styles.main}>
        <RequireAuth>{children}</RequireAuth>
      </main>
    </IrisStateProvider>
  );
}
