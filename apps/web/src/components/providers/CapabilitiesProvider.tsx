"use client";

import { createContext, useContext, useEffect, useState, type ReactNode } from "react";
import { api } from "@/lib/api/endpoints";
import type { Capabilities, CapabilityLimits } from "@/lib/api/types";

/** Spec defaults (API_SPECIFICATION §5), used until /capabilities answers. */
export const DEFAULT_LIMITS: CapabilityLimits = {
  max_upload_bytes: 15 * 1024 * 1024,
  accepted_mime_types: ["image/jpeg", "image/png", "image/webp", "application/pdf"],
  max_pdf_pages: 10,
  max_question_chars: 2000,
};

interface CapabilitiesValue {
  status: "loading" | "ready" | "error";
  capabilities: Capabilities | null;
  limits: CapabilityLimits;
}

const CapabilitiesContext = createContext<CapabilitiesValue>({
  status: "loading",
  capabilities: null,
  limits: DEFAULT_LIMITS,
});

export function CapabilitiesProvider({ children }: { children: ReactNode }) {
  const [value, setValue] = useState<CapabilitiesValue>({
    status: "loading",
    capabilities: null,
    limits: DEFAULT_LIMITS,
  });

  useEffect(() => {
    const ctrl = new AbortController();
    api
      .capabilities(ctrl.signal)
      .then((capabilities) =>
        setValue({ status: "ready", capabilities, limits: { ...DEFAULT_LIMITS, ...capabilities.limits } }),
      )
      .catch(() => {
        if (!ctrl.signal.aborted) setValue({ status: "error", capabilities: null, limits: DEFAULT_LIMITS });
      });
    return () => ctrl.abort();
  }, []);

  return <CapabilitiesContext.Provider value={value}>{children}</CapabilitiesContext.Provider>;
}

export function useCapabilities(): CapabilitiesValue {
  return useContext(CapabilitiesContext);
}
