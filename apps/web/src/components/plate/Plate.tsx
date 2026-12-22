"use client";

import { useRef, useState, type ReactNode } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, pad2, techDate, techNumber } from "@/i18n/format";
import type { Analysis, TextBlock } from "@/lib/api/types";
import { errorMessage } from "@/lib/api/errors";
import { ApiError } from "@/lib/api/client";
import { extractedText, objectsPage, pageRanges, regionsFor } from "@/lib/regions";
import { ModeStamp } from "@/components/ui/Stamp";
import { Button } from "@/components/ui/Button";
import { ContentActions } from "@/components/ui/ContentActions";
import { Icon } from "@/components/ui/Icon";
import { Tabs, type TabDef } from "@/components/ui/Tabs";
import { IrisMarkGlyph } from "@/components/iris/IrisMarkGlyph";
import styles from "./Plate.module.css";

export interface PlateProps {
  analysis: Analysis;
  /** 1-based position of this plate in the session. */
  number: number;
  activeId?: string | null;
  /** The region chosen by focus or press (unlike `activeId`, which includes hover). */
  selectedId?: string | null;
  onActive?: (id: string | null) => void;
  onHover?: (id: string | null) => void;
  onRerun?: () => void;
  rerunning?: boolean;
  /** Plate-wide tools (export). Copy / read aloud sit next to the content they affect. */
  tools?: ReactNode;
  /** Documents: the session's source kind and page count, for the scope statement. */
  sourceKind?: "image" | "pdf";
  pageCount?: number | null;
  /** The page shown on the stage; text on other pages switches to it. */
  currentPage?: number;
  onPage?: (page: number) => void;
}

type TabKey = "summary" | "text" | "fields" | "details";

const pct = (v: number | null | undefined) => (v === null || v === undefined ? "—" : `${Math.round(v * 100)}%`);

/** How sure the engine says it is; low values are flagged, never hidden. */
const LOW_CONFIDENCE = 0.6;

