import { act, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { useState } from "react";
import { api } from "@/lib/api/endpoints";
import { ApiError } from "@/lib/api/client";
import type { SessionDetail, User } from "@/lib/api/types";
import { cacheStats, primeSession } from "@/lib/sessionCache";
import { readDraft, writeDraft } from "@/lib/drafts";
import { AuthProvider, useAuth, type SignOutResult } from "./AuthProvider";

/** R04: sign-out must never claim a revocation the server didn't confirm. */
const user: User = {
  id: "u1",
  email: "rana@example.com",
  display_name: "Rana",
  locale: "en",
  created_at: "2026-09-14T08:00:00Z",
  email_verified_at: null,
};

function Probe() {
  const auth = useAuth();
  const [result, setResult] = useState<SignOutResult | null>(null);
  return (
    <div>
      <p data-testid="status">{auth.status}</p>
      <p data-testid="result">{result ? String(result.revoked) : "-"}</p>
      <button onClick={() => void auth.signOut().then(setResult)}>out</button>
    </div>
  );
}

const cancel = vi.fn();
beforeEach(() => {
  Object.defineProperty(window, "speechSynthesis", { configurable: true, value: { cancel, getVoices: () => [] } });
  URL.revokeObjectURL = vi.fn();
});
afterEach(() => {
  vi.restoreAllMocks();
  cancel.mockReset();
  window.sessionStorage.clear();
});

async function signedIn() {
  vi.spyOn(api, "me").mockResolvedValue(user);
  render(
    <AuthProvider>
      <Probe />
    </AuthProvider>,
  );
  await waitFor(() => expect(screen.getByTestId("status")).toHaveTextContent("authenticated"));
  // Private client state that must not outlive a sign-out attempt.
  writeDraft("s1", "an unsent question");
  primeSession({ id: "s1" } as SessionDetail, "blob:one", 1000);
}

async function clickOut() {
  await act(async () => {
    screen.getByText("out").click();
  });
}

describe("AuthProvider.signOut (R04)", () => {
  it("signs out when the server confirms, and clears private state", async () => {
    await signedIn();
    vi.spyOn(api, "logout").mockResolvedValue(undefined);
    await clickOut();
    await waitFor(() => expect(screen.getByTestId("status")).toHaveTextContent("anonymous"));
    expect(screen.getByTestId("result")).toHaveTextContent("true");
    expect(readDraft("s1")).toBe("");
    expect(cacheStats().entries).toBe(0);
    expect(cancel).toHaveBeenCalled();
  });

  it("stays signed in, and says so, when the server fails and still accepts the session", async () => {
    await signedIn();
    vi.spyOn(api, "logout").mockRejectedValue(new ApiError({ status: 500, code: "internal_error", message: "x" }));
    await clickOut();
    await waitFor(() => expect(screen.getByTestId("result")).toHaveTextContent("false"));
    expect(screen.getByTestId("status")).toHaveTextContent("authenticated");
    // Private state is cleared regardless.
    expect(readDraft("s1")).toBe("");
    expect(cacheStats().entries).toBe(0);
    expect(cancel).toHaveBeenCalled();
  });

  it("does not pretend when the network drops: still signed in, failure reported", async () => {
    await signedIn();
    vi.spyOn(api, "logout").mockRejectedValue(new ApiError({ status: 0, code: "network_error", message: "x" }));
    vi.mocked(api.me).mockRejectedValue(new ApiError({ status: 0, code: "network_error", message: "x" }));
    await clickOut();
    await waitFor(() => expect(screen.getByTestId("result")).toHaveTextContent("false"));
    expect(screen.getByTestId("status")).toHaveTextContent("authenticated");
  });

  it("treats a failed logout as signed out when the server no longer accepts the session", async () => {
    await signedIn();
    vi.spyOn(api, "logout").mockRejectedValue(new ApiError({ status: 500, code: "internal_error", message: "x" }));
    vi.mocked(api.me).mockRejectedValue(new ApiError({ status: 401, code: "unauthorized", message: "x" }));
    await clickOut();
    await waitFor(() => expect(screen.getByTestId("status")).toHaveTextContent("anonymous"));
    expect(screen.getByTestId("result")).toHaveTextContent("true");
  });

  it("a 401 from logout itself means the session is already gone", async () => {
    await signedIn();
    vi.spyOn(api, "logout").mockRejectedValue(new ApiError({ status: 401, code: "unauthorized", message: "x" }));
    await clickOut();
    await waitFor(() => expect(screen.getByTestId("status")).toHaveTextContent("anonymous"));
  });

  it("never touches cookies from JavaScript", async () => {
    await signedIn();
    const before = document.cookie;
    const set = vi.spyOn(document, "cookie", "set");
    vi.spyOn(api, "logout").mockResolvedValue(undefined);
    await clickOut();
    expect(set).not.toHaveBeenCalled();
    expect(document.cookie).toBe(before);
  });
});
