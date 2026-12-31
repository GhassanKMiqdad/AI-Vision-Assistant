"use client";

import { useState, ViewTransition, type CSSProperties } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, formatBytes } from "@/i18n/format";
import type { ImageAsset } from "@/lib/api/types";
import { pageImageUrl } from "@/lib/api/endpoints";
import type { Region } from "@/lib/regions";
import { useReducedMotion } from "@/lib/prefs";
import { MetaStrip, Viewfinder } from "@/components/stage/Viewfinder";
import { Icon } from "@/components/ui/Icon";
import styles from "./SessionStage.module.css";

export type StageView = "flat" | "exploded";
export type StageLayer = "all" | "source" | "perception" | "text";

interface Props {
  sessionId: string;
  src: string;
  title: string;
  image: ImageAsset;
  /** Regions of the page being shown. */
  regions: Region[];
  activeId: string | null;
  onActive: (id: string | null) => void;
  analysing: boolean;
  view: StageView;
  onView: (v: StageView) => void;
  layer: StageLayer;
  onLayer: (l: StageLayer) => void;
  onImageError?: () => void;
  /** Documents: 1-based page on the stage, and how many there are. */
  page: number;
  pageCount: number;
  onPage: (page: number) => void;
  onInspect: () => void;
  /** Phones: the source preview can be folded away to give the reading room. */
  collapsed: boolean;
  onCollapsed: (c: boolean) => void;
}

/*
 * Image space never mirrors: overlay geometry uses physical left/top on purpose,
 * because boxes are normalised to the image's own top-left origin.
 */
export function boxStyle(r: Region): CSSProperties {
  return {
    left: `${r.box.x * 100}%`,
    top: `${r.box.y * 100}%`,
    width: `${r.box.w * 100}%`,
    height: `${r.box.h * 100}%`,
  };
}

export function Overlays({
  regions,
  activeId,
  onActive,
  only,
  showText,
  className,
}: {
  regions: Region[];
  activeId: string | null;
  onActive?: (id: string | null) => void;
  only?: Region["layer"];
  showText?: boolean;
  className?: string;
}) {
  const shown = only ? regions.filter((r) => r.layer === only) : regions;
  if (!shown.length) return null;
  return (
    <div className={[styles.overlays, className].filter(Boolean).join(" ")} aria-hidden="true" data-testid="region-overlays">
      {shown.map((r) => (
        <div
          key={r.id}
          className={styles.region}
          data-layer={r.layer}
          data-active={activeId === r.id || undefined}
          data-region={r.id}
          style={boxStyle(r)}
          onPointerMove={onActive ? () => onActive(r.id) : undefined}
          onPointerLeave={onActive ? () => onActive(null) : undefined}
        >
          <span className={`${styles.tag} t-mono`}>{r.layer === "text" ? `T${r.n}` : r.n}</span>
          {showText && r.layer === "text" && (
            <span className={styles.regionText} dir="auto">
              {r.label}
            </span>
          )}
        </div>
      ))}
    </div>
  );
}

/** Ink: a leader line drawn from the active region towards the Reading column. */
function Leader({ region }: { region: Region | undefined }) {
  const { dir } = useI18n();
  if (!region) return null;
  const cy = (region.box.y + region.box.h / 2) * 100;
  // Reading sits at the inline end: right in LTR, left in RTL (layout, not image, direction).
  const toRight = dir === "ltr";
  const x1 = toRight ? (region.box.x + region.box.w) * 100 : region.box.x * 100;
  const x2 = toRight ? 104 : -4;
  return (
    <svg className={styles.leader} viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true" key={region.id}>
      <line x1={x1} y1={cy} x2={x2} y2={cy} pathLength={1} />
    </svg>
  );
}

