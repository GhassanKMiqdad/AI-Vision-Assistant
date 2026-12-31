"use client";

import { useId, useRef, type KeyboardEvent, type ReactNode } from "react";
import styles from "./Tabs.module.css";

export interface TabDef<K extends string> {
  key: K;
  label: string;
  badge?: ReactNode;
}

/**
 * WAI-ARIA tabs (automatic activation, arrow keys follow the reading direction).
 * Every panel stays in the DOM (hidden when inactive) so copy/find and links keep working.
 */
export function Tabs<K extends string>({
  tabs,
  active,
  onChange,
  label,
  panels,
  testId,
}: {
  tabs: TabDef<K>[];
  active: K;
  onChange: (k: K) => void;
  label: string;
  panels: Record<K, ReactNode>;
  testId?: string;
}) {
  const base = useId();
  const refs = useRef<Record<string, HTMLButtonElement | null>>({});
  const onKey = (e: KeyboardEvent<HTMLButtonElement>, i: number) => {
    const rtl = getComputedStyle(e.currentTarget).direction === "rtl";
    const fwd = rtl ? "ArrowLeft" : "ArrowRight";
    const back = rtl ? "ArrowRight" : "ArrowLeft";
    let n = -1;
    if (e.key === fwd) n = (i + 1) % tabs.length;
    else if (e.key === back) n = (i - 1 + tabs.length) % tabs.length;
    else if (e.key === "Home") n = 0;
    else if (e.key === "End") n = tabs.length - 1;
    if (n < 0) return;
    e.preventDefault();
    onChange(tabs[n].key);
    refs.current[tabs[n].key]?.focus();
  };
  return (
    <div className={styles.tabs} data-testid={testId}>
      <div role="tablist" aria-label={label} className={styles.list}>
        {tabs.map((tab, i) => (
          <button
            key={tab.key}
            ref={(el) => {
              refs.current[tab.key] = el;
            }}
            type="button"
            role="tab"
            id={`${base}-${tab.key}-tab`}
            aria-controls={`${base}-${tab.key}`}
            aria-selected={active === tab.key}
            tabIndex={active === tab.key ? 0 : -1}
            className={styles.tab}
            onClick={() => onChange(tab.key)}
            onKeyDown={(e) => onKey(e, i)}
            data-testid={`tab-${tab.key}`}
          >
            {tab.label}
            {tab.badge !== undefined && tab.badge !== null && <span className={styles.badge}>{tab.badge}</span>}
          </button>
        ))}
      </div>
      {tabs.map((tab) => (
        <div
          key={tab.key}
          role="tabpanel"
          id={`${base}-${tab.key}`}
          aria-labelledby={`${base}-${tab.key}-tab`}
          hidden={active !== tab.key}
          className={styles.panel}
          data-testid={`panel-${tab.key}`}
        >
          {panels[tab.key]}
        </div>
      ))}
    </div>
  );
}
