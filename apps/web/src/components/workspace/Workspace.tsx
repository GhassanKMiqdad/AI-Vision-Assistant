"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { startTransition, useCallback, useEffect, useId, useRef, useState, ViewTransition } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, formatBytes, techDate, catalogueCode } from "@/i18n/format";
import { api, imageUrl } from "@/lib/api/endpoints";
import { errorMessage } from "@/lib/api/errors";
import type { SessionSummary } from "@/lib/api/types";
import { acceptAttribute, effectiveMime, typesLabel, validateUpload, type UploadIssue } from "@/lib/upload";
import { primeSession } from "@/lib/sessionCache";
import { APERTURE, fNumber, type IrisState } from "@/lib/iris";
import { useCapabilities } from "@/components/providers/CapabilitiesProvider";
import { useNotifier } from "@/components/providers/Notifier";
import { useIrisContext, useReportIris } from "@/components/shell/IrisStateContext";
import { IrisHero } from "@/components/iris/IrisHero";
import { Button } from "@/components/ui/Button";
import { Icon } from "@/components/ui/Icon";
import { MetaStrip, Viewfinder } from "@/components/stage/Viewfinder";
import { InstrumentStatus } from "./InstrumentStatus";
import { CameraModal } from "./CameraModal";
import styles from "./Workspace.module.css";

type Phase = "idle" | "armed" | "uploading" | "error";
interface Placed {
  url: string | null;
  name: string;
  mime: string;
  size: number;
  width?: number;
  height?: number;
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
  const [error, setError] = useState<string | null>(null);
  const [cameraOpen, setCameraOpen] = useState(false);
  const fileInput = useRef<HTMLInputElement>(null);
  const captureInput = useRef<HTMLInputElement>(null);
  const dragDepth = useRef(0);
  const busy = useRef(false);
  const limitsId = useId();
  const errorId = useId();

