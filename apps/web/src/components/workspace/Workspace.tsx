"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { startTransition, useCallback, useEffect, useId, useRef, useState, ViewTransition } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, formatBytes, techDate } from "@/i18n/format";
import { api, imageUrl } from "@/lib/api/endpoints";
import { isApiError } from "@/lib/api/client";
import { errorMessage } from "@/lib/api/errors";
import { uploadSession, type UploadProgress } from "@/lib/api/uploadSession";
import type { SessionSummary } from "@/lib/api/types";
import { acceptAttribute, effectiveMime, typesLabel, validateUpload, type UploadIssue } from "@/lib/upload";
import { primeSession } from "@/lib/sessionCache";
import { emitSessionEvent, onSessionEvent } from "@/lib/sessionEvents";
import type { IrisState } from "@/lib/iris";
import { useCapabilities } from "@/components/providers/CapabilitiesProvider";
import { useNotifier } from "@/components/providers/Notifier";
import { useIrisContext, useReportIris } from "@/components/shell/IrisStateContext";
import { IrisHero } from "@/components/iris/IrisHero";
import { Button } from "@/components/ui/Button";
import { Icon } from "@/components/ui/Icon";
import { Viewfinder } from "@/components/stage/Viewfinder";
import { InstrumentStatus } from "./InstrumentStatus";
import { CameraModal } from "./CameraModal";
import styles from "./Workspace.module.css";

type Phase = "idle" | "armed" | "uploading" | "error";
interface Placed {
  file: File;
  url: string | null;
  mime: string;
  progress: UploadProgress;
}

function isTouchDevice(): boolean {
  return typeof window !== "undefined" && window.matchMedia("(pointer: coarse)").matches;
}

