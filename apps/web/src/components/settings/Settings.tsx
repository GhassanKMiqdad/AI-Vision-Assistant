"use client";

import { usePathname, useRouter } from "next/navigation";
import { useEffect, useState, type FormEvent, type ReactNode } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { LOCALE_COOKIE, swapLocaleInPath, type Locale } from "@/i18n/config";
import { fmt, proseDate } from "@/i18n/format";
import { api } from "@/lib/api/endpoints";
import { errorMessage } from "@/lib/api/errors";
import type { Health } from "@/lib/api/types";
import { usePrefs, type MotionPref, type ThemePref } from "@/lib/prefs";
import { pickVoice, speechSupported, useVoices } from "@/lib/hooks/useSpeech";
import { useAuth } from "@/components/providers/AuthProvider";
import { useCapabilities } from "@/components/providers/CapabilitiesProvider";
import { useNotifier } from "@/components/providers/Notifier";
import { EmailVerification } from "@/components/auth/Recovery";
import { InstrumentStatus } from "@/components/workspace/InstrumentStatus";
import { Button } from "@/components/ui/Button";
import { Dialog } from "@/components/ui/Dialog";
import { Icon, type IconName } from "@/components/ui/Icon";
import styles from "./Settings.module.css";

function Section({ id, icon, title, lede, children }: { id: string; icon: IconName; title: string; lede?: string; children: ReactNode }) {
  return (
    <section className={styles.section} aria-labelledby={id}>
      <header className={styles.sectionHead}>
        <span className={styles.sectionIcon} aria-hidden="true">
          <Icon name={icon} size={20} />
        </span>
        <div>
          <h2 id={id} className={styles.sectionTitle}>
            {title}
          </h2>
          {lede && <p className={styles.sectionLede}>{lede}</p>}
        </div>
      </header>
      <div className={styles.body}>{children}</div>
    </section>
  );
}

function Choice<T extends string>({
  legend,
  name,
  value,
  options,
  onChange,
  description,
}: {
  legend: string;
  name: string;
  value: T;
  options: { value: T; label: string; desc?: string; lang?: string }[];
  onChange: (v: T) => void;
  description?: string;
}) {
  return (
    <fieldset className={styles.fieldset}>
      <legend className={styles.legend}>{legend}</legend>
      {description && <p className={styles.desc}>{description}</p>}
      <div className={styles.options}>
        {options.map((o) => (
          <label key={o.value} className={styles.option} data-checked={value === o.value || undefined}>
            <input type="radio" name={name} value={o.value} checked={value === o.value} onChange={() => onChange(o.value)} />
            <span className={styles.optionText}>
              <span className={styles.optionLabel} lang={o.lang}>
                {o.label}
              </span>
              {o.desc && <span className={styles.optionDesc}>{o.desc}</span>}
            </span>
          </label>
        ))}
      </div>
    </fieldset>
  );
}

