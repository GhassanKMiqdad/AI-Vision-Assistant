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
  const [show, setShow] = useState(false);
  const [errors, setErrors] = useState<Errors>({});
  const [pending, setPending] = useState(false);
  const ids = { email: useId(), password: useId(), name: useId(), hint: useId(), form: useId() };
  const signUp = mode === "sign-up";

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
      <p className={`${styles.eyebrow} t-micro`}>
        <span aria-hidden="true" className={styles.rule} />
        {signUp ? t.auth.signUpEyebrow : t.auth.signInEyebrow}
      </p>
      <h1 id="auth-title" className={`t-display-l ${styles.title}`}>
        {signUp ? t.auth.signUpTitle : t.auth.signInTitle}
      </h1>
      <p className={`${styles.lede} t-body-l`}>{signUp ? t.auth.signUpLede : t.auth.signInLede}</p>

      <form className={styles.form} onSubmit={submit} noValidate aria-describedby={errors.form ? ids.form : undefined}>
        {signUp && (
          <div className={styles.field}>
            <label htmlFor={ids.name} className={styles.label}>
              {t.auth.displayName} <span className={styles.optional}>({t.common.optional})</span>
            </label>
            <input
              id={ids.name}
              className={styles.input}
              value={name}
              onChange={(e) => setName(e.target.value)}
              autoComplete="name"
              dir="auto"
              maxLength={80}
            />
          </div>
        )}
        <div className={styles.field}>
          <label htmlFor={ids.email} className={styles.label}>
            {t.auth.email}
          </label>
          <input
            id={ids.email}
            className={styles.input}
            type="email"
            inputMode="email"
            autoComplete="email"
            dir="ltr"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            aria-invalid={!!errors.email || undefined}
            aria-describedby={errors.email ? `${ids.email}-err` : undefined}
            required
          />
          {errors.email && (
            <p id={`${ids.email}-err`} className={styles.fieldError}>
              {errors.email}
            </p>
          )}
        </div>
        <div className={styles.field}>
          <label htmlFor={ids.password} className={styles.label}>
            {t.auth.password}
          </label>
          <div className={styles.passwordRow}>
            <input
              id={ids.password}
              className={styles.input}
              type={show ? "text" : "password"}
              autoComplete={signUp ? "new-password" : "current-password"}
              dir="ltr"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              aria-invalid={!!errors.password || undefined}
              aria-describedby={[signUp ? ids.hint : "", errors.password ? `${ids.password}-err` : ""].filter(Boolean).join(" ") || undefined}
              required
              minLength={signUp ? 10 : undefined}
              maxLength={128}
            />
            <button
              type="button"
              className={styles.reveal}
              onClick={() => setShow((s) => !s)}
              aria-pressed={show}
              aria-label={show ? t.auth.hidePassword : t.auth.showPassword}
            >
              <span aria-hidden="true" className="t-micro">
                {show ? "—" : "••"}
              </span>
            </button>
          </div>
          {signUp && (
            <p id={ids.hint} className={styles.hint}>
              {t.auth.passwordHint}
            </p>
          )}
          {errors.password && (
            <p id={`${ids.password}-err`} className={styles.fieldError}>
              {errors.password}
            </p>
          )}
        </div>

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
      <p className={`${styles.privacy} t-micro`}>{t.auth.privacy}</p>
    </section>
  );
}
