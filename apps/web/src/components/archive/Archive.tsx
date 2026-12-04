"use client";

import Link from "next/link";
import { useEffect, useMemo, useState } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { catalogueCode, fmt, plural, techDate } from "@/i18n/format";
import { api, imageUrl } from "@/lib/api/endpoints";
import { errorMessage } from "@/lib/api/errors";
import type { SessionSummary } from "@/lib/api/types";
import { useNotifier } from "@/components/providers/Notifier";
import { Iris } from "@/components/iris/Iris";
import { Button } from "@/components/ui/Button";
import { Dialog } from "@/components/ui/Dialog";
import { Icon } from "@/components/ui/Icon";
import styles from "./Archive.module.css";

const PAGE = 20;

type ListState =
  | { status: "loading"; items: SessionSummary[]; cursor: null }
  | { status: "ready"; items: SessionSummary[]; cursor: string | null }
  | { status: "error"; items: SessionSummary[]; cursor: null; error: unknown };

function useDebounced<T>(value: T, ms: number): T {
  const [v, setV] = useState(value);
  useEffect(() => {
    const id = window.setTimeout(() => setV(value), ms);
    return () => window.clearTimeout(id);
  }, [value, ms]);
  return v;
}

export function Archive() {
  const { t, locale } = useI18n();
  const { notify, announce } = useNotifier();
  const [q, setQ] = useState("");
  const [pinned, setPinned] = useState(false);
  const [tag, setTag] = useState<string | null>(null);
  const [attempt, setAttempt] = useState(0);
  const [list, setList] = useState<ListState>({ status: "loading", items: [], cursor: null });
  const [loadingMore, setLoadingMore] = useState(false);
  const [pendingDelete, setPendingDelete] = useState<SessionSummary | null>(null);
  const [deleting, setDeleting] = useState(false);
  const query = useDebounced(q.trim(), 300);

  useEffect(() => {
    const ctrl = new AbortController();
    api
      .listSessions({ q: query || undefined, pinned: pinned || undefined, tag: tag ?? undefined, limit: PAGE }, ctrl.signal)
      .then((page) => {
        setList({ status: "ready", items: page.items, cursor: page.next_cursor });
      })
      .catch((error: unknown) => {
        if (!ctrl.signal.aborted) setList({ status: "error", items: [], cursor: null, error });
      });
    return () => ctrl.abort();
  }, [query, pinned, tag, attempt]);

  const loadMore = async () => {
    if (list.status !== "ready" || !list.cursor) return;
    setLoadingMore(true);
    try {
      const page = await api.listSessions({
        q: query || undefined,
        pinned: pinned || undefined,
        tag: tag ?? undefined,
        limit: PAGE,
        cursor: list.cursor,
      });
      setList((l) => ({ status: "ready", items: [...l.items, ...page.items], cursor: page.next_cursor }));
      announce(plural(locale, t.archive.shown, list.items.length + page.items.length));
    } catch (e) {
      notify(errorMessage(t, e), "danger");
    } finally {
      setLoadingMore(false);
    }
  };

  const togglePin = async (s: SessionSummary) => {
    try {
      const next = await api.updateSession(s.id, { pinned: !s.pinned });
      setList((l) =>
        l.status === "ready"
          ? { ...l, items: pinned && !next.pinned ? l.items.filter((x) => x.id !== s.id) : l.items.map((x) => (x.id === s.id ? next : x)) }
          : l,
      );
    } catch (e) {
      notify(errorMessage(t, e), "danger");
    }
  };

  const confirmDelete = async () => {
    if (!pendingDelete) return;
    setDeleting(true);
    const target = pendingDelete;
    try {
      await api.deleteSession(target.id);
      setList((l) => (l.status === "ready" ? { ...l, items: l.items.filter((x) => x.id !== target.id) } : l));
      notify(fmt(t.archive.deleted, { title: target.title || t.common.untitled }), "success");
      setPendingDelete(null);
    } catch (e) {
      notify(errorMessage(t, e), "danger");
    } finally {
      setDeleting(false);
    }
  };

  const tagOptions = useMemo(() => {
    const set = new Set<string>();
    list.items.forEach((s) => s.tags.forEach((x) => set.add(x)));
    if (tag) set.add(tag);
    return Array.from(set).slice(0, 12);
  }, [list.items, tag]);

  const filtered = !!query || pinned || !!tag;

  return (
    <div className={styles.page}>
      <header className={styles.head}>
        <div className={styles.titleBlock}>
          <p className={`${styles.eyebrow} t-micro`}>
            <span aria-hidden="true" className={styles.rule} />
            {t.archive.eyebrow}
          </p>
          <h1 className="t-display-l">{t.archive.title}</h1>
          <p className={`${styles.lede} t-body-l`}>{t.archive.lede}</p>
        </div>
        <p className={`${styles.count} t-mono`} aria-live="polite">
          {list.status === "ready" ? plural(locale, t.archive.shown, list.items.length) : " "}
        </p>
      </header>

      <div className={styles.controls}>
        <div className={styles.search}>
          <label htmlFor="archive-q" className={`${styles.searchLabel} t-micro`}>
            {t.archive.searchLabel}
          </label>
          <div className={styles.searchField}>
            <Icon name="search" />
            <input
              id="archive-q"
              type="search"
              value={q}
              dir="auto"
              placeholder={t.archive.searchPlaceholder}
              onChange={(e) => setQ(e.target.value)}
              autoComplete="off"
            />
          </div>
        </div>
        <div className={styles.filters} role="group" aria-label={t.archive.filtersLabel}>
          <button type="button" className={styles.chip} aria-pressed={!pinned && !tag} onClick={() => { setPinned(false); setTag(null); }}>
            {t.archive.all}
          </button>
          <button type="button" className={styles.chip} aria-pressed={pinned} onClick={() => setPinned((p) => !p)}>
            <Icon name="pin" size={14} />
            {t.archive.pinned}
          </button>
          {tagOptions.map((x) => (
            <button
              key={x}
              type="button"
              className={styles.chip}
              aria-pressed={tag === x}
              onClick={() => setTag((cur) => (cur === x ? null : x))}
            >
              <Icon name="tag" size={14} />
              <span dir="auto">{x}</span>
            </button>
          ))}
        </div>
      </div>

      {list.status === "loading" ? (
        <div className={styles.state} role="status">
          <Iris state="analysing" size={40} />
          <p className="t-micro c-tertiary">{t.archive.loading}</p>
        </div>
      ) : list.status === "error" ? (
        <div className={styles.state} role="alert">
          <Iris state="error" size={56} />
          <p className="t-title">{t.archive.loadFailed}</p>
          <p className="c-secondary t-small">{errorMessage(t, list.error)}</p>
          <Button variant="quiet" icon="retry" onClick={() => { setList({ status: "loading", items: [], cursor: null }); setAttempt((a) => a + 1); }}>
            {t.common.retry}
          </Button>
        </div>
      ) : list.items.length === 0 ? (
        filtered ? (
          <div className={styles.state}>
            <p className="t-display-m">{query ? fmt(t.archive.noResults, { q: query }) : t.archive.noResultsFiltered}</p>
            <Button variant="quiet" onClick={() => { setQ(""); setPinned(false); setTag(null); }}>
              {t.archive.clear}
            </Button>
          </div>
        ) : (
          <div className={styles.empty} data-testid="archive-empty">
            <Iris state="idle" size={180} detailed />
            <h2 className="t-display-m">{t.archive.emptyTitle}</h2>
            <p className="c-secondary">{t.archive.emptyLede}</p>
            <Link href={`/${locale}`} className={styles.cta}>
              {t.archive.emptyCta}
              <Icon name="arrow" />
            </Link>
          </div>
        )
      ) : (
        <>
          <div className={`${styles.columns} t-micro`} aria-hidden="true">
            <span>{t.archive.columns.number}</span>
            <span />
            <span>{t.archive.columns.plate}</span>
            <span>{t.archive.columns.tags}</span>
            <span>{t.archive.columns.date}</span>
            <span />
          </div>
          <ol className={styles.ledger} data-testid="ledger">
            {list.items.map((s) => {
              const title = s.title || t.common.untitled;
              return (
                <li key={s.id} className={styles.row} data-testid="ledger-row">
                  <span className={`${styles.no} t-mono`} dir="ltr">
                    {catalogueCode(s.id)}
                  </span>
                  <span className={styles.thumb}>
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img src={imageUrl(s.id, "thumb")} alt="" loading="lazy" />
                    {s.source_kind === "pdf" && <span className={`${styles.pdf} t-mono`}>{t.archive.pdf}</span>}
                  </span>
                  <div className={styles.main}>
                    <h2 className={styles.title}>
                      <Link href={`/${locale}/s/${s.id}`} className={styles.link} dir="auto">
                        {title}
                      </Link>
                      {s.pinned && (
                        <span className={styles.pinMark}>
                          <Icon name="pin" size={12} />
                          <span className="sr-only">{t.archive.pinned}</span>
                        </span>
                      )}
                    </h2>
                    {s.snippet && (
                      <p className={styles.snippet} dir="auto">
                        {s.snippet}
                      </p>
                    )}
                    <p className={`${styles.counts} t-small`}>
                      {plural(locale, t.archive.analyses, s.analysis_count)} · {plural(locale, t.archive.messages, Math.floor(s.message_count / 2))}
                    </p>
                  </div>
                  <ul className={styles.tags}>
                    {s.tags.map((x) => (
                      <li key={x}>
                        <button type="button" onClick={() => setTag(x)} dir="auto" aria-label={fmt(t.archive.tagFilter, { tag: x })}>
                          {x}
                        </button>
                      </li>
                    ))}
                  </ul>
                  <time className={`${styles.date} t-mono t-micro`} dateTime={s.updated_at} dir="ltr">
                    {techDate(s.updated_at)}
                  </time>
                  <div className={styles.rowActions}>
                    <button
                      type="button"
                      className={styles.iconBtn}
                      aria-pressed={s.pinned}
                      aria-label={fmt(s.pinned ? t.archive.unpin : t.archive.pin, { title })}
                      onClick={() => void togglePin(s)}
                    >
                      <Icon name="pin" />
                    </button>
                    <button
                      type="button"
                      className={styles.iconBtn}
                      data-danger
                      aria-label={fmt(t.archive.delete, { title })}
                      onClick={() => setPendingDelete(s)}
                    >
                      <Icon name="trash" />
                    </button>
                  </div>
                </li>
              );
            })}
          </ol>
          <div className={styles.more}>
            {list.cursor ? (
              <Button variant="quiet" onClick={() => void loadMore()} busy={loadingMore} disabled={loadingMore}>
                {loadingMore ? t.archive.loadingMore : t.archive.loadMore}
              </Button>
            ) : (
              <p className="t-micro c-tertiary">{t.archive.end}</p>
            )}
          </div>
        </>
      )}

      <Dialog
        open={!!pendingDelete}
        onClose={() => setPendingDelete(null)}
        title={fmt(t.archive.deleteTitle, { title: pendingDelete?.title || t.common.untitled })}
        alert
        actions={
          <>
            <Button variant="ghost" onClick={() => setPendingDelete(null)}>
              {t.common.cancel}
            </Button>
            <Button variant="danger" icon="trash" onClick={() => void confirmDelete()} busy={deleting} disabled={deleting}>
              {t.archive.deleteConfirm}
            </Button>
          </>
        }
      >
        <p>{t.archive.deleteBody}</p>
      </Dialog>
    </div>
  );
}
