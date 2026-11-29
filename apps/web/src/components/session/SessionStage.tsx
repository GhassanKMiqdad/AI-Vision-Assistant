"use client";

import { ViewTransition, type CSSProperties } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, formatBytes } from "@/i18n/format";
import type { ImageAsset } from "@/lib/api/types";
import type { Region } from "@/lib/regions";
import { useReducedMotion } from "@/lib/prefs";
import { MetaStrip, Viewfinder } from "@/components/stage/Viewfinder";
import { Icon } from "@/components/ui/Icon";
import styles from "./SessionStage.module.css";

export type StageView = "flat" | "exploded";
export type StageLayer = "all" | "source" | "perception" | "text";

interface Props {
  src: string;
  title: string;
  image: ImageAsset;
  regions: Region[];
  activeId: string | null;
  onActive: (id: string | null) => void;
  analysing: boolean;
  view: StageView;
  onView: (v: StageView) => void;
  layer: StageLayer;
  onLayer: (l: StageLayer) => void;
  onImageError?: () => void;
}

/*
 * Image space never mirrors: overlay geometry uses physical left/top on purpose,
 * because boxes are normalised to the image's own top-left origin.
 */
function boxStyle(r: Region): CSSProperties {
  return {
    left: `${r.box.x * 100}%`,
    top: `${r.box.y * 100}%`,
    width: `${r.box.w * 100}%`,
    height: `${r.box.h * 100}%`,
  };
}

function Overlays({
  regions,
  activeId,
  onActive,
  only,
  showText,
}: {
  regions: Region[];
  activeId: string | null;
  onActive: (id: string | null) => void;
  only?: Region["layer"];
  showText?: boolean;
}) {
  const shown = only ? regions.filter((r) => r.layer === only) : regions;
  if (!shown.length) return null;
  return (
    <div className={styles.overlays} aria-hidden="true" data-testid="region-overlays">
      {shown.map((r) => (
        <div
          key={r.id}
          className={styles.region}
          data-layer={r.layer}
          data-active={activeId === r.id || undefined}
          data-region={r.id}
          style={boxStyle(r)}
          onPointerEnter={() => onActive(r.id)}
          onPointerLeave={() => onActive(null)}
        >
          <span className={`${styles.tag} t-mono`}>{r.layer === "text" ? `T${r.n}` : r.n}</span>
          {showText && r.layer === "text" && <span className={styles.regionText} dir="auto">{r.label}</span>}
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

export function SessionStage(p: Props) {
  const { t } = useI18n();
  const reduced = useReducedMotion();
  const { width, height } = p.image;
  const ar = width > 0 && height > 0 ? width / height : 4 / 3;
  const active = p.regions.find((r) => r.id === p.activeId);
  const perception = p.regions.filter((r) => r.layer === "perception").length;
  const text = p.regions.filter((r) => r.layer === "text").length;
  const exploded = p.view === "exploded";
  const layers: { key: Exclude<StageLayer, "all">; label: string; count: number | null }[] = [
    { key: "source", label: t.stage.layers.source, count: null },
    { key: "perception", label: t.stage.layers.perception, count: perception },
    { key: "text", label: t.stage.layers.text, count: text },
  ];

  const img = (
    // eslint-disable-next-line @next/next/no-img-element
    <img
      src={p.src}
      alt={fmt(t.stage.imageAlt, { title: p.title })}
      className={styles.img}
      draggable={false}
      onError={p.onImageError}
    />
  );

  return (
    <div className={styles.stage}>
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
          <div
            className={styles.scene}
            data-flat={reduced || undefined}
            data-layer={p.layer}
            data-testid="exploded-view"
          >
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
        <MetaStrip
          items={[
            `${width}×${height}`,
            formatBytes(p.image.size_bytes),
            (p.image.original_mime_type.split("/")[1] ?? "").toUpperCase(),
            p.image.page_count ? fmt(t.stage.pages, { n: p.image.page_count }) : null,
            ar > 1.05 ? "LANDSCAPE" : ar < 0.95 ? "PORTRAIT" : "SQUARE",
            p.image.exif_stripped ? "EXIF ✕" : null,
            p.regions.length ? fmt(t.stage.regionCount, { n: p.regions.length }) : t.stage.noRegions,
          ]}
        />
        <div className={styles.controls}>
          <div className={styles.segmented} role="group" aria-label={t.stage.view}>
            <button type="button" aria-pressed={!exploded} onClick={() => p.onView("flat")}>
              {t.stage.flat}
            </button>
            <button type="button" aria-pressed={exploded} onClick={() => p.onView("exploded")} data-testid="explode">
              <Icon name="layers" size={14} />
              {t.stage.exploded}
            </button>
          </div>
          {exploded && (
            <div className={styles.layerPicker} role="group" aria-label={t.stage.layersLabel}>
              {[{ key: "all" as const, label: t.stage.layers.all, count: null }, ...layers].map((l) => (
                <button
                  key={l.key}
                  type="button"
                  aria-pressed={p.layer === l.key}
                  onClick={() => p.onLayer(l.key)}
                  className={styles.layerBtn}
                >
                  {l.label}
                  {l.count !== null && <span className="t-mono"> {l.count}</span>}
                </button>
              ))}
            </div>
          )}
        </div>
        {exploded && <p className={`${styles.hint} t-small`}>{t.stage.explodedHint}</p>}
      </div>
    </div>
  );
}
