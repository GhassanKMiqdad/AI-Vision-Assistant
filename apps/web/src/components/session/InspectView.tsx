"use client";

import { useCallback, useEffect, useLayoutEffect, useRef, useState, type KeyboardEvent, type PointerEvent, type WheelEvent } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt } from "@/i18n/format";
import type { Region } from "@/lib/regions";
import { Icon } from "@/components/ui/Icon";
import { Overlays, PagePager } from "./SessionStage";
import styles from "./InspectView.module.css";

const MIN = 1;
const MAX = 8;
const STEP = 1.5;

interface View {
  scale: number;
  tx: number;
  ty: number;
}

/**
 * Inspect mode: zoom and pan the source with its regions. The image and its boxes live
 * in one transformed plane (`dir="ltr"`, physical left/top, transform-origin 0 0), so
 * boxes stay aligned through every zoom and pan, in both reading directions; the image
 * itself never mirrors.
 */
export function InspectView({
  open,
  onClose,
  src,
  alt,
  regions,
  activeId,
  onActive,
  sessionId,
  page,
  pageCount,
  onPage,
}: {
  open: boolean;
  onClose: () => void;
  src: string;
  alt: string;
  regions: Region[];
  activeId: string | null;
  onActive: (id: string | null) => void;
  sessionId: string;
  page: number;
  pageCount: number;
  onPage: (p: number) => void;
}) {
  const { t } = useI18n();
  const dialog = useRef<HTMLDialogElement>(null);
  const viewport = useRef<HTMLDivElement>(null);
  const opener = useRef<Element | null>(null);
  const [box, setBox] = useState({ w: 0, h: 0 });
  const [natural, setNatural] = useState<{ w: number; h: number } | null>(null);
  const [view, setView] = useState<View>({ scale: 1, tx: 0, ty: 0 });
  const pointers = useRef(new Map<number, { x: number; y: number }>());
  const pinch = useRef<{ dist: number; scale: number } | null>(null);
  const [showRegions, setShowRegions] = useState(true);

  useEffect(() => {
    const d = dialog.current;
    if (!d) return;
    if (open && !d.open) {
      opener.current = document.activeElement;
      if (typeof d.showModal === "function") d.showModal();
      else d.setAttribute("open", "");
    } else if (!open && d.open) {
      d.close();
      const el = opener.current as HTMLElement | null;
      if (el?.isConnected) el.focus();
    }
  }, [open]);

  useLayoutEffect(() => {
    if (!open) return;
    const el = viewport.current;
    if (!el) return;
    const measure = () => setBox({ w: el.clientWidth, h: el.clientHeight });
    measure();
    const ro = new ResizeObserver(measure);
    ro.observe(el);
    return () => ro.disconnect();
  }, [open]);

  // Fitted size at scale 1 ("contain"), centred.
  const ar = natural ? natural.w / natural.h : 4 / 3;
  const fitW = box.w && box.h ? Math.min(box.w, box.h * ar) : 0;
  const fitH = fitW / ar;
  const baseX = (box.w - fitW) / 2;
  const baseY = (box.h - fitH) / 2;

  const clamp = useCallback(
    (v: View): View => {
      const scale = Math.min(MAX, Math.max(MIN, v.scale));
      const w = fitW * scale;
      const h = fitH * scale;
      // Keep the plane covering the viewport where it can; centre it where it can't.
      const minX = Math.min(box.w - w - baseX, (box.w - w) / 2 - baseX);
      const maxX = Math.max(-baseX, (box.w - w) / 2 - baseX);
      const minY = Math.min(box.h - h - baseY, (box.h - h) / 2 - baseY);
      const maxY = Math.max(-baseY, (box.h - h) / 2 - baseY);
      return { scale, tx: Math.min(maxX, Math.max(minX, v.tx)), ty: Math.min(maxY, Math.max(minY, v.ty)) };
    },
    [box.w, box.h, fitW, fitH, baseX, baseY],
  );

  /** Zoom to `next` keeping the viewport point (px, py) fixed. */
  const zoomAt = useCallback(
    (next: number, px = box.w / 2, py = box.h / 2) => {
      setView((v) => {
        const s = Math.min(MAX, Math.max(MIN, next));
        const ox = px - baseX;
        const oy = py - baseY;
        return clamp({ scale: s, tx: ox - (ox - v.tx) * (s / v.scale), ty: oy - (oy - v.ty) * (s / v.scale) });
      });
    },
    [box.w, box.h, baseX, baseY, clamp],
  );

  const reset = () => setView({ scale: 1, tx: 0, ty: 0 });

  useEffect(() => {
    if (!open) return;
    const id = window.setTimeout(() => setView({ scale: 1, tx: 0, ty: 0 }), 0);
    return () => window.clearTimeout(id);
  }, [open, page]);

  const local = (e: { clientX: number; clientY: number }) => {
    const r = viewport.current!.getBoundingClientRect();
    return { x: e.clientX - r.left, y: e.clientY - r.top };
  };

  const onPointerDown = (e: PointerEvent<HTMLDivElement>) => {
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
    pointers.current.set(e.pointerId, local(e));
    if (pointers.current.size === 2) {
      const [a, b] = Array.from(pointers.current.values());
      pinch.current = { dist: Math.hypot(a.x - b.x, a.y - b.y), scale: view.scale };
    }
  };
  const onPointerMove = (e: PointerEvent<HTMLDivElement>) => {
    const prev = pointers.current.get(e.pointerId);
    if (!prev) return;
    const now = local(e);
    pointers.current.set(e.pointerId, now);
    if (pointers.current.size === 2 && pinch.current) {
      const [a, b] = Array.from(pointers.current.values());
      const dist = Math.hypot(a.x - b.x, a.y - b.y);
      zoomAt((pinch.current.scale * dist) / pinch.current.dist, (a.x + b.x) / 2, (a.y + b.y) / 2);
      return;
    }
    setView((v) => clamp({ ...v, tx: v.tx + now.x - prev.x, ty: v.ty + now.y - prev.y }));
  };
  const onPointerUp = (e: PointerEvent<HTMLDivElement>) => {
    pointers.current.delete(e.pointerId);
    if (pointers.current.size < 2) pinch.current = null;
  };
  const onWheel = (e: WheelEvent<HTMLDivElement>) => {
    const p = local(e);
    zoomAt(view.scale * Math.exp(-e.deltaY * 0.0015), p.x, p.y);
  };
  const onKey = (e: KeyboardEvent<HTMLDivElement>) => {
    const pan = 48;
    const map: Record<string, () => void> = {
      "+": () => zoomAt(view.scale * STEP),
      "=": () => zoomAt(view.scale * STEP),
      "-": () => zoomAt(view.scale / STEP),
      "0": reset,
      // Arrow keys move the view over the image in physical directions: images never mirror.
      ArrowLeft: () => setView((v) => clamp({ ...v, tx: v.tx + pan })),
      ArrowRight: () => setView((v) => clamp({ ...v, tx: v.tx - pan })),
      ArrowUp: () => setView((v) => clamp({ ...v, ty: v.ty + pan })),
      ArrowDown: () => setView((v) => clamp({ ...v, ty: v.ty - pan })),
    };
    const fn = map[e.key];
    if (fn) {
      e.preventDefault();
      fn();
    }
  };

  const pct = Math.round(view.scale * 100);

  return (
    <dialog
      ref={dialog}
      className={styles.dialog}
      aria-label={t.inspect.title}
      onCancel={(e) => {
        e.preventDefault();
        onClose();
      }}
      data-testid="inspect-view"
    >
      {open && (
        <div className={styles.inner}>
          <header className={styles.bar}>
            <h2 className={styles.title}>{t.inspect.title}</h2>
            <div className={styles.zoom} role="group" aria-label={t.inspect.zoomLabel}>
              <button type="button" onClick={() => zoomAt(view.scale / STEP)} disabled={view.scale <= MIN} aria-label={t.inspect.zoomOut} data-testid="zoom-out">
                <Icon name="zoomOut" size={20} />
              </button>
              <output className={`${styles.pct} t-mono`} dir="ltr" aria-live="polite" data-testid="zoom-level">
                {pct}%
              </output>
              <button type="button" onClick={() => zoomAt(view.scale * STEP)} disabled={view.scale >= MAX} aria-label={t.inspect.zoomIn} data-testid="zoom-in">
                <Icon name="zoomIn" size={20} />
              </button>
              <button type="button" onClick={reset} disabled={view.scale === 1} className={styles.text}>
                {t.inspect.reset}
              </button>
            </div>
            <label className={styles.toggle}>
              <input type="checkbox" checked={showRegions} onChange={(e) => setShowRegions(e.target.checked)} />
              {t.inspect.regions}
            </label>
            <button type="button" className={styles.close} onClick={onClose} aria-label={t.common.close} data-testid="inspect-close">
              <Icon name="close" size={20} />
            </button>
          </header>
          <div
            ref={viewport}
            className={styles.viewport}
            tabIndex={0}
            role="application"
            aria-roledescription={t.inspect.roledescription}
            aria-label={fmt(t.inspect.viewportLabel, { alt })}
            onPointerDown={onPointerDown}
            onPointerMove={onPointerMove}
            onPointerUp={onPointerUp}
            onPointerCancel={onPointerUp}
            onWheel={onWheel}
            onKeyDown={onKey}
            onDoubleClick={(e) => {
              const p = local(e);
              zoomAt(view.scale >= 2 ? 1 : view.scale * 2, p.x, p.y);
            }}
            data-testid="inspect-viewport"
          >
            <div
              className={styles.plane}
              dir="ltr"
              style={{
                width: fitW,
                height: fitH,
                transform: `translate(${baseX + view.tx}px, ${baseY + view.ty}px) scale(${view.scale})`,
                ["--inv" as string]: 1 / view.scale,
              }}
              data-testid="inspect-plane"
            >
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={src}
                alt={alt}
                className={styles.img}
                draggable={false}
                onLoad={(e) => setNatural({ w: e.currentTarget.naturalWidth, h: e.currentTarget.naturalHeight })}
                data-testid="inspect-img"
              />
              {showRegions && <Overlays regions={regions} activeId={activeId} onActive={onActive} className={styles.overlays} />}
            </div>
          </div>
          <footer className={styles.foot}>
            <PagePager sessionId={sessionId} page={page} pageCount={pageCount} onPage={onPage} thumbs={false} />
            <p className={styles.help}>{t.inspect.help}</p>
          </footer>
        </div>
      )}
    </dialog>
  );
}