export function Workspace() {
  const { t, locale } = useI18n();
  const router = useRouter();
  const { limits } = useCapabilities();
  const { announce } = useNotifier();
  const { setHeroReceded } = useIrisContext();
  const [phase, setPhase] = useState<Phase>("idle");
  const [placed, setPlaced] = useState<Placed | null>(null);
  const [error, setError] = useState<{ message: string; file: File | null } | null>(null);
  const [cameraOpen, setCameraOpen] = useState(false);
  const fileInput = useRef<HTMLInputElement>(null);
  const pdfInput = useRef<HTMLInputElement>(null);
  const captureInput = useRef<HTMLInputElement>(null);
  const dragDepth = useRef(0);
  const busy = useRef(false);
  const upload = useRef<AbortController | null>(null);
  const limitsId = useId();
  const errorId = useId();
  const progressId = useId();

  const irisState: IrisState =
    phase === "armed" ? "armed" : phase === "uploading" ? "ingest" : phase === "error" ? "error" : "idle";
  useReportIris(irisState);
  useEffect(() => () => setHeroReceded(false), [setHeroReceded]);
  // Leaving the page cancels an upload in flight.
  useEffect(() => () => upload.current?.abort(), []);

  const acceptsPdf = limits.accepted_mime_types.includes("application/pdf");
  const imageTypes = limits.accepted_mime_types.filter((m) => m.startsWith("image/"));

  const issueText = useCallback(
    (issue: UploadIssue) => {
      const types = typesLabel(limits.accepted_mime_types);
      if (issue.kind === "empty") return t.validation.empty;
      if (issue.kind === "type") return fmt(t.validation.type, { types });
      return fmt(t.validation.size, { size: formatBytes(issue.size), limit: formatBytes(issue.limit) });
    },
    [limits.accepted_mime_types, t],
  );

  const accept = useCallback(
    async (file: File) => {
      if (busy.current) return;
      const issue = validateUpload(file, limits);
      if (issue) {
        const msg = issueText(issue);
        setError({ message: msg, file: null });
        setPhase("error");
        announce(msg);
        return;
      }
      busy.current = true;
      setError(null);
      const mime = effectiveMime(file);
      const url = mime.startsWith("image/") ? URL.createObjectURL(file) : null;
      const ctrl = new AbortController();
      upload.current = ctrl;
      // Shutter: the image takes the stage and the hero recedes into the header mark.
      startTransition(() => {
        setPlaced({ file, url, mime, progress: { loaded: 0, total: file.size, sent: false } });
        setPhase("uploading");
        setHeroReceded(true);
      });
      announce(t.workspace.uploading);
      try {
        const detail = await uploadSession(file, {
          language: locale,
          signal: ctrl.signal,
          onProgress: (progress) => setPlaced((p) => (p ? { ...p, progress } : p)),
        });
        primeSession(detail, url, file.size);
        const { image: _i, analyses: _a, messages: _m, ...summary } = detail;
        void _i;
        void _a;
        void _m;
        emitSessionEvent({ type: "created", summary });
        announce(t.workspace.uploaded);
        router.push(`/${locale}/s/${detail.id}`);
      } catch (e) {
        busy.current = false;
        upload.current = null;
        if (url) URL.revokeObjectURL(url);
        const cancelled = isApiError(e) && e.code === "aborted";
        const msg = cancelled ? t.workspace.cancelled : `${t.workspace.uploadFailed} ${errorMessage(t, e)}`;
        startTransition(() => {
          setPlaced(null);
          setHeroReceded(false);
          setPhase(cancelled ? "idle" : "error");
          setError(cancelled ? null : { message: msg, file });
        });
        announce(msg);
      }
    },
    [announce, issueText, limits, locale, router, setHeroReceded, t],
  );

  const takeFiles = useCallback(
    (files: FileList | File[] | null | undefined) => {
      const list = files ? Array.from(files) : [];
      if (!list.length) return;
      if (list.length > 1) announce(t.validation.multiple);
      void accept(list[0]);
    },
    [accept, announce, t.validation.multiple],
  );

  // Drag anywhere on the page arms the iris; drop anywhere places the image.
  useEffect(() => {
    const hasFiles = (e: DragEvent) => Array.from(e.dataTransfer?.types ?? []).includes("Files");
    const onEnter = (e: DragEvent) => {
      if (!hasFiles(e) || busy.current) return;
      e.preventDefault();
      dragDepth.current += 1;
      setPhase("armed");
    };
    const onOver = (e: DragEvent) => {
      if (!hasFiles(e)) return;
      e.preventDefault();
      if (e.dataTransfer) e.dataTransfer.dropEffect = "copy";
    };
    const onLeave = (e: DragEvent) => {
      if (!hasFiles(e)) return;
      dragDepth.current = Math.max(0, dragDepth.current - 1);
      if (dragDepth.current === 0) setPhase((p) => (p === "armed" ? "idle" : p));
    };
    const onDrop = (e: DragEvent) => {
      if (!hasFiles(e)) return;
      e.preventDefault();
      dragDepth.current = 0;
      setPhase((p) => (p === "armed" ? "idle" : p));
      takeFiles(e.dataTransfer?.files);
    };
    const onPaste = (e: ClipboardEvent) => {
      const target = e.target as HTMLElement | null;
      if (target && (target.tagName === "INPUT" || target.tagName === "TEXTAREA" || target.isContentEditable)) return;
      const files = Array.from(e.clipboardData?.files ?? []);
      if (files.length) {
        e.preventDefault();
        takeFiles(files);
      }
    };
    window.addEventListener("dragenter", onEnter);
    window.addEventListener("dragover", onOver);
    window.addEventListener("dragleave", onLeave);
    window.addEventListener("drop", onDrop);
    window.addEventListener("paste", onPaste);
    return () => {
      window.removeEventListener("dragenter", onEnter);
      window.removeEventListener("dragover", onOver);
      window.removeEventListener("dragleave", onLeave);
      window.removeEventListener("drop", onDrop);
      window.removeEventListener("paste", onPaste);
    };
  }, [takeFiles]);

  const openCamera = () => {
    const canStream = typeof navigator !== "undefined" && !!navigator.mediaDevices?.getUserMedia;
    if (isTouchDevice() || !canStream) captureInput.current?.click();
    else setCameraOpen(true);
  };

  const uploading = phase === "uploading";
  const types = typesLabel(limits.accepted_mime_types);
  const p = placed?.progress;
  const pct = p && p.total ? Math.min(100, Math.round((p.loaded / p.total) * 100)) : null;

  return (
    <div className={styles.page} data-phase={phase}>
      <section className={styles.intro} aria-labelledby="workspace-title">
        <h1 id="workspace-title" className={`${styles.title} t-display-l`}>
          {t.workspace.title}
        </h1>
        <p className={styles.lede}>{t.workspace.lede}</p>
      </section>

      <section className={styles.panel} aria-label={t.workspace.actionsLabel} data-testid="upload-panel">
        {!uploading ? (
          <>
            <div className={styles.actions}>
              <Button
                variant="primary"
                size="l"
                icon="image"
                className={styles.primary}
                onClick={() => fileInput.current?.click()}
                aria-describedby={limitsId}
                data-testid="action-choose"
              >
                {t.workspace.choose}
              </Button>
              <Button variant="tonal" size="l" icon="camera" onClick={openCamera} data-testid="action-capture">
                {t.workspace.camera}
              </Button>
              {acceptsPdf && (
                <Button variant="tonal" size="l" icon="file" onClick={() => pdfInput.current?.click()} data-testid="action-pdf">
                  {t.workspace.pdf}
                </Button>
              )}
            </div>
            <p id={limitsId} className={styles.limits}>
              <span>
                {t.workspace.limitsLead}{" "}
                <bdi dir="ltr" className={styles.limitsValue}>
                  {types}
                </bdi>
              </span>
              <span>
                {t.workspace.maxSize}{" "}
                <bdi dir="ltr" className={styles.limitsValue}>
                  {formatBytes(limits.max_upload_bytes)}
                </bdi>
              </span>
              {acceptsPdf && <span>{fmt(t.workspace.maxPages, { n: limits.max_pdf_pages })}</span>}
            </p>
            <p className={styles.pasteHint}>{t.workspace.pasteHint}</p>
          </>
        ) : (
          <div className={styles.progress} data-testid="upload-progress">
            <div className={styles.progressHead}>
              {placed?.url ? (
                // eslint-disable-next-line @next/next/no-img-element
                <img src={placed.url} alt="" className={styles.progressThumb} />
              ) : (
                <span className={styles.progressThumb} data-doc aria-hidden="true">
                  <Icon name="file" size={20} />
                </span>
              )}
              <div className={styles.progressText}>
                <p className={styles.progressName} dir="auto">
                  {placed?.file.name}
                </p>
                <p className={styles.progressStatus} role="status" id={progressId}>
                  {p?.sent
                    ? t.workspace.processing
                    : p?.total
                      ? fmt(t.workspace.progress, { loaded: formatBytes(p.loaded), total: formatBytes(p.total) })
                      : t.workspace.uploading}
                </p>
              </div>
              <span className={`${styles.pct} t-mono`} dir="ltr" aria-hidden="true">
                {pct !== null && !p?.sent ? `${pct}%` : ""}
              </span>
            </div>
            {/* Real bytes only: indeterminate when the browser can't report a total, and while the server works. */}
            <progress
              className={styles.bar}
              aria-labelledby={progressId}
              {...(p?.total && !p.sent ? { value: p.loaded, max: p.total } : {})}
              data-testid="upload-bar"
            />
            <div>
              <Button
                variant="quiet"
                icon="close"
                onClick={() => upload.current?.abort()}
                disabled={!!p?.sent}
                data-testid="upload-cancel"
              >
                {t.workspace.cancel}
              </Button>
            </div>
          </div>
        )}
        {error && (
          <div id={errorId} className={styles.error} role="alert">
            <p>
              <Icon name="warn" />
              <span>{error.message}</span>
            </p>
            {error.file && (
              <Button variant="quiet" icon="retry" onClick={() => error.file && void accept(error.file)} data-testid="upload-retry">
                {t.common.retry}
              </Button>
            )}
          </div>
        )}
      </section>

      <section className={styles.stage} aria-label={t.workspace.stageLabel}>
        <Viewfinder className={styles.frame} active={phase === "armed"} tone={phase === "error" ? "danger" : "neutral"}>
          {placed ? (
            <div className={styles.placed}>
              {placed.url ? (
                <ViewTransition name="stage-image" share="stage-morph" default="none">
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img src={placed.url} alt="" className={styles.placedImage} />
                </ViewTransition>
              ) : (
                <div className={styles.docGlyph} aria-hidden="true">
                  <span className="t-mono t-micro">PDF</span>
                </div>
              )}
            </div>
          ) : (
            <button
              type="button"
              className={styles.drop}
              aria-describedby={error ? `${limitsId} ${errorId}` : limitsId}
              onClick={() => fileInput.current?.click()}
              tabIndex={-1}
            >
              <ViewTransition name="iris-mark" share="iris-recede" default="none">
                <span className={styles.irisWrap}>
                  <IrisHero state={irisState} className={styles.iris} />
                </span>
              </ViewTransition>
              <span className={styles.cue}>{phase === "armed" ? t.workspace.dropArmed : t.workspace.dropCue}</span>
              <span className="sr-only">{t.workspace.dropLabel}</span>
            </button>
          )}
        </Viewfinder>
      </section>

      <div className={styles.side}>
        <RecentPlates />
        <InstrumentStatus />
      </div>

      <input
        ref={fileInput}
        type="file"
        accept={acceptAttribute(limits.accepted_mime_types)}
        className="sr-only"
        tabIndex={-1}
        aria-hidden="true"
        data-testid="file-input"
        onChange={(e) => {
          takeFiles(e.currentTarget.files);
          e.currentTarget.value = "";
        }}
      />
      <input
        ref={pdfInput}
        type="file"
        accept="application/pdf"
        className="sr-only"
        tabIndex={-1}
        aria-hidden="true"
        data-testid="pdf-input"
        onChange={(e) => {
          takeFiles(e.currentTarget.files);
          e.currentTarget.value = "";
        }}
      />
      <input
        ref={captureInput}
        type="file"
        accept={imageTypes.length ? imageTypes.join(",") : "image/*"}
        capture="environment"
        className="sr-only"
        tabIndex={-1}
        aria-hidden="true"
        onChange={(e) => {
          takeFiles(e.currentTarget.files);
          e.currentTarget.value = "";
        }}
      />
      <CameraModal
        open={cameraOpen}
        onClose={() => setCameraOpen(false)}
        onCapture={(file) => {
          setCameraOpen(false);
          void accept(file);
        }}
      />
    </div>
  );
}

