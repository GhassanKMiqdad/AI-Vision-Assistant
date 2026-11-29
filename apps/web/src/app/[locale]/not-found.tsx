"use client";

import Link from "next/link";
import { useI18n } from "@/i18n/I18nProvider";
import { Iris } from "@/components/iris/Iris";
import styles from "./status.module.css";

export default function NotFound() {
  const { t, locale } = useI18n();
  return (
    <main id="main" className={styles.page}>
      <Iris state="idle" size={160} detailed />
      <p className="t-mono t-micro c-tertiary">{t.notFound.eyebrow}</p>
      <h1 className="t-display-l">{t.notFound.title}</h1>
      <p className="c-secondary">{t.notFound.lede}</p>
      <Link href={`/${locale}`} className={styles.link}>
        {t.notFound.home}
      </Link>
    </main>
  );
}
