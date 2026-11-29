"use client";

import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import { api } from "@/lib/api/endpoints";
import { isApiError, onUnauthenticated } from "@/lib/api/client";
import type { User } from "@/lib/api/types";

export type AuthStatus = "loading" | "authenticated" | "anonymous" | "error";

interface AuthValue {
  status: AuthStatus;
  user: User | null;
  error: unknown;
  setUser: (u: User | null) => void;
  reload: () => void;
  signOut: () => Promise<void>;
}

const AuthContext = createContext<AuthValue | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [state, setState] = useState<{ status: AuthStatus; user: User | null; error: unknown }>({
    status: "loading",
    user: null,
    error: null,
  });
  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    const ctrl = new AbortController();
    api
      .me(ctrl.signal)
      .then((user) => setState({ status: "authenticated", user, error: null }))
      .catch((e: unknown) => {
        if (isApiError(e) && e.code === "aborted") return;
        if (isApiError(e) && (e.status === 401 || e.status === 403)) {
          setState({ status: "anonymous", user: null, error: null });
        } else {
          setState({ status: "error", user: null, error: e });
        }
      });
    return () => ctrl.abort();
  }, [attempt]);

  useEffect(
    () =>
      onUnauthenticated(() => {
        setState({ status: "anonymous", user: null, error: null });
      }),
    [],
  );

  const setUser = useCallback((user: User | null) => {
    setState({ status: user ? "authenticated" : "anonymous", user, error: null });
  }, []);

  const reload = useCallback(() => {
    setState((s) => ({ ...s, status: "loading" }));
    setAttempt((a) => a + 1);
  }, []);

  const signOut = useCallback(async () => {
    try {
      await api.logout();
    } finally {
      setState({ status: "anonymous", user: null, error: null });
    }
  }, []);

  const value = useMemo(
    () => ({ ...state, setUser, reload, signOut }),
    [state, setUser, reload, signOut],
  );
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthValue {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error("useAuth must be used inside <AuthProvider>");
  return ctx;
}
