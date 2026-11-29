// Starts the production server for e2e. Builds first so tests never run against a
// stale build; set E2E_SKIP_BUILD=1 to reuse an existing `.next` build.
import { existsSync } from "node:fs";
import { spawnSync, spawn } from "node:child_process";

const port = process.argv[2] ?? "3100";
if (process.env.E2E_SKIP_BUILD !== "1" || !existsSync(".next/BUILD_ID")) {
  const r = spawnSync("pnpm", ["exec", "next", "build"], { stdio: "inherit" });
  if (r.status !== 0) process.exit(r.status ?? 1);
}
const child = spawn("pnpm", ["exec", "next", "start", "-p", port, "-H", "127.0.0.1"], { stdio: "inherit" });
const stop = () => child.kill("SIGTERM");
process.on("SIGTERM", stop);
process.on("SIGINT", stop);
child.on("exit", (code) => process.exit(code ?? 0));