function RecentPlates() {
  const { t, locale } = useI18n();
  const [state, setState] = useState<{ status: "loading" | "ready" | "error"; items: SessionSummary[] }>({
    status: "loading",
    items: [],
  });
  useEffect(() => {
    const ctrl = new AbortController();
    api
      .listSessions({ limit: 3 }, ctrl.signal)
      .then((p) => {
        if (!ctrl.signal.aborted) setState({ status: "ready", items: p.items });
      })
      .catch(() => {
        if (!ctrl.signal.aborted) setState({ status: "error", items: [] });
      });
    const off = onSessionEvent((e) => {
      if (e.type === "deleted") setState((s) => ({ ...s, items: s.items.filter((x) => x.id !== e.id) }));
      if (e.type === "updated")
        setState((s) => ({ ...s, items: s.items.map((x) => (x.id === e.summary.id ? { ...x, ...e.summary } : x)) }));
    });
    return () => {
      ctrl.abort();
      off();
    };
  }, []);

  if (state.status !== "ready" || state.items.length === 0) return null;
  return (
    <section className={styles.recent} aria-labelledby="recent-title">
      <div className={styles.recentHead}>
        <h2 id="recent-title" className={styles.sideTitle}>
          {t.workspace.recent}
        </h2>
        <Link href={`/${locale}/history`} className={styles.recentAll}>
          {t.workspace.viewAll}
          <Icon name="arrow" size={14} />
        </Link>
      </div>
      <ol>
        {state.items.map((s) => (
          <li key={s.id}>
            <Link href={`/${locale}/s/${s.id}`} className={styles.recentRow}>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={imageUrl(s.id, "thumb")} alt="" className={styles.recentThumb} loading="lazy" />
              <span className={styles.recentText}>
                <span className={styles.recentTitle} dir="auto">
                  {s.title || t.common.untitled}
                </span>
                <span className={styles.recentMeta}>
                  {s.source_kind === "pdf" ? t.archive.kindPdf : t.archive.kindImage} ·{" "}
                  <bdi dir="ltr">{techDate(s.updated_at, false)}</bdi>
                </span>
              </span>
              <Icon name="chevron" size={16} className={styles.recentChevron} />
            </Link>
          </li>
        ))}
      </ol>
    </section>
  );
}
