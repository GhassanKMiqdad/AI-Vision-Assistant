"use client";

import Link from "next/link";
import { useSearchParams } from "next/navigation";
import { useEffect, useId, useRef, useState, type FormEvent } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { api } from "@/lib/api/endpoints";
import { isApiError } from "@/lib/api/client";
import { errorMessage } from "@/lib/api/errors";
import type { RecoveryAccepted } from "@/lib/api/types";
import { useAuth } from "@/components/providers/AuthProvider";
import { useCapabilities } from "@/components/providers/CapabilitiesProvider";
import { useNotifier } from "@/components/providers/Notifier";
import { Button } from "@/components/ui/Button";
import { Icon } from "@/components/ui/Icon";
import { Field } from "./Field";
import styles from "./AuthScreen.module.css";

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

/**
 * What the server said it did with a recovery message. Only a 202 says anything was
 * handled; "outbox" is a development server that wrote it to its outbox, not an inbox.
 */
export function DeliveryNote({ accepted, kind }: { accepted: RecoveryAccepted; kind: "reset" | "verify" }) {
  const { t } = useI18n();
  if (accepted.delivery === "outbox") {
    return (
      <div className={styles.formNote} role="status" data-testid="delivery-outbox">
        <Icon name="info" />
        <div>
          <strong>{t.recovery.outboxTitle}</strong>
          <span>{kind === "reset" ? t.recovery.outboxReset : t.recovery.outboxVerify}</span>
        </div>
      </div>
    );
  }
  return (
    <div className={styles.formSuccess} role="status" data-testid="delivery-smtp">
      <Icon name="mail" />
      <div>
        <strong>{t.recovery.sentTitle}</strong>
        <span>{kind === "reset" ? t.recovery.sentReset : t.recovery.sentVerify}</span>
      </div>
    </div>
  );
}

function BackToSignIn() {
  const { t, locale } = useI18n();
  return (
    <p className={styles.switch}>
      <Link href={`/${locale}/sign-in`}>{t.recovery.backToSignIn}</Link>
    </p>
  );
}

export function ForgotPassword() {
  const { t } = useI18n();
  const { status, capabilities } = useCapabilities();
  const { announce } = useNotifier();
  const [email, setEmail] = useState("");
  const [error, setError] = useState<string | undefined>();
  const [formError, setFormError] = useState<string | null>(null);
  const [pending, setPending] = useState(false);
  const [accepted, setAccepted] = useState<RecoveryAccepted | null>(null);
  const id = useId();
  const delivery = capabilities?.account?.email_delivery;

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setFormError(null);
    if (!EMAIL_RE.test(email.trim())) {
      const msg = email.trim() ? t.auth.errors.email : t.auth.errors.required;
      setError(msg);
      announce(msg);
      return;
    }
    setError(undefined);
    setPending(true);
    try {
      const res = await api.requestPasswordReset(email.trim());
      setAccepted(res);
      announce(res.delivery === "outbox" ? t.recovery.outboxTitle : t.recovery.sentTitle);
    } catch (err) {
      const msg = isApiError(err) && err.code === "provider_unavailable" ? t.recovery.disabled : errorMessage(t, err);
      setFormError(msg);
      announce(msg);
    } finally {
      setPending(false);
    }
  };

  return (
    <section className={styles.formCol} aria-labelledby="auth-title">
      <h1 id="auth-title" className={`t-display-l ${styles.title}`}>
        {t.recovery.forgotTitle}
      </h1>
      {status === "ready" && delivery === "disabled" ? null : <p className={styles.lede}>{t.recovery.forgotLede}</p>}
      {status === "ready" && delivery === "disabled" ? (
        <div className={styles.formNote} role="status" data-testid="recovery-disabled">
          <Icon name="info" />
          <div>{t.recovery.disabled}</div>
        </div>
      ) : accepted ? (
        <DeliveryNote accepted={accepted} kind="reset" />
      ) : (
        <form className={styles.form} onSubmit={submit} noValidate>
          <Field
            id={id}
            label={t.auth.email}
            type="email"
            inputMode="email"
            autoComplete="username"
            autoCapitalize="none"
            spellCheck={false}
            dir="ltr"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            error={error}
            required
          />
          {formError && (
            <p className={styles.formError} role="alert">
              <Icon name="warn" />
              {formError}
            </p>
          )}
          <Button type="submit" variant="primary" size="l" busy={pending} disabled={pending || status === "loading"} className={styles.submit}>
            {pending ? t.auth.pending : t.recovery.sendReset}
          </Button>
        </form>
      )}
      <BackToSignIn />
    </section>
  );
}

