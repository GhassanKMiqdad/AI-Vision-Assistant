"use client";

import { useState, type FormEvent } from "react";
import { useI18n } from "@/i18n/I18nProvider";
import { catalogueCode, fmt, techDate } from "@/i18n/format";
import type { SessionDetail, UpdateSessionRequest } from "@/lib/api/types";
import { Button } from "@/components/ui/Button";
import { Icon } from "@/components/ui/Icon";
import styles from "./SessionHeader.module.css";

export function SessionHeader({
  session,
  onUpdate,
  onDelete,
}: {
  session: SessionDetail;
  onUpdate: (patch: UpdateSessionRequest) => Promise<boolean>;
  onDelete: () => void;
}) {
  const { t } = useI18n();
  const [editing, setEditing] = useState(false);
  const [title, setTitle] = useState(session.title);
  const [tag, setTag] = useState("");
  const [saving, setSaving] = useState(false);

  const saveTitle = async (e: FormEvent) => {
    e.preventDefault();
    const next = title.trim();
    if (!next || next === session.title) return setEditing(false);
    setSaving(true);
    const ok = await onUpdate({ title: next });
    setSaving(false);
    if (ok) setEditing(false);
  };

  const addTag = async (e: FormEvent) => {
    e.preventDefault();
    const v = tag.trim().slice(0, 32);
    if (!v || session.tags.includes(v) || session.tags.length >= 10) return;
    if (await onUpdate({ tags: [...session.tags, v] })) setTag("");
  };

  return (
    <header className={styles.header}>
      <p className={`${styles.meta} t-mono t-micro`}>
        <span dir="ltr">№ {catalogueCode(session.id)}</span>
        <span aria-hidden="true" className={styles.rule} />
        <span dir="ltr">{techDate(session.created_at)}</span>
        {session.pinned && (
          <span className={styles.pinnedMark}>
            <Icon name="pin" size={12} /> {t.session.pinned}
          </span>
        )}
      </p>

      {editing ? (
        <form className={styles.renameForm} onSubmit={saveTitle}>
          <label htmlFor="session-title" className="sr-only">
            {t.session.titleLabel}
          </label>
          <input
            id="session-title"
            className={`${styles.titleInput} t-display-l`}
            value={title}
            maxLength={200}
            dir="auto"
            autoFocus
            onChange={(e) => setTitle(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === "Escape") {
                setTitle(session.title);
                setEditing(false);
              }
            }}
          />
          <div className={styles.renameActions}>
            <Button type="submit" variant="primary" size="s" busy={saving} disabled={saving}>
              {t.common.save}
            </Button>
            <Button
              size="s"
              variant="ghost"
              onClick={() => {
                setTitle(session.title);
                setEditing(false);
              }}
            >
              {t.common.cancel}
            </Button>
          </div>
        </form>
      ) : (
        <h1 className={`t-display-l ${styles.title}`} dir="auto">
          {session.title || t.common.untitled}
        </h1>
      )}

      <div className={styles.tags}>
        <ul aria-label={t.session.tagsLabel} className={styles.tagList}>
          {session.tags.map((tg) => (
            <li key={tg} className={styles.tag}>
              <span dir="auto">{tg}</span>
              <button
                type="button"
                className={styles.tagRemove}
                aria-label={fmt(t.session.removeTag, { tag: tg })}
                onClick={() => void onUpdate({ tags: session.tags.filter((x) => x !== tg) })}
              >
                <Icon name="close" size={12} />
              </button>
            </li>
          ))}
        </ul>
        {session.tags.length < 10 && (
          <form className={styles.addTag} onSubmit={addTag}>
            <label htmlFor="new-tag" className="sr-only">
              {t.session.addTag}
            </label>
            <Icon name="tag" size={14} className={styles.tagIcon} />
            <input
              id="new-tag"
              className={styles.tagInput}
              value={tag}
              maxLength={32}
              dir="auto"
              placeholder={t.session.tagPlaceholder}
              onChange={(e) => setTag(e.target.value)}
            />
          </form>
        )}
      </div>

      <div className={styles.toolbar} role="group" aria-label={t.session.manage}>
        <Button
          size="s"
          variant="ghost"
          icon="pin"
          aria-pressed={session.pinned}
          onClick={() => void onUpdate({ pinned: !session.pinned })}
        >
          {session.pinned ? t.session.unpin : t.session.pin}
        </Button>
        <Button size="s" variant="ghost" icon="edit" onClick={() => setEditing(true)} disabled={editing}>
          {t.session.rename}
        </Button>
        <Button size="s" variant="ghost" icon="trash" onClick={onDelete} className={styles.delete}>
          {t.session.delete}
        </Button>
      </div>
    </header>
  );
}
