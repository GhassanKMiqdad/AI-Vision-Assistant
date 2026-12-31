"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { ViewTransition } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { stripLocale } from "@/i18n/config";
import { Iris } from "@/components/iris/Iris";
import { Icon, type IconName } from "@/components/ui/Icon";
import { LanguageSwitch } from "./LanguageSwitch";
import { ThemeToggle } from "./ThemeToggle";
import { useIrisContext } from "./IrisStateContext";
import styles from "./InstrumentBar.module.css";

export function useNavItems() {
  const { t, locale } = useI18n();
  const pathname = usePathname() ?? `/${locale}`;
  const rest = stripLocale(pathname);
  const items: { href: string; label: string; active: boolean; icon: IconName }[] = [
    { href: `/${locale}`, label: t.shell.nav.workspace, active: rest === "/" || rest.startsWith("/s/"), icon: "home" },
    { href: `/${locale}/history`, label: t.shell.nav.archive, active: rest.startsWith("/history"), icon: "history" },
    { href: `/${locale}/settings`, label: t.shell.nav.settings, active: rest.startsWith("/settings"), icon: "settings" },
  ];
  return { items, rest };
}

/** Top bar. Wide screens carry the primary navigation here; phones use the bottom bar. */
export function InstrumentBar() {
  const { t, locale } = useI18n();
  const { items, rest } = useNavItems();
  const { state: irisState, heroReceded } = useIrisContext();
  // The workspace hero owns the "iris-mark" transition name until it recedes;
  // then (and on every other screen) the header mark owns it.
  const markNamed = rest !== "/" || heroReceded;

  return (
    <header className={styles.bar}>
      <div className={styles.row}>
        <Link href={`/${locale}`} className={styles.brand}>
          <ViewTransition name={markNamed ? "iris-mark" : undefined} share="iris-recede" default="none">
            <span className={styles.mark}>
              <Iris state={irisState} size={28} />
            </span>
          </ViewTransition>
          <span className={styles.wordmark}>{t.brand.wordmark}</span>
          <span className="sr-only"> — {t.shell.nav.workspace}</span>
        </Link>
        <nav className={styles.nav} aria-label={t.shell.navLabel}>
          <ol>
            {items.map((it) => (
              <li key={it.href}>
                <Link href={it.href} aria-current={it.active ? "page" : undefined} className={styles.link}>
                  <Icon name={it.icon} size={18} />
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

/** Phones: labelled bottom navigation (Home, History, Settings), clear of the home indicator. */
export function BottomNav() {
  const { t } = useI18n();
  const { items } = useNavItems();
  return (
    <nav className={styles.bottom} aria-label={t.shell.navLabel} data-testid="bottom-nav">
      <ol>
        {items.map((it) => (
          <li key={it.href}>
            <Link href={it.href} aria-current={it.active ? "page" : undefined} className={styles.tab}>
              <span className={styles.tabIcon}>
                <Icon name={it.icon} size={22} />
              </span>
              <span className={styles.tabLabel}>{it.label}</span>
            </Link>
          </li>
        ))}
      </ol>
    </nav>
  );
}
