// Renders launcher, web and launch-screen images from the iris mark (the same
// mark as apps/web/src/app/icon.svg). Needs Playwright + Chromium:
//   node tool/make_icons.mjs        (from apps/mobile)
// The Android adaptive icon and splash use the vector res/drawable/ic_iris.xml.
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const { chromium } = require("playwright");
const root = join(dirname(fileURLToPath(import.meta.url)), "..");

const CANVAS = "#0A0C0F";
const mark = readFileSync(join(root, "../web/src/app/icon.svg"), "utf8").replace(/^<svg[^>]*>|<\/svg>\s*$/g, "");

/** `reach`: ring radius as a fraction of half the image; `bleed`: opaque square behind it. */
const svg = (reach, bleed) => {
  const half = 103 / reach;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="100%" height="100%" viewBox="${-half} ${-half} ${2 * half} ${2 * half}">${
    bleed ? `<rect x="${-half}" y="${-half}" width="${2 * half}" height="${2 * half}" fill="${CANVAS}"/>` : ""
  }${mark}</svg>`;
};

const jobs = [];
const add = (path, size, reach, bleed) => jobs.push({ path: join(root, path), size, reach, bleed });

for (const [d, s] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 }))
  add(`android/app/src/main/res/mipmap-${d}/ic_launcher.png`, s, 0.94, false);

const ios = "ios/Runner/Assets.xcassets";
const contents = JSON.parse(readFileSync(join(root, ios, "AppIcon.appiconset/Contents.json"), "utf8"));
for (const i of contents.images)
  add(`${ios}/AppIcon.appiconset/${i.filename}`, Math.round(parseFloat(i.size) * parseFloat(i.scale)), 0.76, true);
for (const [suffix, k] of [["", 1], ["@2x", 2], ["@3x", 3]])
  add(`${ios}/LaunchImage.imageset/LaunchImage${suffix}.png`, 112 * k, 0.96, false);

add("web/favicon.png", 32, 0.98, false);
for (const s of [192, 512]) {
  add(`web/icons/Icon-${s}.png`, s, 0.94, false);
  add(`web/icons/Icon-maskable-${s}.png`, s, 0.7, true); // inside the 80% safe circle
}

const browser = await chromium.launch();
const page = await browser.newPage();
for (const j of new Map(jobs.map((x) => [x.path, x])).values()) {
  await page.setViewportSize({ width: j.size, height: j.size });
  await page.setContent(`<style>*{margin:0}svg{display:block;width:100vw;height:100vh}</style>${svg(j.reach, j.bleed)}`);
  await page.screenshot({ path: j.path, omitBackground: !j.bleed });
}
await browser.close();
console.log(`${jobs.length} images`);
