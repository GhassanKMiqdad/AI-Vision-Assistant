"use client";

import { useEffect, type ReactNode } from "react";
import { usePathname, useRouter } from "next/navigation";
import { useI18n } from "@/i18n/I18nProvider";
import { useAuth } from "@/components/providers/AuthProvider";
import { errorMessage } from "@/lib/api/errors";
import { Iris } from "@/components/iris/Iris";
import { Button } from "@/components/ui/Button";
import styles from "./RequireAuth.module.css";

export function RequireAuth({ children }: { children: ReactNode }) {
  const auth = useAuth();
  const { t, locale } = useI18n();
  const router = useRouter();
  const pathname = usePathname();

  useEffect(() => {
    if (auth.status === "anonymous") {
      const next = pathname && pathname !== `/${locale}` ? `?next=${encodeURIComponent(pathname)}` : "";
      router.replace(`/${locale}/sign-in${next}`);
    }
  }, [auth.status, locale, pathname, router]);

  if (auth.status === "authenticated") return <>{children}</>;

  if (auth.status === "error") {
    return (
      <div className={styles.center} role="alert">
        <Iris state="error" size={72} />
        <p className="t-title">{errorMessage(t, auth.error)}</p>
        <Button variant="quiet" icon="retry" onClick={auth.reload}>
          {t.common.retry}
        </Button>
      </div>
    );
  }

  return (
    <div className={styles.center} aria-busy="true">
      <Iris state="idle" size={72} label={t.iris.idle} />
      <p className="t-micro c-tertiary">{t.auth.checking}</p>
    </div>
  );
}
