"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { ViewTransition } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { stripLocale } from "@/i18n/config";
import { Iris } from "@/components/iris/Iris";
import { LanguageSwitch } from "./LanguageSwitch";
import { ThemeToggle } from "./ThemeToggle";
import { useIrisContext } from "./IrisStateContext";
import styles from "./InstrumentBar.module.css";

export function InstrumentBar() {
  const { t, locale } = useI18n();
  const pathname = usePathname() ?? `/${locale}`;
  const rest = stripLocale(pathname);
  const { state: irisState, heroReceded } = useIrisContext();
  // The workspace hero owns the "iris-mark" transition name until it recedes;
  // then (and on every other screen) the header mark owns it.
  const markNamed = rest !== "/" || heroReceded;

  const items = [
    { href: `/${locale}`, label: t.shell.nav.workspace, active: rest === "/" || rest.startsWith("/s/"), n: "01" },
    { href: `/${locale}/history`, label: t.shell.nav.archive, active: rest.startsWith("/history"), n: "02" },
    { href: `/${locale}/settings`, label: t.shell.nav.settings, active: rest.startsWith("/settings"), n: "03" },
  ];

  const mark = (
    <span className={styles.mark}>
      <Iris state={irisState} size={28} />
    </span>
  );

  return (
    <header className={styles.bar}>
      <div className={styles.row}>
        <Link href={`/${locale}`} className={styles.brand}>
          <ViewTransition name={markNamed ? "iris-mark" : undefined} share="iris-recede" default="none">
            {mark}
          </ViewTransition>
          <span className={styles.wordmark}>{t.brand.wordmark}</span>
          <span className="sr-only"> — {t.shell.nav.workspace}</span>
          <span className={`${styles.serial} t-mono t-micro`} aria-hidden="true">
            AVA·1
          </span>
        </Link>
        <nav className={styles.nav} aria-label={t.shell.navLabel}>
          <ol>
            {items.map((it) => (
              <li key={it.href}>
                <Link href={it.href} aria-current={it.active ? "page" : undefined} className={styles.link}>
                  <span className={`${styles.n} t-mono`} aria-hidden="true">
                    {it.n}
                  </span>
                  {it.label}
                </Link>
              </li>
            ))}
          </ol>
        </nav>
        <div className={styles.tools}>
          <LanguageSwitch />
          <ThemeToggle />
        </div>
      </div>
    </header>
  );
}
