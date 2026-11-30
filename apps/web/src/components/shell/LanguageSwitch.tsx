"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useI18n } from "@/i18n/I18nProvider";
import { LOCALE_COOKIE, otherLocale, swapLocaleInPath } from "@/i18n/config";
import { api } from "@/lib/api/endpoints";
import { useAuth } from "@/components/providers/AuthProvider";
import styles from "./Tools.module.css";

/** Switches language while preserving the current path and query. */
export function LanguageSwitch({ className }: { className?: string }) {
  const { t, locale } = useI18n();
  const pathname = usePathname() ?? `/${locale}`;
  const router = useRouter();
  const auth = useAuth();
  const next = otherLocale(locale);
  const href = swapLocaleInPath(pathname, next);

  return (
    <Link
      href={href}
      hrefLang={next}
      className={[styles.tool, styles.lang, className].filter(Boolean).join(" ")}
      onClick={(e) => {
        document.cookie = `${LOCALE_COOKIE}=${next}; path=/; max-age=31536000; SameSite=Lax`;
        if (auth.status === "authenticated") api.updateMe({ locale: next }).catch(() => {});
        if (window.location.search) {
          e.preventDefault();
          router.push(`${href}${window.location.search}`);
        }
      }}
    >
      <span className="sr-only">{t.shell.languageSwitchLabel}: </span>
      <span lang={next}>{t.shell.languageSwitch}</span>
    </Link>
  );
}
