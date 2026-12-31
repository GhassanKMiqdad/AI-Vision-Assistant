"use client";

import Link from "next/link";
import { useEffect, useId, useMemo, useState, type FormEvent } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { fmt, plural, techDate } from "@/i18n/format";
import { api, imageUrl } from "@/lib/api/endpoints";
import { errorMessage } from "@/lib/api/errors";
import type { SessionSummary } from "@/lib/api/types";
import { emitSessionEvent } from "@/lib/sessionEvents";
import { useNotifier } from "@/components/providers/Notifier";
import { Iris } from "@/components/iris/Iris";
import { Button } from "@/components/ui/Button";
import { Dialog } from "@/components/ui/Dialog";
import { Icon } from "@/components/ui/Icon";
import { useSessionList } from "./useSessionList";
import styles from "./Archive.module.css";

const PAGE = 20;

function useDebounced<T>(value: T, ms: number): T {
  const [v, setV] = useState(value);
  useEffect(() => {
    const id = window.setTimeout(() => setV(value), ms);
    return () => window.clearTimeout(id);
  }, [value, ms]);
  return v;
}

function parseTags(raw: string): string[] {
  const out: string[] = [];
  for (const part of raw.split(/[,،\n]/)) {
    const v = part.trim().slice(0, 32);
    if (v && !out.includes(v)) out.push(v);
  }
  return out.slice(0, 10);
}