export function ResetPassword() {
  const { t, locale } = useI18n();
  const search = useSearchParams();
  const token = search?.get("token") ?? "";
  const { announce } = useNotifier();
  const [password, setPassword] = useState("");
  const [confirm, setConfirm] = useState("");
  const [errors, setErrors] = useState<{ password?: string; confirm?: string }>({});
  const [formError, setFormError] = useState<string | null>(null);
  const [pending, setPending] = useState(false);
  const [done, setDone] = useState(false);
  const ids = { p: useId(), c: useId() };

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setFormError(null);
    const next: typeof errors = {};
    if (password.length < 10) next.password = t.auth.errors.passwordShort;
    else if (password.length > 128) next.password = t.auth.errors.passwordLong;
    if (confirm !== password) next.confirm = t.recovery.mismatch;
    setErrors(next);
    if (Object.keys(next).length) {
      announce(Object.values(next).join(" "));
      return;
    }
    setPending(true);
    try {
      await api.confirmPasswordReset(token, password);
      setDone(true);
      announce(t.recovery.resetDone);
    } catch (err) {
      const invalid = isApiError(err) && (err.status === 400 || err.status === 404 || err.status === 410 || (err.status === 422 && err.code !== "validation_error"));
      const msg = invalid ? t.recovery.tokenInvalid : errorMessage(t, err);
      setFormError(msg);
      announce(msg);
    } finally {
      setPending(false);
    }
  };

  return (
    <section className={styles.formCol} aria-labelledby="auth-title">
      <h1 id="auth-title" className={`t-display-l ${styles.title}`}>
        {t.recovery.resetTitle}
      </h1>
      {!token ? (
        <>
          <div className={styles.formError} role="alert">
            <Icon name="warn" />
            <div>{t.recovery.tokenMissing}</div>
          </div>
          <p className={styles.switch}>
            <Link href={`/${locale}/forgot-password`}>{t.recovery.requestNew}</Link>
          </p>
        </>
      ) : done ? (
        <>
          <div className={styles.formSuccess} role="status" data-testid="reset-done">
            <Icon name="check" />
            <div>
              <strong>{t.recovery.resetDone}</strong>
              <span>{t.recovery.resetDoneBody}</span>
            </div>
          </div>
          <Link href={`/${locale}/sign-in`} className={styles.inlineLink}>
            {t.auth.submitSignIn}
          </Link>
        </>
      ) : (
        <>
          <p className={styles.lede}>{t.recovery.resetLede}</p>
          <form className={styles.form} onSubmit={submit} noValidate>
            {/* Lets password managers attach the new password to the right account. */}
            <input type="text" name="username" autoComplete="username" hidden readOnly value="" />
            <Field
              id={ids.p}
              label={t.recovery.newPassword}
              password
              autoComplete="new-password"
              dir="ltr"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              hint={t.auth.passwordHint}
              error={errors.password}
              minLength={10}
              maxLength={128}
              required
            />
            <Field
              id={ids.c}
              label={t.recovery.confirmPassword}
              password
              autoComplete="new-password"
              dir="ltr"
              value={confirm}
              onChange={(e) => setConfirm(e.target.value)}
              error={errors.confirm}
              required
            />
            {formError && (
              <div className={styles.formError} role="alert">
                <Icon name="warn" />
                <div>
                  <span>{formError}</span>
                  <Link href={`/${locale}/forgot-password`} className={styles.inlineLink}>
                    {t.recovery.requestNew}
                  </Link>
                </div>
              </div>
            )}
            <Button type="submit" variant="primary" size="l" busy={pending} disabled={pending} className={styles.submit}>
              {pending ? t.auth.pending : t.recovery.setPassword}
            </Button>
          </form>
        </>
      )}
      <BackToSignIn />
    </section>
  );
}

