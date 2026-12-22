"use client";

import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import { useEffect, useId, useState, type FormEvent } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { api } from "@/lib/api/endpoints";
import { isApiError } from "@/lib/api/client";
import { errorMessage } from "@/lib/api/errors";
import { useAuth } from "@/components/providers/AuthProvider";
import { useNotifier } from "@/components/providers/Notifier";
import { Button } from "@/components/ui/Button";
import { Icon } from "@/components/ui/Icon";
import { useCapabilities } from "@/components/providers/CapabilitiesProvider";
import { Field } from "./Field";
import styles from "./AuthScreen.module.css";

type Mode = "sign-in" | "sign-up";
type Errors = Partial<Record<"email" | "password" | "form", string>>;

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export function AuthScreen({ mode }: { mode: Mode }) {
  const { t, locale } = useI18n();
  const auth = useAuth();
  const router = useRouter();
  const search = useSearchParams();
  const { announce } = useNotifier();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [name, setName] = useState("");
  const [errors, setErrors] = useState<Errors>({});
  const [pending, setPending] = useState(false);
  const ids = { email: useId(), password: useId(), name: useId(), hint: useId(), form: useId() };
  const signUp = mode === "sign-up";
  const { capabilities } = useCapabilities();
  // Recovery is offered only when the server can actually deliver (or log) the message.
  const canRecover = !!capabilities?.account && capabilities.account.email_delivery !== "disabled";

  const nextParam = search?.get("next");
  const next = nextParam && nextParam.startsWith(`/${locale}`) && !nextParam.startsWith("//") ? nextParam : `/${locale}`;

  useEffect(() => {
    if (auth.status === "authenticated") router.replace(next);
  }, [auth.status, next, router]);

  const validate = (): Errors => {
    const e: Errors = {};
    if (!email.trim()) e.email = t.auth.errors.required;
    else if (!EMAIL_RE.test(email.trim())) e.email = t.auth.errors.email;
    if (!password) e.password = t.auth.errors.required;
    else if (signUp && password.length < 10) e.password = t.auth.errors.passwordShort;
    else if (password.length > 128) e.password = t.auth.errors.passwordLong;
    return e;
  };

  const submit = async (ev: FormEvent) => {
    ev.preventDefault();
    const e = validate();
    setErrors(e);
    if (Object.keys(e).length) {
      announce(Object.values(e).join(" "));
      return;
    }
    setPending(true);
    try {
      const res = signUp
        ? await api.register({ email: email.trim(), password, display_name: name.trim() || undefined, locale })
        : await api.login({ email: email.trim(), password });
      auth.setUser(res.user);
      router.replace(next);
    } catch (err) {
      const msg =
        !signUp && isApiError(err) && (err.status === 401 || err.code === "unauthorized")
          ? t.auth.errors.credentials
          : errorMessage(t, err);
      setErrors({ form: msg });
      announce(msg);
      setPending(false);
    }
  };

  return (
    <section className={styles.formCol} aria-labelledby="auth-title">
      <h1 id="auth-title" className={`t-display-l ${styles.title}`}>
        {signUp ? t.auth.signUpTitle : t.auth.signInTitle}
      </h1>
      <p className={styles.lede}>{signUp ? t.auth.signUpLede : t.auth.signInLede}</p>

      <form className={styles.form} onSubmit={submit} noValidate aria-describedby={errors.form ? ids.form : undefined}>
        {signUp && (
          <Field
            id={ids.name}
            label={
              <>
                {t.auth.displayName} <span className={styles.optional}>({t.common.optional})</span>
              </>
            }
            value={name}
            onChange={(e) => setName(e.target.value)}
            autoComplete="name"
            dir="auto"
            maxLength={80}
          />
        )}
        <Field
          id={ids.email}
          label={t.auth.email}
          type="email"
          inputMode="email"
          autoComplete={signUp ? "email" : "username"}
          autoCapitalize="none"
          spellCheck={false}
          dir="ltr"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          error={errors.email}
          required
        />
        <Field
          id={ids.password}
          label={t.auth.password}
          aside={
            !signUp && canRecover ? (
              <Link href={`/${locale}/forgot-password`} className={styles.forgot} data-testid="forgot-link">
                {t.recovery.forgotLink}
              </Link>
            ) : undefined
          }
          password
          autoComplete={signUp ? "new-password" : "current-password"}
          dir="ltr"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          hint={signUp ? t.auth.passwordHint : undefined}
          error={errors.password}
          required
          minLength={signUp ? 10 : undefined}
          maxLength={128}
        />

        {errors.form && (
          <p id={ids.form} className={styles.formError} role="alert">
            <Icon name="warn" />
            {errors.form}
          </p>
        )}

        <Button type="submit" variant="primary" size="l" iconEnd="arrow" busy={pending} disabled={pending} className={styles.submit}>
          {pending ? t.auth.pending : signUp ? t.auth.submitSignUp : t.auth.submitSignIn}
        </Button>
      </form>

      <p className={styles.switch}>
        {signUp ? t.auth.toSignIn : t.auth.toSignUp}{" "}
        <Link href={`/${locale}/${signUp ? "sign-in" : "sign-up"}${nextParam ? `?next=${encodeURIComponent(nextParam)}` : ""}`}>
          {signUp ? t.auth.toSignInLink : t.auth.toSignUpLink}
        </Link>
      </p>
      <p className={styles.privacy}>{t.auth.privacy}</p>
    </section>
  );
}
