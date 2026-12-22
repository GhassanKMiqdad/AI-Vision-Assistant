"use client";

import Link from "next/link";
import type { ReactNode } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { Iris } from "@/components/iris/Iris";
import { LanguageSwitch } from "@/components/shell/LanguageSwitch";
import { ThemeToggle } from "@/components/shell/ThemeToggle";
import styles from "./AuthScreen.module.css";

/** Editorial split: the tagline and an idle iris on the start side, the form on the end side. */
export function AuthShell({ children }: { children: ReactNode }) {
  const { t, locale } = useI18n();
  return (
    <div className={styles.shell}>
      <a href="#main" className={styles.skip}>
        {t.shell.skip}
      </a>
      <header className={styles.bar}>
        <Link href={`/${locale}`} className={styles.brand}>
          <Iris state="idle" size={26} />
          <span className={styles.wordmark}>{t.brand.wordmark}</span>
          <span className="sr-only"> — {t.shell.nav.workspace}</span>
        </Link>
        <div className={styles.tools}>
          <LanguageSwitch />
          <ThemeToggle />
        </div>
      </header>
      <div className={styles.split}>
        <aside className={styles.poster} aria-hidden="true">
          <p className={`${styles.serial} t-mono t-micro`}>
            <bdi dir="ltr">AVA · APERTURE ATLAS · PL. 000</bdi>
          </p>
          <p className={styles.tagline}>
            {t.brand.tagline.map((w) => (
              <span key={w}>{w}</span>
            ))}
          </p>
          <div className={styles.posterIris}>
            <Iris state="idle" size="100%" detailed />
          </div>
        </aside>
        <main id="main" tabIndex={-1} className={styles.main}>
          <p className={styles.compactTagline} aria-hidden="true">
            {t.brand.taglineInline}
          </p>
          {children}
        </main>
      </div>
    </div>
  );
}
