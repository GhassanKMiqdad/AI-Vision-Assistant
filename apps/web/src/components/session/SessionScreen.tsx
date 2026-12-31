"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useCallback, useEffect, useMemo, useState } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, pad2 } from "@/i18n/format";
import { api, imageUrl, pageImageUrl } from "@/lib/api/endpoints";
import { isApiError } from "@/lib/api/client";
import { errorMessage } from "@/lib/api/errors";
import type { AnalysisKind, CapabilityMode, SessionDetail, SessionSummary, UpdateSessionRequest } from "@/lib/api/types";
import { regionsFor } from "@/lib/regions";
import { peekSession, takeSession } from "@/lib/sessionCache";
import { emitSessionEvent } from "@/lib/sessionEvents";
import type { IrisState } from "@/lib/iris";
import { useCapabilities } from "@/components/providers/CapabilitiesProvider";
import { useNotifier } from "@/components/providers/Notifier";
import { useReportIris } from "@/components/shell/IrisStateContext";
import { Iris } from "@/components/iris/Iris";
import { Button } from "@/components/ui/Button";
import { Dialog } from "@/components/ui/Dialog";
import { Icon } from "@/components/ui/Icon";
import { Viewfinder } from "@/components/stage/Viewfinder";
import { Plate } from "@/components/plate/Plate";
import { PlateTools } from "@/components/plate/PlateTools";
import { Interview } from "@/components/interview/Interview";
import { SessionStage, type StageLayer, type StageView } from "./SessionStage";
import { SessionHeader } from "./SessionHeader";
import { InspectView } from "./InspectView";
import styles from "./SessionScreen.module.css";

type Load =
  | { status: "loading" }
  | { status: "ready"; session: SessionDetail }
  | { status: "error"; error: unknown };

const KINDS: AnalysisKind[] = ["describe", "ocr", "document"];

function toSummary(s: SessionDetail): SessionSummary {
  const { image: _i, analyses: _a, messages: _m, ...rest } = s;
  void _i;
  void _a;
  void _m;
  return rest;
}

