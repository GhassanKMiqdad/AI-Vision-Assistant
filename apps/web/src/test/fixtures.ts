import type { Analysis } from "@/lib/api/types";

export function analysis(overrides: Partial<Analysis> = {}, result: Partial<NonNullable<Analysis["result"]>> = {}): Analysis {
  return {
    id: "a1b2c3d4-0000-4000-8000-000000000001",
    session_id: "s1",
    kind: "describe",
    status: "completed",
    language: "en",
    provider: { provider: "ollama", model: "qwen2.5vl:7b", mode: "live" },
    error: null,
    created_at: "2026-11-28T09:30:00Z",
    completed_at: "2026-11-28T09:30:02Z",
    duration_ms: 2100,
    result: {
      summary: "A café storefront at dusk.",
      objects: [
        { label: "Sign", confidence: 0.94, box: { x: 0.2, y: 0.1, w: 0.5, h: 0.1 }, source: "vlm" },
        { label: "Doorway", confidence: null, box: null, source: "vlm" },
      ],
      text_blocks: [],
      full_text: null,
      document: null,
      tags: ["café"],
      measurements: {
        width: 1600,
        height: 1200,
        aspect_ratio: 1.333,
        mean_brightness: 0.34,
        contrast: 0.41,
        sharpness: 0.7,
        dominant_colors: [{ hex: "#2b3631", ratio: 0.5 }],
        orientation: "landscape",
      },
      quality: { ocr_mean_confidence: null, low_light: false, blurry: false, low_resolution: false, notes: [] },
      warnings: [],
      visual_pages: [1],
      text_pages: [],
      ...result,
    },
    ...overrides,
  };
}
