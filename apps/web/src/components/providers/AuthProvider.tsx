"use client";

import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import { api } from "@/lib/api/endpoints";
import { isApiError, onUnauthenticated } from "@/lib/api/client";
import type { User } from "@/lib/api/types";
import { clearPrivateClientState } from "@/lib/privateState";
import { setCacheOwner } from "@/lib/sessionCache";

/**
 * Result of a sign-out attempt. `revoked: false` means the server did not confirm
 * the revocation and still accepts this browser's session: the app stays signed in
 * and says so, instead of pretending.
 */
export type SignOutResult = { revoked: true } | { revoked: false; error: unknown };

export type AuthStatus = "loading" | "authenticated" | "anonymous" | "error";

interface AuthValue {
  status: AuthStatus;
  user: User | null;
  error: unknown;
  setUser: (u: User | null) => void;
  reload: () => void;
  signOut: () => Promise<SignOutResult>;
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

  // The image cache belongs to whoever is signed in.
  useEffect(() => {
    if (state.status === "authenticated" || state.status === "anonymous") setCacheOwner(state.user?.id ?? null);
  }, [state.status, state.user?.id]);

  const signOut = useCallback(async (): Promise<SignOutResult> => {
    // Private client state goes first, whatever the server says next.
    clearPrivateClientState();
    try {
      await api.logout();
      setState({ status: "anonymous", user: null, error: null });
      return { revoked: true };
    } catch (error) {
      // A 401 means the server no longer accepts this session: that *is* signed out.
      if (isApiError(error) && error.status === 401) {
        setState({ status: "anonymous", user: null, error: null });
        return { revoked: true };
      }
      // Ask the server whether the session is still alive; show whatever is true.
      try {
        const user = await api.me();
        setState({ status: "authenticated", user, error: null });
      } catch (e) {
        if (isApiError(e) && (e.status === 401 || e.status === 403)) {
          setState({ status: "anonymous", user: null, error: null });
          return { revoked: true };
        }
        /* unreachable server: keep the signed-in state; it was never revoked */
      }
      return { revoked: false, error };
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