export function Plate({
  analysis,
  number,
  activeId = null,
  selectedId = activeId,
  onActive,
  onHover,
  onRerun,
  rerunning,
  tools,
  sourceKind = "image",
  pageCount = null,
  currentPage,
  onPage,
}: PlateProps) {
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
  const hasText = !!r && (r.text_blocks.length > 0 || !!r.full_text || analysis.kind !== "describe");
  const hasFields = !!r?.document;
  // "Read text" opens on the text it was asked for; the summary only counts lines.
  const initial: TabKey = analysis.kind === "ocr" && r?.text_blocks.length ? "text" : r?.summary || r?.objects.length ? "summary" : hasFields && r?.document?.fields.length ? "fields" : hasText ? "text" : "summary";
  const [tab, setTab] = useState<TabKey>(initial);
  const objPage = objectsPage(analysis);
  const multiPage = sourceKind === "pdf" && (pageCount ?? 1) > 1;

  const pressedBefore = useRef<boolean | null>(null);

  const focusProps = (id: string, page?: number) =>
    located.has(id)
      ? {
          // `move`, not `enter`: scrolling under a resting pointer fires enter/leave
          // and must not steal the highlight from keyboard focus.
          onPointerMove: () => onHover?.(id),
          onPointerLeave: () => onHover?.(null),
          onPointerDown: () => {
            // Pressing also focuses (which activates): remember the state before it.
            pressedBefore.current = selectedId === id;
          },
          onFocus: () => onActive?.(id),
          onBlur: () => onActive?.(null),
          onClick: () => {
            if (page !== undefined && currentPage !== undefined && page !== currentPage) onPage?.(page);
            const wasOn = pressedBefore.current ?? selectedId === id;
            pressedBefore.current = null;
            onActive?.(wasOn ? null : id);
          },
          "aria-pressed": activeId === id,
        }
      : page !== undefined && currentPage !== undefined && page !== currentPage && onPage
        ? { onClick: () => onPage(page) }
        : {};

  const limitations: string[] = r
    ? [
        ...(r.quality.low_light ? [t.plate.q.lowLight] : []),
        ...(r.quality.blurry ? [t.plate.q.blurry] : []),
        ...(r.quality.low_resolution ? [t.plate.q.lowResolution] : []),
        ...r.warnings,
      ]
    : [];

  // Scope: what the model actually looked at, page by page. Basic mode makes no visual claim.
  const scope = (() => {
    if (!r || sourceKind !== "pdf") return null;
    const seen = mode === "basic" ? [] : r.visual_pages;
    const read = r.text_pages;
    const total = pageCount ?? r.document?.pages ?? null;
    const parts: string[] = [];
    if (seen.length) parts.push(fmt(seen.length === 1 ? t.plate.scope.sawOne : t.plate.scope.sawMany, { pages: pageRanges(seen) }));
    // A live description without pages predates the field: a model did look, but where was
    // not recorded, so say nothing about it rather than "no model looked".
    else if (!(mode === "live" && analysis.kind === "describe"))
      parts.push(mode === "basic" ? t.plate.scope.noModel : t.plate.scope.sawNone);
    if (read.length) parts.push(fmt(read.length === 1 ? t.plate.scope.readOne : t.plate.scope.readMany, { pages: pageRanges(read) }));
    else parts.push(t.plate.scope.readNone);
    if (total) parts.push(fmt(t.plate.scope.ofTotal, { n: total }));
    return parts.join(" ");
  })();

  const pagesOfText: number[] = r ? Array.from(new Set(r.text_blocks.map((b) => b.page ?? 1))).sort((a, b) => a - b) : [];
  const blocksByPage = (p: number) =>
    r ? r.text_blocks.map((b, i) => [b, i] as [TextBlock, number]).filter(([b]) => (b.page ?? 1) === p) : [];
  const ocrConf = r?.quality.ocr_mean_confidence ?? null;
  const pageLabel = (n: number) => fmt(t.pages.page, { n });

  const tabs: TabDef<TabKey>[] = [
    { key: "summary", label: t.plate.tabs.summary },
    ...(hasText ? [{ key: "text" as const, label: t.plate.tabs.text, badge: r?.text_blocks.length || undefined }] : []),
    ...(hasFields ? [{ key: "fields" as const, label: t.plate.tabs.fields, badge: r?.document?.fields.length || undefined }] : []),
    { key: "details", label: t.plate.tabs.details },
  ];

  const provenance = [analysis.provider.provider, analysis.provider.model, mode.toUpperCase()]
    .filter((v, i, all): v is string => !!v && all.findIndex((o) => o?.toLowerCase() === v.toLowerCase()) === i)
    .join(" · ");

  return (
    <article className={styles.plate} aria-labelledby={`${sid}-title`} data-mode={mode} data-testid="plate">
      <header className={styles.head}>
        <p className={styles.kicker}>
          <span className={`${styles.plateNo} t-mono`} dir="ltr">
            {plateNo}
          </span>
          <span className={styles.kickerDate}>
            <bdi dir="ltr">{techDate(analysis.created_at)}</bdi>
          </span>
        </p>
        <div className={styles.titleRow}>
          <h2 id={`${sid}-title`} className={`t-display-m ${styles.title}`}>
            {title}
          </h2>
          {mode === "live" ? (
            <span className={styles.liveChip} data-testid="mode-live">
              <IrisMarkGlyph size={14} />
              {analysis.provider.provider === "tesseract" ? t.plate.modeOcr : t.plate.modeLive}
            </span>
          ) : (
            <ModeStamp mode={mode} className={styles.stamp} />
          )}
        </div>
        {mode !== "live" && (
          <p className={styles.modeNote} data-mode={mode}>
            {mode === "basic" ? t.plate.basicNote : t.plate.demoNote}
          </p>
        )}
        {scope && (
          <p className={styles.scope} data-testid="plate-scope">
            <Icon name="file" size={16} />
            <span>{scope}</span>
          </p>
        )}
        {tools && analysis.status === "completed" && <div className={styles.tools}>{tools}</div>}
      </header>

      {analysis.status === "failed" || !r ? (
        <div className={styles.failed} role="alert">
          <p className="t-title">{t.plate.failed}</p>
          <p className="c-secondary">
            {errorMessage(
              t,
              analysis.error
                ? new ApiError({
                    status: 0,
                    code: analysis.error.code,
                    message: analysis.error.message,
                    details: (analysis.error.details as Record<string, unknown> | null) ?? null,
                  })
                : null,
            )}
          </p>
          {onRerun && (
            <div>
              <Button variant="quiet" icon="retry" onClick={onRerun} busy={rerunning} disabled={rerunning}>
                {t.plate.rerun}
              </Button>
            </div>
          )}
        </div>
      ) : (
        <>
          {limitations.length > 0 && (
            <section className={styles.limits} aria-labelledby={`${sid}-w`} data-testid="limitations">
              <h3 id={`${sid}-w`} className={styles.limitsTitle}>
                <Icon name="info" />
                {t.plate.warnings}
              </h3>
              <ul>
                {limitations.map((w, i) => (
                  <li key={i} dir="auto">
                    {w}
                  </li>
                ))}
              </ul>
            </section>
          )}

          <Tabs<TabKey>
            label={t.plate.tabsLabel}
            tabs={tabs}
            active={tabs.some((x) => x.key === tab) ? tab : "summary"}
            onChange={setTab}
            panels={{
              summary: (
                <>
                  <section className={styles.section} aria-labelledby={`${sid}-reading`}>
                    <h3 id={`${sid}-reading`} className="sr-only">
                      {t.plate.reading}
                    </h3>
                    {r.summary ? (
                      <>
                        <p className={styles.reading} dir="auto" lang={analysis.language}>
                          {r.summary}
                        </p>
                        <ContentActions text={r.summary} lang={analysis.language} label={t.plate.reading} />
                      </>
                    ) : (
                      <p className="c-secondary">{analysis.kind === "describe" ? t.plate.noSummary : t.plate.noSummaryText}</p>
                    )}
                  </section>

                  {r.objects.length > 0 && (
                    <section className={styles.section} aria-labelledby={`${sid}-ann`}>
                      <h3 id={`${sid}-ann`} className={styles.sectionLabel}>
                        {t.plate.annotations}
                      </h3>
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
                                {...focusProps(id, has && objPage !== null && multiPage ? objPage : undefined)}
                              >
                                <span className={`${styles.marker} t-mono`} aria-hidden="true">
                                  {i + 1}
                                </span>
                                <span className={styles.annLabel} dir="auto">
                                  <span className="sr-only">{i + 1}. </span>
                                  {o.label}
                                </span>
                                <span className={styles.annWhere}>
                                  {has ? t.plate.located : t.plate.notLocated}
                                  {o.confidence !== null && (
                                    <>
                                      {" · "}
                                      <span dir="ltr" className="t-mono">
                                        {pct(o.confidence)}
                                      </span>
                                    </>
                                  )}
                                </span>
                              </button>
                            </li>
                          );
                        })}
                      </ol>
                      {located.size > 0 && <p className={styles.hint}>{t.plate.annotationHint}</p>}
                    </section>
                  )}

                  {r.tags.length > 0 && (
                    <section className={styles.section} aria-labelledby={`${sid}-tags`}>
                      <h3 id={`${sid}-tags`} className={styles.sectionLabel}>
                        {t.plate.tags}
                      </h3>
                      <ul className={styles.tagList}>
                        {r.tags.map((tag) => (
                          <li key={tag} dir="auto">
                            {tag}
                          </li>
                        ))}
                      </ul>
                    </section>
                  )}
                </>
              ),
              text: (
                <section className={styles.section} aria-labelledby={`${sid}-text`}>
                  <div className={styles.sectionHead}>
                    <h3 id={`${sid}-text`} className={styles.sectionLabel}>
                      {t.plate.textBlocks}
                    </h3>
                    {ocrConf !== null && (
                      <p className={styles.conf}>
                        {t.plate.q.ocrConfidence}:{" "}
                        <span className="t-mono" dir="ltr">
                          {pct(ocrConf)}
                        </span>
                      </p>
                    )}
                  </div>
                  {r.text_blocks.length > 0 ? (
                    <>
                      {pagesOfText.map((p) => (
                        <div key={p} className={styles.textPage} data-testid="text-page" data-page={p}>
                          {multiPage && (
                            <h4 className={styles.pageHead}>
                              {onPage && currentPage !== undefined ? (
                                <button
                                  type="button"
                                  className={styles.pageLink}
                                  aria-current={currentPage === p ? "page" : undefined}
                                  onClick={() => onPage(p)}
                                >
                                  <Icon name="file" size={16} />
                                  {pageLabel(p)}
                                  {currentPage === p && <span className={styles.shown}>{t.pages.shown}</span>}
                                </button>
                              ) : (
                                pageLabel(p)
                              )}
                            </h4>
                          )}
                          <ol className={styles.textBlocks} dir={contentDir} data-testid="text-blocks">
                            {blocksByPage(p).map(([b, i]) => {
                              const id = `t${i}`;
                              const low = b.confidence !== null && b.confidence < LOW_CONFIDENCE;
                              return (
                                <li key={id}>
                                  <button
                                    type="button"
                                    className={styles.textBlock}
                                    data-active={activeId === id || undefined}
                                    data-located={located.has(id) || undefined}
                                    data-low={low || undefined}
                                    {...focusProps(id, p)}
                                  >
                                    <span
                                      className={styles.blockText}
                                      dir="auto"
                                      lang={b.language === "mixed" || !b.language ? undefined : b.language}
                                    >
                                      {b.text}
                                    </span>
                                    <span className={`${styles.blockConf} t-mono`} dir="ltr">
                                      {pct(b.confidence)}
                                    </span>
                                  </button>
                                </li>
                              );
                            })}
                          </ol>
                        </div>
                      ))}
                      <p className={styles.hint}>{t.plate.confidenceNote}</p>
                    </>
                  ) : r.full_text ? (
                    <p className={styles.fullText} dir="auto">
                      {r.full_text}
                    </p>
                  ) : (
                    <p className="c-secondary">{t.plate.noText}</p>
                  )}
                  {(r.text_blocks.length > 0 || r.full_text) && (
                    <ContentActions text={extractedText(analysis, pageLabel)} lang={analysis.language} label={t.plate.textBlocks} />
                  )}
                </section>
              ),
              fields: (
                <section className={styles.section} aria-labelledby={`${sid}-fields`}>
                  <h3 id={`${sid}-fields`} className={styles.sectionLabel}>
                    {t.plate.fields}
                  </h3>
                  {r.document && r.document.fields.length > 0 ? (
                    <dl className={styles.fields}>
                      {r.document.fields.map((f, i) => (
                        <div key={i} className={styles.field} data-low={(f.confidence !== null && f.confidence < LOW_CONFIDENCE) || undefined}>
                          <dt>
                            <span dir="auto">{f.key}</span>
                            <span className={styles.fieldKind}>{t.plate.fieldKinds[f.kind]}</span>
                          </dt>
                          <dd>
                            <span
                              dir="auto"
                              className={f.kind === "amount" || f.kind === "number" || f.kind === "date" ? "t-mono" : undefined}
                            >
                              {f.value}
                            </span>
                            {f.confidence !== null && (
                              <span className={`${styles.blockConf} t-mono`} dir="ltr">
                                {pct(f.confidence)}
                              </span>
                            )}
                          </dd>
                        </div>
                      ))}
                    </dl>
                  ) : (
                    <p className="c-secondary">{t.plate.noFields}</p>
                  )}
                  <p className={styles.hint}>{t.plate.confidenceNote}</p>
                </section>
              ),
              details: (
                <>
                  <section className={styles.section} aria-labelledby={`${sid}-prov`}>
                    <h3 id={`${sid}-prov`} className={styles.sectionLabel}>
                      {t.plate.provenance}
                    </h3>
                    <p className={styles.provenance}>
                      <IrisMarkGlyph className={styles.voiceGlyph} />
                      <span className="t-mono" dir="ltr">
                        {provenance}
                        {analysis.duration_ms !== null && ` · ${techNumber(analysis.duration_ms / 1000, 1)} s`}
                      </span>
                      <span className="t-mono c-secondary" dir="ltr" lang={locale}>
                        {analysis.language.toUpperCase()}
                      </span>
                    </p>
                  </section>
                  <section className={styles.section} aria-labelledby={`${sid}-m`}>
                    <h3 id={`${sid}-m`} className={styles.sectionLabel}>
                      {t.plate.measurements}
                    </h3>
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
                                    {c.hex.toUpperCase()} <span className="c-secondary">{pct(c.ratio)}</span>
                                  </li>
                                ))}
                              </ul>
                            </td>
                          </tr>
                        )}
                      </tbody>
                    </table>
                  </section>
                  <section className={styles.section} aria-labelledby={`${sid}-q`}>
                    <h3 id={`${sid}-q`} className={styles.sectionLabel}>
                      {t.plate.quality}
                    </h3>
                    {limitations.length === 0 && <p className="c-secondary">{t.plate.qualityGood}</p>}
                    {r.quality.notes.length > 0 && (
                      <ul className={styles.notes}>
                        {r.quality.notes.map((n, i) => (
                          <li key={i} dir="auto">
                            {n}
                          </li>
                        ))}
                      </ul>
                    )}
                    {ocrConf !== null && (
                      <p className="c-secondary">
                        {t.plate.q.ocrConfidence}:{" "}
                        <span className="t-mono" dir="ltr">
                          {pct(ocrConf)}
                        </span>
                      </p>
                    )}
                  </section>
                </>
              ),
            }}
          />
        </>
      )}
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
