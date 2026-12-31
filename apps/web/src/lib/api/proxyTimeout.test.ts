import { expect, test } from "vitest";
import nextConfig from "../../../next.config";

test("the API proxy outlasts the longest model call", () => {
  // Next cuts proxied requests at 30 s by default; the engine allows a vision model 600 s.
  expect(nextConfig.experimental?.proxyTimeout).toBeGreaterThan(600_000);
});
