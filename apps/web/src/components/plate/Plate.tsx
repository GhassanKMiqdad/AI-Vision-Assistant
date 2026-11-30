"use client";

import type { ReactNode } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, pad2, techDate, techNumber } from "@/i18n/format";
import type { Analysis } from "@/lib/api/types";
import { errorMessage } from "@/lib/api/errors";
import { ApiError } from "@/lib/api/client";
import { regionsFor } from "@/lib/regions";
import { ModeStamp } from "@/components/ui/Stamp";
import { Button } from "@/components/ui/Button";
import { IrisMarkGlyph } from "@/components/iris/IrisMarkGlyph";
import styles from "./Plate.module.css";

export interface PlateProps {
  analysis: Analysis;
  /** 1-based position of this plate in the session. */
  number: number;
  activeId?: string | null;
  onActive?: (id: string | null) => void;
  onRerun?: () => void;
  rerunning?: boolean;
  tools?: ReactNode;
}

const pct = (v: number | null | undefined) => (v === null || v === undefined ? "—" : `${Math.round(v * 100)}%`);

function Section({ label, children, id }: { label: string; children: ReactNode; id: string }) {
  return (
    <section className={styles.section} aria-labelledby={id}>
      <h3 id={id} className={`${styles.sectionLabel} t-micro`}>
        {label}
      </h3>
      <div className={styles.sectionBody}>{children}</div>
    </section>
  );
}