  const irisState: IrisState =
    phase === "armed" ? "armed" : phase === "uploading" ? "ingest" : phase === "error" ? "error" : "idle";
  useReportIris(irisState);
  useEffect(() => () => setHeroReceded(false), [setHeroReceded]);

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
        setError(msg);
        setPhase("error");
        announce(msg);
        return;
      }
      busy.current = true;
      setError(null);
      const mime = effectiveMime(file);
      const url = mime.startsWith("image/") ? URL.createObjectURL(file) : null;
      // Shutter: the image takes the stage and the hero recedes into the header mark.
      startTransition(() => {
        setPlaced({ url, name: file.name, mime, size: file.size });
        setPhase("uploading");
        setHeroReceded(true);
      });
      announce(t.workspace.uploading);
      try {
        const detail = await api.createSession(file, { language: locale });
        primeSession(detail, url);
        announce(t.workspace.uploaded);
        router.push(`/${locale}/s/${detail.id}`);
      } catch (e) {
        busy.current = false;
        if (url) URL.revokeObjectURL(url);
        const msg = `${t.workspace.uploadFailed} ${errorMessage(t, e)}`;
        startTransition(() => {
          setPlaced(null);
          setHeroReceded(false);
          setPhase("error");
          setError(msg);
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
      void accept(list[0]);
    },
    [accept],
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

  const types = typesLabel(limits.accepted_mime_types);

  return (
    <div className={styles.page} data-phase={phase}>
      <section className={styles.stage} aria-label={t.workspace.stageLabel}>
        <Viewfinder className={styles.frame} active={phase === "armed"} tone={phase === "error" ? "danger" : "neutral"}>
          {placed ? (
            <div className={styles.placed}>
              {placed.url ? (
                <ViewTransition name="stage-image" share="stage-morph" default="none">
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img
                    src={placed.url}
                    alt=""
                    className={styles.placedImage}
                    onLoad={(e) => {
                      const img = e.currentTarget;
                      setPlaced((p) => (p ? { ...p, width: img.naturalWidth, height: img.naturalHeight } : p));
                    }}
                  />
                </ViewTransition>
              ) : (
                <div className={styles.docGlyph} aria-hidden="true">
                  <span className="t-mono t-micro">PDF</span>
                </div>
              )}
              <p className={styles.placing} role="status">
                <span className={styles.scanline} aria-hidden="true" />
                {t.workspace.uploading}
              </p>
            </div>
          ) : (
            <button
              type="button"
              className={styles.drop}
              aria-describedby={error ? `${limitsId} ${errorId}` : limitsId}
              onClick={() => fileInput.current?.click()}
            >
              <ViewTransition name="iris-mark" share="iris-recede" default="none">
                <span className={styles.irisWrap}>
                  <IrisHero state={irisState} className={styles.iris} />
                </span>
              </ViewTransition>
              <span className={`${styles.cue} t-micro`}>
                {phase === "armed" ? t.workspace.dropArmed : t.workspace.dropCue}
              </span>
              <span className="sr-only">{t.workspace.dropLabel}</span>
            </button>
          )}
        </Viewfinder>
        <MetaStrip
          className={styles.meta}
          items={
            placed
              ? [
                  placed.width && placed.height ? `${placed.width}×${placed.height}` : null,
                  formatBytes(placed.size),
                  placed.mime.split("/")[1]?.toUpperCase(),
                  "UPLOADING",
                ]
              : [
                  `APERTURE ${fNumber(APERTURE[irisState])}`,
                  `STATE ${irisState.toUpperCase()}`,
                  `MAX ${formatBytes(limits.max_upload_bytes)}`,
                  types.replace(/, /g, " "),
                ]
          }
        />
      </section>

      <section className={styles.reading} aria-labelledby="workspace-title">
        <p className={`${styles.eyebrow} t-micro`}>
          <span className="t-mono" dir="ltr">
            PL. 000
          </span>
          <span aria-hidden="true" className={styles.rule} />
          {t.workspace.eyebrow}
        </p>
        <h1 id="workspace-title" className={`t-display-xl ${styles.title}`}>
          {t.workspace.title}
        </h1>
        <p className={`t-body-l ${styles.lede}`}>{t.workspace.lede}</p>

        <ol className={styles.verbs}>
          {t.workspace.verbs.map((v, i) => (
            <li key={v.name}>
              <span className={`${styles.verbN} t-mono`} dir="ltr">
                0{i + 1}
              </span>
              <span className={styles.verbName}>{v.name}</span>
              <span className={styles.verbDesc}>{v.desc}</span>
            </li>
          ))}
        </ol>

        <div className={styles.actions}>
          <Button variant="primary" size="l" icon="upload" onClick={() => fileInput.current?.click()} disabled={phase === "uploading"}>
            {t.workspace.choose}
          </Button>
          <Button variant="quiet" size="l" icon="camera" onClick={openCamera} disabled={phase === "uploading"}>
            {t.workspace.camera}
          </Button>
        </div>
        <p id={limitsId} className={`${styles.hint} t-small`}>
          {t.workspace.pasteHint} {t.workspace.limitsLead}{" "}
          <bdi dir="ltr" className="t-mono" style={{ whiteSpace: "nowrap" }}>
            {formatBytes(limits.max_upload_bytes)} · {types}
          </bdi>
        </p>
        {error && (
          <p id={errorId} className={styles.error} role="alert">
            <Icon name="warn" />
            {error}
          </p>
        )}

        <InstrumentStatus />
        <RecentPlates />
      </section>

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
        ref={captureInput}
        type="file"
        accept="image/*"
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
      .then((p) => setState({ status: "ready", items: p.items }))
      .catch(() => {
        if (!ctrl.signal.aborted) setState({ status: "error", items: [] });
      });
    return () => ctrl.abort();
  }, []);

  if (state.status !== "ready" || state.items.length === 0) return null;
  return (
    <section className={styles.recent} aria-labelledby="recent-title">
      <div className={styles.recentHead}>
        <h2 id="recent-title" className="t-micro c-tertiary">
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
              <span className={`${styles.recentNo} t-mono t-micro`} dir="ltr">
                № {catalogueCode(s.id)}
              </span>
              <span className={styles.recentTitle} dir="auto">
                {s.title || t.common.untitled}
              </span>
              <span className={`${styles.recentDate} t-mono t-micro`} dir="ltr">
                {techDate(s.updated_at, false)}
              </span>
            </Link>
          </li>
        ))}
      </ol>
    </section>
  );
}