export function Archive() {
  const { t, locale } = useI18n();
  const { notify, announce } = useNotifier();
  const [q, setQ] = useState("");
  const [pinned, setPinned] = useState(false);
  const [tag, setTag] = useState<string | null>(null);
  const query = useDebounced(q.trim(), 300);
  const list = useSessionList({ q: query, pinned, tag }, PAGE);
  const [pendingDelete, setPendingDelete] = useState<SessionSummary | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [editing, setEditing] = useState<SessionSummary | null>(null);
  const [editTitle, setEditTitle] = useState("");
  const [editTags, setEditTags] = useState("");
  const [saving, setSaving] = useState(false);
  const [busyPin, setBusyPin] = useState<string | null>(null);
  const titleId = useId();
  const tagsId = useId();
  const tagsHint = useId();

  const loadMore = async () => {
    const count = await list.loadMore();
    if (count !== null) announce(plural(locale, t.archive.shown, count));
  };

  /** Same PATCH and the same event as the session screen: one meaning everywhere. */
  const patch = async (s: SessionSummary, body: Parameters<typeof api.updateSession>[1]) => {
    const next = await api.updateSession(s.id, body);
    emitSessionEvent({ type: "updated", summary: next });
    return next;
  };

  const togglePin = async (s: SessionSummary) => {
    setBusyPin(s.id);
    try {
      const next = await patch(s, { pinned: !s.pinned });
      announce(fmt(next.pinned ? t.archive.pinnedDone : t.archive.unpinnedDone, { title: next.title || t.common.untitled }));
    } catch (e) {
      notify(errorMessage(t, e), "danger");
    } finally {
      setBusyPin(null);
    }
  };

  const openEdit = (s: SessionSummary) => {
    setEditing(s);
    setEditTitle(s.title);
    setEditTags(s.tags.join(locale === "ar" ? "، " : ", "));
  };

  const saveEdit = async (e: FormEvent) => {
    e.preventDefault();
    if (!editing) return;
    const title = editTitle.trim();
    if (!title) return;
    setSaving(true);
    try {
      await patch(editing, { title, tags: parseTags(editTags) });
      notify(t.common.saved, "success");
      setEditing(null);
    } catch (err) {
      notify(errorMessage(t, err), "danger");
    } finally {
      setSaving(false);
    }
  };

  const confirmDelete = async () => {
    if (!pendingDelete) return;
    setDeleting(true);
    const target = pendingDelete;
    try {
      await api.deleteSession(target.id);
      emitSessionEvent({ type: "deleted", id: target.id });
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
  const clearAll = () => {
    setQ("");
    setPinned(false);
    setTag(null);
  };

  return (
    <div className={styles.page}>
      <header className={styles.head}>
        <h1 className="t-display-l">{t.archive.title}</h1>
        <p className={styles.lede}>{t.archive.lede}</p>
      </header>

      <div className={styles.controls}>
        <div className={styles.searchField}>
          <label htmlFor="archive-q" className="sr-only">
            {t.archive.searchLabel}
          </label>
          <Icon name="search" size={20} />
          <input
            id="archive-q"
            type="search"
            value={q}
            dir="auto"
            placeholder={t.archive.searchPlaceholder}
            onChange={(e) => setQ(e.target.value)}
            autoComplete="off"
            enterKeyHint="search"
          />
        </div>
        <div className={styles.filters} role="group" aria-label={t.archive.filtersLabel}>
          <button type="button" className={styles.chip} aria-pressed={!pinned && !tag} onClick={() => { setPinned(false); setTag(null); }}>
            {t.archive.all}
          </button>
          <button type="button" className={styles.chip} aria-pressed={pinned} onClick={() => setPinned((p) => !p)} data-testid="filter-pinned">
            <Icon name="pin" size={16} />
            {t.archive.pinned}
          </button>
          {tagOptions.map((x) => (
            <button key={x} type="button" className={styles.chip} aria-pressed={tag === x} onClick={() => setTag((cur) => (cur === x ? null : x))}>
              <Icon name="tag" size={16} />
              <span dir="auto">{x}</span>
            </button>
          ))}
        </div>
        <div className={styles.summary} aria-live="polite" data-testid="archive-summary">
          {list.status === "ready" && (
            <p>
              {filtered
                ? fmt(t.archive.filteredSummary, {
                    count: plural(locale, t.archive.shown, list.items.length),
                    filters: [query ? `“${query}”` : null, pinned ? t.archive.pinned : null, tag ? fmt(t.archive.tagFilter, { tag }) : null]
                      .filter(Boolean)
                      .join(" · "),
                  })
                : plural(locale, t.archive.shown, list.items.length)}
            </p>
          )}
          {filtered && (
            <button type="button" className={styles.clear} onClick={clearAll}>
              <Icon name="close" size={14} />
              {t.archive.clear}
            </button>
          )}
        </div>
      </div>

      {list.status === "loading" ? (
        <div className={styles.state} role="status">
          <Iris state="analysing" size={40} />
          <p className="c-secondary">{t.archive.loading}</p>
        </div>
      ) : list.status === "error" ? (
        <div className={styles.state} role="alert">
          <Iris state="error" size={56} />
          <p className="t-title">{t.archive.loadFailed}</p>
          <p className="c-secondary">{errorMessage(t, list.error)}</p>
          <Button variant="quiet" icon="retry" onClick={list.retry}>
            {t.common.retry}
          </Button>
        </div>
      ) : list.items.length === 0 ? (
        filtered ? (
          <div className={styles.state}>
            <p className="t-title">{query ? fmt(t.archive.noResults, { q: query }) : t.archive.noResultsFiltered}</p>
            <Button variant="quiet" onClick={clearAll}>
              {t.archive.clear}
            </Button>
          </div>
        ) : (
          <div className={styles.empty} data-testid="archive-empty">
            <Iris state="idle" size={120} detailed />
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
          <ol className={styles.ledger} data-testid="ledger">
            {list.items.map((s) => {
              const title = s.title || t.common.untitled;
              return (
                <li key={s.id} className={styles.row} data-testid="ledger-row" data-pinned={s.pinned || undefined}>
                  <span className={styles.thumb}>
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img src={imageUrl(s.id, "thumb")} alt="" loading="lazy" />
                  </span>
                  <div className={styles.main}>
                    <h2 className={styles.title}>
                      <Link href={`/${locale}/s/${s.id}`} className={styles.link} dir="auto">
                        {title}
                      </Link>
                    </h2>
                    {s.snippet && (
                      <p className={styles.snippet} dir="auto">
                        {s.snippet}
                      </p>
                    )}
                    <p className={styles.meta}>
                      <span className={styles.badge} data-kind={s.source_kind}>
                        <Icon name={s.source_kind === "pdf" ? "file" : "image"} size={14} />
                        {s.source_kind === "pdf" ? t.archive.kindPdf : t.archive.kindImage}
                      </span>
                      {s.pinned && (
                        <span className={styles.pinMark}>
                          <Icon name="pin" size={14} />
                          {t.archive.pinned}
                        </span>
                      )}
                      <time dateTime={s.updated_at} className="t-mono" dir="ltr">
                        {techDate(s.updated_at)}
                      </time>
                      <span>
                        {plural(locale, t.archive.analyses, s.analysis_count)} ·{" "}
                        {plural(locale, t.archive.messages, Math.floor(s.message_count / 2))}
                      </span>
                    </p>
                    {s.tags.length > 0 && (
                      <ul className={styles.tags} aria-label={t.session.tagsLabel}>
                        {s.tags.map((x) => (
                          <li key={x}>
                            <button type="button" onClick={() => setTag(x)} dir="auto" aria-pressed={tag === x} aria-label={fmt(t.archive.tagFilter, { tag: x })}>
                              {x}
                            </button>
                          </li>
                        ))}
                      </ul>
                    )}
                  </div>
                  <div className={styles.rowActions}>
                    <button
                      type="button"
                      className={styles.iconBtn}
                      aria-pressed={s.pinned}
                      aria-busy={busyPin === s.id || undefined}
                      disabled={busyPin === s.id}
                      aria-label={fmt(s.pinned ? t.archive.unpin : t.archive.pin, { title })}
                      title={s.pinned ? t.session.unpin : t.session.pin}
                      onClick={() => void togglePin(s)}
                    >
                      <Icon name="pin" size={20} />
                    </button>
                    <button
                      type="button"
                      className={styles.iconBtn}
                      aria-label={fmt(t.archive.edit, { title })}
                      title={t.archive.editShort}
                      onClick={() => openEdit(s)}
                    >
                      <Icon name="edit" size={20} />
                    </button>
                    <button
                      type="button"
                      className={styles.iconBtn}
                      data-danger
                      aria-label={fmt(t.archive.delete, { title })}
                      title={t.session.delete}
                      onClick={() => setPendingDelete(s)}
                    >
                      <Icon name="trash" size={20} />
                    </button>
                  </div>
                </li>
              );
            })}
          </ol>
          <div className={styles.more}>
            {list.moreError ? (
              <p className={styles.moreError} role="alert">
                {errorMessage(t, list.moreError)}
              </p>
            ) : null}
            {list.cursor ? (
              <Button variant="quiet" onClick={() => void loadMore()} busy={list.loadingMore} disabled={list.loadingMore} data-testid="load-more">
                {list.loadingMore ? t.archive.loadingMore : list.moreError ? t.common.retry : t.archive.loadMore}
              </Button>
            ) : (
              <p className="c-secondary t-small">{t.archive.end}</p>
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

      <Dialog open={!!editing} onClose={() => setEditing(null)} title={t.archive.editTitle} size="m">
        <form id="archive-edit" className={styles.editForm} onSubmit={saveEdit}>
          <label htmlFor={titleId} className={styles.label}>
            {t.session.titleLabel}
          </label>
          <input id={titleId} className={styles.input} value={editTitle} maxLength={200} dir="auto" required onChange={(e) => setEditTitle(e.target.value)} />
          <label htmlFor={tagsId} className={styles.label}>
            {t.session.tagsLabel}
          </label>
          <input
            id={tagsId}
            className={styles.input}
            value={editTags}
            dir="auto"
            aria-describedby={tagsHint}
            onChange={(e) => setEditTags(e.target.value)}
          />
          <p id={tagsHint} className="t-small c-secondary">
            {t.archive.tagsHint}
          </p>
          <div className={styles.editActions}>
            <Button variant="ghost" onClick={() => setEditing(null)}>
              {t.common.cancel}
            </Button>
            <Button type="submit" variant="primary" busy={saving} disabled={saving || !editTitle.trim()}>
              {saving ? t.common.saving : t.common.save}
            </Button>
          </div>
        </form>
      </Dialog>
    </div>
  );
}