export function PagePager({
  sessionId,
  page,
  pageCount,
  onPage,
  thumbs = true,
}: {
  sessionId: string;
  page: number;
  pageCount: number;
  onPage: (p: number) => void;
  thumbs?: boolean;
}) {
  const { t } = useI18n();
  if (pageCount <= 1) return null;
  const pages = Array.from({ length: pageCount }, (_, i) => i + 1);
  return (
    <nav className={styles.pager} aria-label={t.pages.navLabel} data-testid="page-nav">
      <div className={styles.pagerRow}>
        <button
          type="button"
          className={styles.pagerBtn}
          onClick={() => onPage(page - 1)}
          disabled={page <= 1}
          aria-label={t.pages.previous}
        >
          <Icon name="chevron" className={styles.prev} />
        </button>
        <p className={styles.pagerLabel} aria-live="polite" data-testid="page-label">
          {fmt(t.pages.of, { n: page, total: pageCount })}
        </p>
        <button
          type="button"
          className={styles.pagerBtn}
          onClick={() => onPage(page + 1)}
          disabled={page >= pageCount}
          aria-label={t.pages.next}
        >
          <Icon name="chevron" />
        </button>
      </div>
      {thumbs && (
        <ol className={styles.thumbs}>
          {pages.map((p) => (
            <li key={p}>
              <button
                type="button"
                className={styles.thumb}
                aria-current={p === page ? "page" : undefined}
                aria-label={fmt(t.pages.page, { n: p })}
                onClick={() => onPage(p)}
                data-testid="page-thumb"
              >
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src={pageImageUrl(sessionId, p, "thumb")} alt="" loading="lazy" draggable={false} />
                <span className={`${styles.thumbN} t-mono`} dir="ltr" aria-hidden="true">
                  {p}
                </span>
              </button>
            </li>
          ))}
        </ol>
      )}
    </nav>
  );
}