export function Settings() {
  const { t, locale } = useI18n();
  const router = useRouter();
  const pathname = usePathname() ?? `/${locale}/settings`;
  const [prefs, setPrefs] = usePrefs();
  const auth = useAuth();
  const { notify } = useNotifier();
  const { capabilities } = useCapabilities();
  const voices = useVoices();
  const [name, setName] = useState(auth.user?.display_name ?? "");
  const [savingName, setSavingName] = useState(false);
  const [signingOut, setSigningOut] = useState(false);
  const [signOutError, setSignOutError] = useState<string | null>(null);
  const [deleteOpen, setDeleteOpen] = useState(false);
  const [confirmText, setConfirmText] = useState("");
  const [deleting, setDeleting] = useState(false);
  const [health, setHealth] = useState<Health | null | "error">(null);

  useEffect(() => {
    const ctrl = new AbortController();
    api
      .health(ctrl.signal)
      .then(setHealth)
      .catch(() => {
        if (!ctrl.signal.aborted) setHealth("error");
      });
    return () => ctrl.abort();
  }, []);

  const changeLocale = (next: Locale) => {
    if (next === locale) return;
    document.cookie = `${LOCALE_COOKIE}=${next}; path=/; max-age=31536000; SameSite=Lax`;
    api.updateMe({ locale: next }).catch(() => {});
    router.push(swapLocaleInPath(pathname, next));
  };

  const saveName = async (e: FormEvent) => {
    e.preventDefault();
    setSavingName(true);
    try {
      const user = await api.updateMe({ display_name: name.trim() || null });
      auth.setUser(user);
      notify(t.common.saved, "success");
    } catch (err) {
      notify(errorMessage(t, err), "danger");
    } finally {
      setSavingName(false);
    }
  };

  /** R04: a sign-out the server didn't confirm is reported as such, never as success. */
  const signOut = async () => {
    setSigningOut(true);
    setSignOutError(null);
    const res = await auth.signOut();
    if (res.revoked) {
      router.replace(`/${locale}/sign-in`);
      return;
    }
    setSignOutError(errorMessage(t, res.error));
    setSigningOut(false);
  };

  const deleteAccount = async () => {
    setDeleting(true);
    try {
      await api.deleteMe();
      notify(t.settings.accountDeleted, "success");
      auth.setUser(null);
      router.replace(`/${locale}/sign-up`);
    } catch (err) {
      notify(errorMessage(t, err), "danger");
      setDeleting(false);
    }
  };

  const contentVoices = voices.filter((v) => v.lang.toLowerCase().startsWith(locale));
  const otherVoices = voices.filter((v) => !v.lang.toLowerCase().startsWith(locale));
  const testVoice = () => {
    if (!speechSupported()) return;
    const v = pickVoice(voices, locale, prefs.voiceURI) ?? voices.find((x) => x.voiceURI === prefs.voiceURI) ?? null;
    if (!v) {
      notify(fmt(t.plate.noVoice, { lang: t.plate.langNames[locale] }), "danger");
      return;
    }
    window.speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(t.settings.sample);
    u.voice = v;
    u.lang = v.lang;
    u.rate = prefs.speechRate;
    window.speechSynthesis.speak(u);
  };

  return (
    <div className={styles.page}>
      <header className={styles.head}>
        <h1 className="t-display-l">{t.settings.title}</h1>
        <p className={styles.lede}>{t.settings.lede}</p>
      </header>

      <Section id="s-appearance" icon="theme" title={t.settings.sections.appearance}>
        <Choice<ThemePref>
          legend={t.settings.theme}
          name="theme"
          value={prefs.theme}
          onChange={(v) => setPrefs({ theme: v })}
          options={[
            { value: "obsidian", label: t.settings.obsidian, desc: t.settings.obsidianDesc },
            { value: "paper", label: t.settings.paper, desc: t.settings.paperDesc },
          ]}
        />
        <label className={styles.switchRow}>
          <span className={styles.switchText}>
            <span className={styles.legend}>{t.settings.highContrast}</span>
            <span className={styles.desc}>{t.settings.highContrastDesc}</span>
          </span>
          <input
            type="checkbox"
            role="switch"
            className={styles.switch}
            checked={prefs.highContrast}
            onChange={(e) => setPrefs({ highContrast: e.target.checked })}
          />
        </label>
      </Section>

      <Section id="s-language" icon="globe" title={t.settings.sections.language}>
        <Choice<Locale>
          legend={t.settings.interfaceLanguage}
          name="locale"
          value={locale}
          description={t.settings.languageDesc}
          onChange={changeLocale}
          options={[
            { value: "ar", label: "العربية", lang: "ar" },
            { value: "en", label: "English", lang: "en" },
          ]}
        />
      </Section>

      <Section id="s-accessibility" icon="eye" title={t.settings.sections.accessibility}>
        <Choice<MotionPref>
          legend={t.settings.motion}
          name="motion"
          value={prefs.motion}
          description={t.settings.motionDesc}
          onChange={(v) => setPrefs({ motion: v })}
          options={[
            { value: "system", label: t.settings.motionSystem },
            { value: "reduced", label: t.settings.motionOn },
            { value: "full", label: t.settings.motionOff },
          ]}
        />
        <div className={styles.field}>
          <label htmlFor="speech-rate" className={styles.legend}>
            {t.settings.rate}
          </label>
          <div className={styles.rangeRow}>
            <input
              id="speech-rate"
              type="range"
              min={0.5}
              max={2}
              step={0.1}
              value={prefs.speechRate}
              onChange={(e) => setPrefs({ speechRate: Number(e.target.value) })}
              className={styles.range}
            />
            <output htmlFor="speech-rate" className="t-mono" dir="ltr">
              {prefs.speechRate.toFixed(1)}×
            </output>
          </div>
        </div>
        <div className={styles.field}>
          <label htmlFor="speech-voice" className={styles.legend}>
            {t.settings.voice}
          </label>
          {voices.length === 0 ? (
            <p className={styles.desc}>{t.settings.noVoices}</p>
          ) : (
            <select
              id="speech-voice"
              className={styles.select}
              value={prefs.voiceURI ?? ""}
              onChange={(e) => setPrefs({ voiceURI: e.target.value || null })}
            >
              <option value="">{t.settings.voiceAuto}</option>
              {[...contentVoices, ...otherVoices].map((v) => (
                <option key={v.voiceURI} value={v.voiceURI}>
                  {v.name} ({v.lang})
                </option>
              ))}
            </select>
          )}
          <div>
            <Button variant="quiet" icon="speaker" onClick={testVoice} disabled={voices.length === 0}>
              {t.settings.testVoice}
            </Button>
          </div>
        </div>
      </Section>

      <Section id="s-account" icon="mail" title={t.settings.sections.account}>
        <dl className={styles.facts}>
          <div>
            <dt>{t.settings.email}</dt>
            <dd className="t-mono" dir="ltr">
              {auth.user?.email}
            </dd>
          </div>
          {auth.user && (
            <div>
              <dt>{t.settings.memberSince}</dt>
              <dd>{proseDate(locale, auth.user.created_at)}</dd>
            </div>
          )}
        </dl>
        <EmailVerification />
        <form className={styles.nameForm} onSubmit={saveName}>
          <label htmlFor="display-name" className={styles.legend}>
            {t.settings.displayName}
          </label>
          <div className={styles.nameRow}>
            <input
              id="display-name"
              className={styles.input}
              value={name}
              maxLength={80}
              dir="auto"
              autoComplete="name"
              onChange={(e) => setName(e.target.value)}
            />
            <Button type="submit" variant="quiet" busy={savingName} disabled={savingName}>
              {savingName ? t.common.saving : t.common.save}
            </Button>
          </div>
        </form>
        <div className={styles.signOut}>
          <Button variant="quiet" icon="signOut" onClick={() => void signOut()} busy={signingOut} disabled={signingOut} data-testid="sign-out">
            {signingOut ? t.settings.signingOut : t.settings.signOut}
          </Button>
          {signOutError && (
            <div className={styles.alert} role="alert" data-testid="sign-out-failed">
              <Icon name="warn" />
              <div>
                <p className={styles.alertTitle}>{t.settings.signOutFailedTitle}</p>
                <p>{t.settings.signOutFailedBody}</p>
                <p className={styles.alertDetail}>{signOutError}</p>
                <Button variant="quiet" icon="retry" onClick={() => void signOut()} disabled={signingOut}>
                  {t.common.retry}
                </Button>
              </div>
            </div>
          )}
        </div>
        <div className={styles.danger}>
          <h3 className={styles.legend}>{t.settings.dangerTitle}</h3>
          <p className={styles.desc}>{t.settings.dangerBody}</p>
          <div>
            <Button variant="danger" icon="trash" onClick={() => setDeleteOpen(true)}>
              {t.settings.deleteAccount}
            </Button>
          </div>
        </div>
      </Section>

      <Section id="s-about" icon="info" title={t.settings.sections.about}>
        <p className={styles.desc}>{t.settings.aboutBody}</p>
        <dl className={styles.facts}>
          <div>
            <dt>{t.settings.version}</dt>
            <dd className="t-mono" dir="ltr">
              {health === null ? "…" : health === "error" ? t.settings.versionUnknown : health.version}
            </dd>
          </div>
          <div>
            <dt>{t.settings.privacyTitle}</dt>
            <dd>{t.auth.privacy}</dd>
          </div>
        </dl>
        <details className={styles.details} data-testid="diagnostics">
          <summary>
            <Icon name="chevronDown" className={styles.summaryIcon} />
            {t.settings.diagnostics}
          </summary>
          <div className={styles.detailsBody}>
            <InstrumentStatus detailed headingLevel={3} />
            <dl className={styles.facts}>
              <div>
                <dt>{t.settings.database}</dt>
                <dd className="t-mono" dir="ltr">
                  {health && health !== "error" ? health.database : "—"}
                </dd>
              </div>
              <div>
                <dt>{t.settings.emailDelivery}</dt>
                <dd>
                  {capabilities?.account ? t.settings.delivery[capabilities.account.email_delivery] : "—"}
                </dd>
              </div>
            </dl>
          </div>
        </details>
      </Section>

      <Dialog
        open={deleteOpen}
        onClose={() => {
          setDeleteOpen(false);
          setConfirmText("");
        }}
        title={t.settings.confirmTitle}
        alert
        actions={
          <>
            <Button variant="ghost" onClick={() => setDeleteOpen(false)}>
              {t.common.cancel}
            </Button>
            <Button
              variant="danger"
              icon="trash"
              disabled={confirmText.trim() !== t.settings.confirmWord || deleting}
              busy={deleting}
              onClick={() => void deleteAccount()}
            >
              {t.settings.confirmButton}
            </Button>
          </>
        }
      >
        <div className={styles.confirm}>
          <p>{t.settings.dangerBody}</p>
          <label htmlFor="confirm-delete" className={styles.legend}>
            {fmt(t.settings.confirmType, { word: t.settings.confirmWord })}
          </label>
          <input
            id="confirm-delete"
            className={styles.input}
            value={confirmText}
            autoComplete="off"
            onChange={(e) => setConfirmText(e.target.value)}
          />
        </div>
      </Dialog>
    </div>
  );
}
