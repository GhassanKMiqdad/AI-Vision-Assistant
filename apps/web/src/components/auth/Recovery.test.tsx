import { act, fireEvent, screen, waitFor } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { renderWithLocale } from "@/test/render";
import en from "@/i18n/en.json";
import { api } from "@/lib/api/endpoints";
import { ApiError } from "@/lib/api/client";
import type { Capabilities } from "@/lib/api/types";
import { ForgotPassword } from "./Recovery";

let delivery: "disabled" | "outbox" | "smtp" = "smtp";
vi.mock("next/navigation", () => ({ useSearchParams: () => new URLSearchParams() }));
vi.mock("@/components/providers/CapabilitiesProvider", () => ({
  useCapabilities: () => ({ status: "ready", capabilities: { account: { email_delivery: delivery } } as Capabilities, limits: {} }),
}));
vi.mock("@/components/providers/AuthProvider", () => ({ useAuth: () => ({ status: "anonymous", user: null, reload: () => {} }) }));

afterEach(() => vi.restoreAllMocks());

async function submit(email = "rana@example.com") {
  fireEvent.change(screen.getByLabelText(en.auth.email), { target: { value: email } });
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name: en.recovery.sendReset }));
  });
}

describe("ForgotPassword", () => {
  it("says 'check your inbox' only after a 202 with smtp delivery", async () => {
    delivery = "smtp";
    vi.spyOn(api, "requestPasswordReset").mockResolvedValue({ status: "accepted", delivery: "smtp" });
    renderWithLocale(<ForgotPassword />);
    await submit();
    expect(screen.getByTestId("delivery-smtp")).toHaveTextContent(en.recovery.sentTitle);
  });

  it("says plainly that a development server wrote it to the outbox, not an inbox", async () => {
    delivery = "outbox";
    vi.spyOn(api, "requestPasswordReset").mockResolvedValue({ status: "accepted", delivery: "outbox" });
    renderWithLocale(<ForgotPassword />);
    await submit();
    const note = screen.getByTestId("delivery-outbox");
    expect(note).toHaveTextContent(en.recovery.outboxTitle);
    expect(note).not.toHaveTextContent(en.recovery.sentTitle);
  });

  it("never claims anything was sent when the request fails", async () => {
    delivery = "smtp";
    vi.spyOn(api, "requestPasswordReset").mockRejectedValue(new ApiError({ status: 503, code: "provider_unavailable", message: "x" }));
    renderWithLocale(<ForgotPassword />);
    await submit();
    await waitFor(() => expect(screen.getByRole("alert")).toHaveTextContent(en.recovery.disabled));
    expect(screen.queryByTestId("delivery-smtp")).toBeNull();
  });

  it("explains instead of offering a form when e-mail delivery is disabled", () => {
    delivery = "disabled";
    const spy = vi.spyOn(api, "requestPasswordReset");
    renderWithLocale(<ForgotPassword />);
    expect(screen.getByTestId("recovery-disabled")).toHaveTextContent(en.recovery.disabled);
    expect(screen.queryByRole("button", { name: en.recovery.sendReset })).toBeNull();
    expect(spy).not.toHaveBeenCalled();
  });
});
