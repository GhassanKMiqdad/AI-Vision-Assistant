"use client";

import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import type { IrisState } from "@/lib/iris";

interface Value {
  state: IrisState;
  setState: (s: IrisState) => void;
  /** True once the workspace hero has receded (its image is on the stage). */
  heroReceded: boolean;
  setHeroReceded: (v: boolean) => void;
}
const Ctx = createContext<Value>({
  state: "idle",
  setState: () => {},
  heroReceded: false,
  setHeroReceded: () => {},
});

/** The header mark mirrors whatever the current screen's instrument is doing. */
export function IrisStateProvider({ children }: { children: ReactNode }) {
  const [state, setState] = useState<IrisState>("idle");
  const [heroReceded, setHeroReceded] = useState(false);
  const value = useMemo(() => ({ state, setState, heroReceded, setHeroReceded }), [state, heroReceded]);
  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}

export function useIrisContext(): Value {
  return useContext(Ctx);
}

/** Report this screen's iris state to the header mark; resets to idle on unmount. */
export function useReportIris(state: IrisState) {
  const { setState } = useContext(Ctx);
  useEffect(() => {
    setState(state);
  }, [state, setState]);
  useEffect(() => () => setState("idle"), [setState]);
}