export function SessionScreen({ id }: { id: string }) {
  const { t, locale } = useI18n();
  const router = useRouter();
  const { notify, announce } = useNotifier();
  const { capabilities, limits } = useCapabilities();

  // A session just created on the workspace renders in the same commit as the navigation.
  const [handoff] = useState(() => (typeof window === "undefined" ? undefined : peekSession(id)));
  const [load, setLoad] = useState<Load>(() =>
    handoff ? { status: "ready", session: handoff.detail } : { status: "loading" },
  );
  const [attempt, setAttempt] = useState(0);
  const [running, setRunning] = useState<AnalysisKind | null>(null);
  const [flash, setFlash] = useState<IrisState | null>(null);
  const [selected, setSelected] = useState<number | null>(null);
  // Focus/selection and hover are separate: a pointer leaving never clears what the keyboard selected.
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [hoverId, setHoverId] = useState<string | null>(null);
  const activeId = hoverId ?? selectedId;
  const clearActive = useCallback(() => {
    setSelectedId(null);
    setHoverId(null);
  }, []);
  const [view, setView] = useState<StageView>("flat");
  const [layer, setLayer] = useState<StageLayer>("all");
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [deleting, setDeleting] = useState(false);
  const [asking, setAsking] = useState(false);
  const [agentBusy, setAgentBusy] = useState(false);
  const [localSrc, setLocalSrc] = useState<string | null>(handoff?.objectUrl ?? null);
  const [page, setPage] = useState(1);
  const [inspecting, setInspecting] = useState(false);
  const [collapsed, setCollapsed] = useState(false);

  useEffect(() => {
    const url = takeSession(id)?.objectUrl ?? null;
    // Revoke lazily: the image may still be painting during the exit transition.
    return () => {
      if (url) window.setTimeout(() => URL.revokeObjectURL(url), 60_000);
    };
  }, [id]);

  useEffect(() => {
    if (handoff && attempt === 0) return;
    const ctrl = new AbortController();
    api
      .getSession(id, ctrl.signal)
      .then((session) => setLoad({ status: "ready", session }))
      .catch((error: unknown) => {
        if (!ctrl.signal.aborted) setLoad({ status: "error", error });
      });
    return () => ctrl.abort();
  }, [id, attempt, handoff]);

  const irisState: IrisState = running || asking || agentBusy ? "analysing" : (flash ?? "resolved");
  useReportIris(load.status === "ready" ? irisState : load.status === "error" ? "error" : "idle");

  useEffect(() => {
    if (!flash) return;
    const tm = window.setTimeout(() => setFlash(null), 1400);
    return () => window.clearTimeout(tm);
  }, [flash]);

  const session = load.status === "ready" ? load.session : null;
  const analyses = useMemo(() => session?.analyses ?? [], [session]);
  const plateIndex = selected ?? analyses.length - 1;
  const plate = plateIndex >= 0 ? analyses[plateIndex] : undefined;
  const regions = useMemo(() => regionsFor(plate, page), [plate, page]);
  const pageCount = Math.max(1, session?.image.page_count ?? 1);
  const goPage = useCallback(
    (n: number) => {
      setPage(Math.min(pageCount, Math.max(1, n)));
      clearActive();
    },
    [pageCount, clearActive],
  );

  const patchSession = useCallback((fn: (s: SessionDetail) => SessionDetail) => {
    setLoad((l) => (l.status === "ready" ? { status: "ready", session: fn(l.session) } : l));
  }, []);

  const modeFor = (kind: AnalysisKind): CapabilityMode | null => {
    if (!capabilities) return null;
    if (kind === "describe") return capabilities.vision.mode;
    if (kind === "ocr") return capabilities.ocr.mode;
    return capabilities.ocr.mode === "unavailable" && capabilities.vision.mode === "unavailable"
      ? "unavailable"
      : capabilities.ocr.mode;
  };

  const analyse = async (kind: AnalysisKind) => {
    if (running || !session) return;
    const kindLabel = t.session.actions[kind];
    setRunning(kind);
    clearActive();
    announce(fmt(t.session.analysing, { kind: kindLabel }));
    try {
      const analysis = await api.createAnalysis(session.id, kind, locale);
      patchSession((s) => ({ ...s, analyses: [...s.analyses, analysis], analysis_count: s.analysis_count + 1 }));
      setSelected(null);
      if (analysis.status === "failed") {
        setFlash("error");
        announce(fmt(t.session.analysisFailed, { kind: kindLabel }));
      } else {
        setFlash("resolved");
        announce(fmt(t.session.analysisReady, { n: analyses.length + 1, kind: kindLabel }));
      }
    } catch (e) {
      setFlash("error");
      const msg = `${fmt(t.session.analysisFailed, { kind: kindLabel })} ${errorMessage(t, e)}`;
      notify(msg, "danger");
      announce(msg);
    } finally {
      setRunning(null);
    }
  };

  /** After an agent run: its tools may have added analyses, tags or a new title. */
  const refreshAfterAgent = async () => {
    try {
      const fresh = await api.getSession(id);
      const before = session;
      const changed =
        !!before &&
        (fresh.analysis_count !== before.analysis_count ||
          fresh.title !== before.title ||
          fresh.tags.join("\u0000") !== before.tags.join("\u0000"));
      setLoad({ status: "ready", session: fresh });
      emitSessionEvent({ type: "updated", summary: toSummary(fresh) });
      if (changed) {
        setSelected(null);
        notify(t.agent.sessionUpdated, "success");
      }
    } catch {
      /* the interview already shows the answer; the next load picks up the rest */
    }
  };

  const update = async (patch: UpdateSessionRequest): Promise<boolean> => {
    try {
      const summary = await api.updateSession(id, patch);
      patchSession((s) => ({ ...s, ...summary }));
      emitSessionEvent({ type: "updated", summary });
      notify(t.session.saved, "success");
      return true;
    } catch (e) {
      notify(errorMessage(t, e), "danger");
      return false;
    }
  };

  const remove = async () => {
    setDeleting(true);
    try {
      await api.deleteSession(id);
      emitSessionEvent({ type: "deleted", id });
      notify(t.session.deleted, "success");
      setConfirmDelete(false);
      router.push(`/${locale}/history`);
    } catch (e) {
      notify(errorMessage(t, e), "danger");
      setDeleting(false);
    }
  };

  if (load.status !== "ready" || !session) {
    const loadError = load.status === "error" ? load.error : null;
    const notFound = isApiError(loadError) && loadError.status === 404;
    return (
      <div className={styles.page}>
        <section className={styles.stage} aria-label={t.stage.label}>
          <Viewfinder className={styles.placeholderFrame} tone={load.status === "error" ? "danger" : "neutral"}>
            <div className={styles.placeholder}>
              <Iris state={load.status === "error" ? "error" : "idle"} size={96} />
            </div>
          </Viewfinder>
        </section>
        <section className={styles.reading}>
          {load.status === "loading" ? (
            <p className={`${styles.status} t-micro`} role="status">
              {t.session.loading}
            </p>
          ) : (
            <div className={styles.errorBlock} role="alert">
              <h1 className="t-display-m">{notFound ? t.session.notFound : t.session.loadFailed}</h1>
              {!notFound && <p className="c-secondary">{errorMessage(t, loadError)}</p>}
              <div className={styles.errorActions}>
                {!notFound && (
                  <Button variant="quiet" icon="retry" onClick={() => { setLoad({ status: "loading" }); setAttempt((a) => a + 1); }}>
                    {t.common.retry}
                  </Button>
                )}
                <Link href={`/${locale}/history`} className={styles.back}>
                  <Icon name="arrow" className={styles.backIcon} />
                  {t.session.back}
                </Link>
              </div>
            </div>
          )}
        </section>
      </div>
    );
  }

  const src = page === 1 ? (localSrc ?? imageUrl(session.id)) : pageImageUrl(session.id, page, "preview");
  const title = session.title || t.common.untitled;
  const alt = pageCount > 1 ? fmt(t.stage.pageAlt, { title, n: page, total: pageCount }) : fmt(t.stage.imageAlt, { title });
  const showPlate = (analysisId: string) => {
    const i = analyses.findIndex((a) => a.id === analysisId);
    if (i < 0) return;
    setSelected(i);
    clearActive();
    window.setTimeout(() => document.getElementById("session-plates")?.scrollIntoView({ block: "start" }), 0);
  };

  return (
    <div className={styles.page}>
      <div className={styles.headCell}>
        <SessionHeader session={session} onUpdate={update} onDelete={() => setConfirmDelete(true)} />
      </div>

      <section className={styles.stage} aria-label={t.stage.label}>
        <SessionStage
          sessionId={session.id}
          src={src}
          title={title}
          image={session.image}
          regions={regions}
          activeId={activeId}
          onActive={setHoverId}
          analysing={!!running || agentBusy}
          view={view}
          onView={setView}
          layer={layer}
          onLayer={setLayer}
          onImageError={() => {
            if (localSrc) setLocalSrc(null);
          }}
          page={page}
          pageCount={pageCount}
          onPage={goPage}
          onInspect={() => setInspecting(true)}
          collapsed={collapsed}
          onCollapsed={setCollapsed}
        />
      </section>

      <section className={styles.reading} aria-labelledby="session-plates">
        <div className={styles.actionBar} role="group" aria-label={t.session.actionsLabel}>
          {KINDS.map((kind) => {
            const mode = modeFor(kind);
            const off = mode === "unavailable";
            return (
              <button
                key={kind}
                type="button"
                className={styles.action}
                onClick={() => void analyse(kind)}
                disabled={!!running || off || agentBusy}
                aria-busy={running === kind || undefined}
                aria-describedby={`hint-${kind}`}
                data-running={running === kind || undefined}
                data-testid={`action-${kind}`}
              >
                <span className={styles.actionIcon} aria-hidden="true">
                  {running === kind ? <Iris state="analysing" size={22} /> : <Icon name={kind === "describe" ? "eye" : "file"} size={20} />}
                </span>
                <span className={styles.actionName}>{t.session.actions[kind]}</span>
                <span id={`hint-${kind}`} className={styles.actionHint}>
                  {off ? t.session.unavailable : t.session.actionHints[kind]}
                </span>
                {mode && mode !== "live" && !off && (
                  <span className={styles.actionMode} data-mode={mode}>
                    {t.capabilities.modes[mode]}
                  </span>
                )}
              </button>
            );
          })}
        </div>

        <h2 id="session-plates" className="sr-only">
          {t.session.platesLabel}
        </h2>
        {analyses.length > 1 && (
          <nav className={styles.plateIndex} aria-label={t.session.platesLabel}>
            <ol>
              {analyses.map((a, i) => (
                <li key={a.id}>
                  <button
                    type="button"
                    aria-current={i === plateIndex ? "true" : undefined}
                    onClick={() => {
                      setSelected(i);
                      clearActive();
                    }}
                  >
                    <span className="t-mono" dir="ltr">
                      PL. {pad2(i + 1)}
                    </span>
                    <span className={styles.plateKind}>{t.session.actions[a.kind]}</span>
                  </button>
                </li>
              ))}
            </ol>
          </nav>
        )}

        {plate ? (
          <Plate
            key={plate.id}
            analysis={plate}
            number={plateIndex + 1}
            activeId={activeId}
            selectedId={selectedId}
            onActive={setSelectedId}
            onHover={setHoverId}
            onRerun={() => void analyse(plate.kind)}
            rerunning={running === plate.kind}
            tools={<PlateTools analysis={plate} sessionId={session.id} />}
            sourceKind={session.source_kind}
            pageCount={session.image.page_count}
            currentPage={page}
            onPage={goPage}
          />
        ) : (
          <div className={styles.noPlates}>
            <p className="t-title">{t.session.noPlatesTitle}</p>
            <p className="c-secondary">{t.session.noPlatesLede}</p>
          </div>
        )}

        <Interview
          sessionId={session.id}
          messages={session.messages}
          analyses={analyses}
          onShowPlate={showPlate}
          maxChars={limits.max_question_chars}
          onPendingChange={setAsking}
          agentMode={capabilities ? (capabilities.agent?.mode ?? "unavailable") : null}
          onAgentBusy={setAgentBusy}
          onAgentSettled={refreshAfterAgent}
          onExchange={(u, a) =>
            patchSession((s) => ({ ...s, messages: [...s.messages, u, a], message_count: s.message_count + 2 }))
          }
        />
      </section>

      <InspectView
        open={inspecting}
        onClose={() => setInspecting(false)}
        src={src}
        alt={alt}
        regions={regions}
        activeId={activeId}
        onActive={setHoverId}
        sessionId={session.id}
        page={page}
        pageCount={pageCount}
        onPage={goPage}
      />

      <Dialog
        open={confirmDelete}
        onClose={() => setConfirmDelete(false)}
        title={t.session.deleteTitle}
        alert
        actions={
          <>
            <Button variant="ghost" onClick={() => setConfirmDelete(false)}>
              {t.common.cancel}
            </Button>
            <Button variant="danger" icon="trash" busy={deleting} disabled={deleting} onClick={() => void remove()}>
              {t.session.deleteConfirm}
            </Button>
          </>
        }
      >
        <p>{t.session.deleteBody}</p>
      </Dialog>
    </div>
  );
}