export function VerifyEmail() {
  const { t, locale } = useI18n();
  const search = useSearchParams();
  const token = search?.get("token") ?? "";
  const auth = useAuth();
  const [state, setState] = useState<{ status: "working" | "done" | "failed"; error?: string }>({
    status: token ? "working" : "failed",
  });
  const started = useRef(false);
  const reload = auth.reload;

  useEffect(() => {
    if (!token || started.current) return;
    started.current = true;
    api
      .confirmEmailVerification(token)
      .then(() => {
        setState({ status: "done" });
        reload();
      })
      .catch((err: unknown) => {
        const invalid = isApiError(err) && [400, 404, 410, 422].includes(err.status);
        setState({ status: "failed", error: invalid ? t.recovery.tokenInvalid : errorMessage(t, err) });
      });
  }, [token, t, reload]);

  return (
    <section className={styles.formCol} aria-labelledby="auth-title">
      <h1 id="auth-title" className={`t-display-l ${styles.title}`}>
        {t.recovery.verifyTitle}
      </h1>
      {state.status === "working" ? (
        <p className={styles.lede} role="status">
          {t.recovery.verifying}
        </p>
      ) : state.status === "done" ? (
        <div className={styles.formSuccess} role="status" data-testid="verify-done">
          <Icon name="check" />
          <div>
            <strong>{t.recovery.verified}</strong>
          </div>
        </div>
      ) : (
        <div className={styles.formError} role="alert" data-testid="verify-failed">
          <Icon name="warn" />
          <div>
            <span>{token ? state.error : t.recovery.tokenMissing}</span>
            <span>{t.recovery.verifyAgain}</span>
          </div>
        </div>
      )}
      <p className={styles.switch}>
        <Link href={auth.status === "authenticated" ? `/${locale}/settings` : `/${locale}/sign-in`}>
          {auth.status === "authenticated" ? t.recovery.toSettings : t.recovery.backToSignIn}
        </Link>
      </p>
    </section>
  );
}

/** Settings → Account: verification status and an honest "send" action. */
export function EmailVerification() {
  const { t, locale } = useI18n();
  const auth = useAuth();
  const { capabilities } = useCapabilities();
  const [pending, setPending] = useState(false);
  const [accepted, setAccepted] = useState<RecoveryAccepted | null>(null);
  const [error, setError] = useState<string | null>(null);
  const user = auth.user;
  if (!user) return null;
  const delivery = capabilities?.account?.email_delivery ?? null;
  const verifiedAt = user.email_verified_at;

  const send = async () => {
    setPending(true);
    setError(null);
    setAccepted(null);
    try {
      setAccepted(await api.requestEmailVerification());
    } catch (err) {
      setError(isApiError(err) && err.code === "provider_unavailable" ? t.recovery.disabled : errorMessage(t, err));
    } finally {
      setPending(false);
    }
  };

  return (
    <div className={styles.field} data-testid="email-verification">
      <p className={styles.verifyStatus} data-verified={verifiedAt ? "" : undefined}>
        <Icon name={verifiedAt ? "check" : "info"} />
        {verifiedAt
          ? `${t.recovery.statusVerified} · ${new Intl.DateTimeFormat(locale === "ar" ? "ar" : "en-GB", { dateStyle: "medium" }).format(new Date(verifiedAt))}`
          : t.recovery.statusUnverified}
      </p>
      {!verifiedAt &&
        (delivery === "disabled" ? (
          <p className={styles.hint} data-testid="verify-disabled">
            {t.recovery.verifyDisabled}
          </p>
        ) : (
          <>
            {delivery === "outbox" && !accepted && <p className={styles.hint}>{t.recovery.outboxHint}</p>}
            <div>
              <Button variant="quiet" icon="mail" onClick={() => void send()} busy={pending} disabled={pending || delivery === null} data-testid="send-verification">
                {pending ? t.auth.pending : t.recovery.sendVerify}
              </Button>
            </div>
          </>
        ))}
      {accepted && <DeliveryNote accepted={accepted} kind="verify" />}
      {error && (
        <p className={styles.formError} role="alert">
          <Icon name="warn" />
          {error}
        </p>
      )}
    </div>
  );
}