export function Plate({ analysis, number, activeId = null, onActive, onRerun, rerunning, tools }: PlateProps) {
  const { t, locale } = useI18n();
  const r = analysis.result;
  const plateNo = `PL. ${pad2(number)}`;
  const located = new Set(regionsFor(analysis).map((x) => x.id));
  const docType = r?.document?.doc_type;
  const docLabel = docType ? ((t.plate.docTypes as Record<string, string>)[docType] ?? docType) : null;
  const title =
    analysis.kind === "document" && docLabel ? `${t.plate.kinds.document} — ${docLabel}` : t.plate.kinds[analysis.kind];
  const contentDir = analysis.language === "ar" ? "rtl" : "ltr";
  const sid = `pl-${analysis.id.slice(0, 8)}`;
  const mode = analysis.provider.mode;

  const focusProps = (id: string) =>
    located.has(id)
      ? {
          onPointerEnter: () => onActive?.(id),
          onPointerLeave: () => onActive?.(null),
          onFocus: () => onActive?.(id),
          onBlur: () => onActive?.(null),
          onClick: () => onActive?.(activeId === id ? null : id),
          "aria-pressed": activeId === id,
        }
      : {};

  return (
    <article className={styles.plate} aria-labelledby={`${sid}-title`} data-mode={mode} data-testid="plate">
      <header className={styles.head}>
        <p className={styles.margin}>
          <span className={`${styles.plateNo} t-mono`} dir="ltr">
            {plateNo}
          </span>
          <span className="t-mono t-micro c-tertiary" dir="ltr">
            {analysis.kind.toUpperCase()} · {techDate(analysis.created_at)}
          </span>
        </p>
        <div className={styles.titleRow}>
          <h2 id={`${sid}-title`} className={`t-display-m ${styles.title}`}>
            {title}
          </h2>
          <ModeStamp mode={mode} className={styles.stamp} />
        </div>
        {mode !== "live" && (
          <p className={styles.modeNote} data-mode={mode}>
            {mode === "basic" ? t.plate.basicNote : t.plate.demoNote}
          </p>
        )}
      </header>

      {analysis.status === "failed" || !r ? (
        <div className={styles.failed} role="alert">
          <p className="t-title">{t.plate.failed}</p>
          <p className="c-secondary">
            {errorMessage(
              t,
              analysis.error
                ? new ApiError({ status: 0, code: analysis.error.code, message: analysis.error.message })
                : null,
            )}
          </p>
          {onRerun && (
            <Button variant="quiet" icon="retry" onClick={onRerun} busy={rerunning} disabled={rerunning}>
              {t.plate.rerun}
            </Button>
          )}
        </div>
      ) : (
        <>
          <Section label={t.plate.reading} id={`${sid}-reading`}>
            {r.summary ? (
              <p className={`t-body-l ${styles.reading}`} dir="auto" lang={analysis.language}>
                {r.summary}
              </p>
            ) : (
              <p className="c-secondary">{t.plate.noSummary}</p>
            )}
          </Section>

          {r.objects.length > 0 && (
            <Section label={t.plate.annotations} id={`${sid}-ann`}>
              <ol className={styles.annotations} data-testid="annotations">
                {r.objects.map((o, i) => {
                  const id = `o${i}`;
                  const has = located.has(id);
                  return (
                    <li key={id}>
                      <button
                        type="button"
                        className={styles.annotation}
                        data-active={activeId === id || undefined}
                        data-located={has || undefined}
                        {...focusProps(id)}
                      >
                        <span className={`${styles.marker} t-mono`} aria-hidden="true">
                          {i + 1}
                        </span>
                        <span className={styles.annLabel} dir="auto">
                          <span className="sr-only">{i + 1}. </span>
                          {o.label}
                        </span>
                        <span className={`${styles.annMeta} t-mono t-micro`}>
                          {o.confidence !== null && <span dir="ltr">{pct(o.confidence)}</span>}
                        </span>
                        <span className={`${styles.annWhere} t-micro`}>{has ? t.plate.located : t.plate.notLocated}</span>
                      </button>
                    </li>
                  );
                })}
              </ol>
              {located.size > 0 && <p className={`${styles.hint} t-small`}>{t.plate.annotationHint}</p>}
            </Section>
          )}

          {(analysis.kind !== "describe" || r.text_blocks.length > 0 || r.full_text) && (
            <Section label={t.plate.textBlocks} id={`${sid}-text`}>
              {r.text_blocks.length > 0 ? (
                <ol className={styles.textBlocks} dir={contentDir} data-testid="text-blocks">
                  {r.text_blocks.map((b, i) => {
                    const id = `t${i}`;
                    return (
                      <li key={id}>
                        <button
                          type="button"
                          className={styles.textBlock}
                          data-active={activeId === id || undefined}
                          data-located={located.has(id) || undefined}
                          {...focusProps(id)}
                        >
                          <span className={`${styles.lineNo} t-mono`} dir="ltr" aria-hidden="true">
                            {pad2(b.line_index + 1)}
                          </span>
                          <span className={styles.blockText} dir="auto" lang={b.language === "mixed" || !b.language ? undefined : b.language}>
                            {b.text}
                          </span>
                          <span className={`${styles.blockConf} t-mono t-micro`} dir="ltr">
                            {pct(b.confidence)}
                          </span>
                        </button>
                      </li>
                    );
                  })}
                </ol>
              ) : r.full_text ? (
                <p className={styles.fullText} dir="auto">
                  {r.full_text}
                </p>
              ) : (
                <p className="c-secondary">{t.plate.noText}</p>
              )}
            </Section>
          )}

          {r.document && r.document.fields.length > 0 && (
            <Section label={t.plate.fields} id={`${sid}-fields`}>
              <dl className={styles.fields}>
                {r.document.fields.map((f, i) => (
                  <div key={i} className={styles.field}>
                    <dt>
                      <span dir="auto">{f.key}</span>
                      <span className={`${styles.fieldKind} t-micro`}>{t.plate.fieldKinds[f.kind]}</span>
                    </dt>
                    <dd dir="auto" className={f.kind === "amount" || f.kind === "number" || f.kind === "date" ? "t-mono" : undefined}>
                      {f.value}
                      {f.confidence !== null && (
                        <span className={`${styles.blockConf} t-mono t-micro`} dir="ltr">
                          {pct(f.confidence)}
                        </span>
                      )}
                    </dd>
                  </div>
                ))}
              </dl>
              {r.document.pages > 1 && <p className="t-small c-tertiary">{fmt(t.plate.pagesCount, { n: r.document.pages })}</p>}
            </Section>
          )}

          <Section label={t.plate.measurements} id={`${sid}-m`}>
            <table className={styles.spec}>
              <tbody>
                <tr>
                  <th scope="row">{t.plate.m.dimensions}</th>
                  <td dir="ltr">
                    {r.measurements.width}×{r.measurements.height}
                  </td>
                </tr>
                <tr>
                  <th scope="row">{t.plate.m.aspect}</th>
                  <td dir="ltr">{techNumber(r.measurements.aspect_ratio, 2)}</td>
                </tr>
                <tr>
                  <th scope="row">{t.plate.m.orientation}</th>
                  <td>{t.plate.orientations[r.measurements.orientation]}</td>
                </tr>
                <tr>
                  <th scope="row">{t.plate.m.brightness}</th>
                  <td dir="ltr">
                    <Meter value={r.measurements.mean_brightness} />
                  </td>
                </tr>
                <tr>
                  <th scope="row">{t.plate.m.contrast}</th>
                  <td dir="ltr">
                    <Meter value={r.measurements.contrast} />
                  </td>
                </tr>
                <tr>
                  <th scope="row">{t.plate.m.sharpness}</th>
                  <td dir="ltr">{r.measurements.sharpness === null ? "—" : <Meter value={r.measurements.sharpness} />}</td>
                </tr>
                {r.measurements.dominant_colors.length > 0 && (
                  <tr>
                    <th scope="row">{t.plate.m.colours}</th>
                    <td>
                      <ul className={styles.swatches}>
                        {r.measurements.dominant_colors.map((c) => (
                          <li key={c.hex} dir="ltr">
                            <span className={styles.swatch} style={{ background: c.hex }} aria-hidden="true" />
                            {c.hex.toUpperCase()} <span className="c-tertiary">{pct(c.ratio)}</span>
                          </li>
                        ))}
                      </ul>
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </Section>

          <Section label={t.plate.quality} id={`${sid}-q`}>
            {r.quality.low_light || r.quality.blurry || r.quality.low_resolution ? (
              <ul className={styles.flags}>
                {r.quality.low_light && <li>{t.plate.q.lowLight}</li>}
                {r.quality.blurry && <li>{t.plate.q.blurry}</li>}
                {r.quality.low_resolution && <li>{t.plate.q.lowResolution}</li>}
              </ul>
            ) : (
              <p className="t-small c-secondary">{t.plate.qualityGood}</p>
            )}
            {r.quality.ocr_mean_confidence !== null && (
              <p className="t-small c-secondary">
                {t.plate.q.ocrConfidence}:{" "}
                <span className="t-mono" dir="ltr">
                  {pct(r.quality.ocr_mean_confidence)}
                </span>
              </p>
            )}
            {r.quality.notes.length > 0 && (
              <ul className={styles.notes}>
                {r.quality.notes.map((n, i) => (
                  <li key={i} dir="auto">
                    {n}
                  </li>
                ))}
              </ul>
            )}
          </Section>

          {r.warnings.length > 0 && (
            <Section label={t.plate.warnings} id={`${sid}-w`}>
              <ul className={styles.warnings}>
                {r.warnings.map((w, i) => (
                  <li key={i} dir="auto">
                    {w}
                  </li>
                ))}
              </ul>
            </Section>
          )}

          {r.tags.length > 0 && (
            <Section label={t.plate.tags} id={`${sid}-tags`}>
              <ul className={styles.tagList}>
                {r.tags.map((tag) => (
                  <li key={tag} dir="auto">
                    {tag}
                  </li>
                ))}
              </ul>
            </Section>
          )}
        </>
      )}

      <footer className={styles.provenance}>
        <IrisMarkGlyph className={styles.voiceGlyph} />
        <span className="sr-only">{t.plate.provenance}: </span>
        <span className="t-mono t-micro" dir="ltr">
          {[analysis.provider.provider, analysis.provider.model, mode.toUpperCase()]
            .filter((v, i, all): v is string => !!v && all.findIndex((o) => o?.toLowerCase() === v.toLowerCase()) === i)
            .join(" · ")}
          {analysis.duration_ms !== null && ` · ${techNumber(analysis.duration_ms / 1000, 1)} s`}
        </span>
        <span className="t-mono t-micro c-tertiary" dir="ltr" lang={locale}>
          {analysis.language.toUpperCase()}
        </span>
      </footer>
      {tools && analysis.status === "completed" && <div className={styles.tools}>{tools}</div>}
    </article>
  );
}

function Meter({ value }: { value: number }) {
  const v = Math.max(0, Math.min(1, value));
  return (
    <span className={styles.meter}>
      <span className={styles.meterTrack} aria-hidden="true">
        <span className={styles.meterFill} style={{ inlineSize: `${v * 100}%` }} />
      </span>
      {techNumber(v, 2)}
    </span>
  );
}