export function SessionStage(p: Props) {
  const { t } = useI18n();
  const reduced = useReducedMotion();
  const [natural, setNatural] = useState<{ src: string; w: number; h: number } | null>(null);
  const { width, height } = p.image;
  // Other pages may have their own proportions: use the loaded image's own size.
  const ar = natural && natural.src === p.src ? natural.w / natural.h : width > 0 && height > 0 ? width / height : 4 / 3;
  const active = p.regions.find((r) => r.id === p.activeId);
  const perception = p.regions.filter((r) => r.layer === "perception").length;
  const text = p.regions.filter((r) => r.layer === "text").length;
  const exploded = p.view === "exploded";
  const layers: { key: Exclude<StageLayer, "all">; label: string; count: number | null }[] = [
    { key: "source", label: t.stage.layers.source, count: null },
    { key: "perception", label: t.stage.layers.perception, count: perception },
    { key: "text", label: t.stage.layers.text, count: text },
  ];
  const isPdf = p.pageCount > 1 || p.image.original_mime_type === "application/pdf";
  const alt =
    p.pageCount > 1
      ? fmt(t.stage.pageAlt, { title: p.title, n: p.page, total: p.pageCount })
      : fmt(t.stage.imageAlt, { title: p.title });

  const img = (
    // eslint-disable-next-line @next/next/no-img-element
    <img
      key={p.src}
      src={p.src}
      alt={alt}
      className={styles.img}
      draggable={false}
      onError={p.onImageError}
      onLoad={(e) => {
        const el = e.currentTarget;
        if (el.naturalWidth && el.naturalHeight) setNatural({ src: p.src, w: el.naturalWidth, h: el.naturalHeight });
      }}
    />
  );

  return (
    <div className={styles.stage} data-collapsed={p.collapsed || undefined}>
      <div className={styles.sourceBar}>
        <p className={styles.sourceLabel}>
          <Icon name={isPdf ? "file" : "image"} />
          <span>{isPdf ? t.stage.sourcePdf : t.stage.sourceImage}</span>
          {p.pageCount > 1 && (
            <span className={styles.sourcePage}>{fmt(t.pages.of, { n: p.page, total: p.pageCount })}</span>
          )}
        </p>
        <button
          type="button"
          className={styles.collapse}
          aria-expanded={!p.collapsed}
          aria-controls="stage-body"
          onClick={() => p.onCollapsed(!p.collapsed)}
          data-testid="stage-toggle"
        >
          {p.collapsed ? t.stage.show : t.stage.hide}
          <Icon name="chevronDown" className={styles.collapseIcon} />
        </button>
      </div>

      <div id="stage-body" className={styles.body} hidden={p.collapsed}>
        <Viewfinder className={styles.frame} active={p.analysing}>
          {!exploded ? (
            <div className={styles.imgBox} style={{ ["--ar" as string]: ar }} data-analysing={p.analysing || undefined}>
              <ViewTransition name="stage-image" share="stage-morph" default="none">
                {img}
              </ViewTransition>
              <Overlays regions={p.regions} activeId={p.activeId} onActive={p.onActive} />
              <Leader region={active} />
              {p.analysing && (
                <span className={styles.scanTrack} aria-hidden="true">
                  <span className={styles.scan} />
                </span>
              )}
            </div>
          ) : (
            <div className={styles.scene} data-flat={reduced || undefined} data-layer={p.layer} data-testid="exploded-view">
              <div className={styles.stack} style={{ ["--ar" as string]: ar }}>
                <div className={styles.layer} data-layer="source" data-dim={p.layer !== "all" && p.layer !== "source" ? "" : undefined}>
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img src={p.src} alt="" className={styles.img} draggable={false} />
                  <span className={`${styles.layerTag} t-mono t-micro`}>01 · SOURCE</span>
                </div>
                <div className={styles.layer} data-layer="perception" data-dim={p.layer !== "all" && p.layer !== "perception" ? "" : undefined}>
                  <Overlays regions={p.regions} activeId={p.activeId} onActive={p.onActive} only="perception" />
                  <span className={`${styles.layerTag} t-mono t-micro`}>02 · PERCEPTION · {perception}</span>
                </div>
                <div className={styles.layer} data-layer="text" data-dim={p.layer !== "all" && p.layer !== "text" ? "" : undefined}>
                  <Overlays regions={p.regions} activeId={p.activeId} onActive={p.onActive} only="text" showText />
                  <span className={`${styles.layerTag} t-mono t-micro`}>03 · TEXT · {text}</span>
                </div>
              </div>
            </div>
          )}
        </Viewfinder>

        <div className={styles.under}>
          <PagePager sessionId={p.sessionId} page={p.page} pageCount={p.pageCount} onPage={p.onPage} />
          <div className={styles.controls}>
            <button type="button" className={styles.inspect} onClick={p.onInspect} data-testid="inspect">
              <Icon name="zoomIn" />
              {t.inspect.open}
            </button>
            <div className={styles.segmented} role="group" aria-label={t.stage.view}>
              <button type="button" aria-pressed={!exploded} onClick={() => p.onView("flat")}>
                {t.stage.flat}
              </button>
              <button type="button" aria-pressed={exploded} onClick={() => p.onView("exploded")} data-testid="explode">
                <Icon name="layers" size={14} />
                {t.stage.exploded}
              </button>
            </div>
          </div>
          {exploded && (
            <div className={styles.layerPicker} role="group" aria-label={t.stage.layersLabel}>
              {[{ key: "all" as const, label: t.stage.layers.all, count: null }, ...layers].map((l) => (
                <button key={l.key} type="button" aria-pressed={p.layer === l.key} onClick={() => p.onLayer(l.key)} className={styles.layerBtn}>
                  {l.label}
                  {l.count !== null && <span className="t-mono"> {l.count}</span>}
                </button>
              ))}
            </div>
          )}
          {exploded && <p className={styles.hint}>{t.stage.explodedHint}</p>}
          <MetaStrip
            className={styles.meta}
            items={[
              `${width}×${height}`,
              formatBytes(p.image.size_bytes),
              (p.image.original_mime_type.split("/")[1] ?? "").toUpperCase(),
              p.image.page_count ? `${p.image.page_count} PP` : null,
              p.image.exif_stripped ? "NO EXIF" : null,
              p.regions.length ? `${p.regions.length} REGIONS` : "NO REGIONS",
            ]}
          />
        </div>
      </div>
    </div>
  );
}
