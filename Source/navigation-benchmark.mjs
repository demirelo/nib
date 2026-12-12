// Time synchronous work on caret movement. Exclude typing, model inference, startup and painting.
// Optionally pass an older Browser folder to compare builds on the same machine.
import assert from "node:assert/strict";
import path from "node:path";
import { fileURLToPath } from "node:url";

const { chromium } = await import(process.env.NIB_PLAYWRIGHT || "playwright");
const extension = path.resolve(process.argv[2] || fileURLToPath(new URL("../Browser", import.meta.url)));
const context = await chromium.launchPersistentContext("", { channel: "chromium", headless: true,
  args: [`--disable-extensions-except=${extension}`, `--load-extension=${extension}`] });
try {
  const worker = context.serviceWorkers()[0] ?? await context.waitForEvent("serviceworker");
  const page = await context.newPage();
  await page.route("**/*", route => route.fulfill({ contentType: "text/html",
    body: '<!doctype html><textarea style="width:600px;height:200px"></textarea>' }));
  await page.goto("https://nib.test/draft");
  await page.locator("textarea").evaluate(field => {
    field.value = "We are planning a meeting to discuss the next release.\n".repeat(449) +
      "I recieved the report from Anna yesterday.";
    field.focus();
    field.setSelectionRange(field.value.length, field.value.length);
  });
  await page.waitForSelector("[data-nib-root]");
  await page.waitForTimeout(400);
  const stats = await worker.evaluate(async url => {
    const tab = (await chrome.tabs.query({})).find(item => item.url === url);
    const [frame] = await chrome.scripting.executeScript({ target: { tabId: tab.id }, func: () => {
      const field = document.querySelector("textarea");
      const size = field.value.length;
      const check = nibCheck;
      let scans = 0, ms = 0;
      globalThis.nibCheck = (...args) => { scans++; return check(...args); };
      for (let i = 0; i < 45; i++) {
        const caret = size - i % 30;
        field.setSelectionRange(caret, caret);
        const start = performance.now();
        field.dispatchEvent(new KeyboardEvent("keyup", { key: "ArrowLeft", bubbles: true }));
        if (i >= 5) ms += performance.now() - start;
      }
      const root = chrome.dom.openOrClosedShadowRoot(document.querySelector("[data-nib-root]"));
      return { size, scans, ms, label: root.querySelector(".chip-label").textContent, marks: root.querySelectorAll(".line").length };
    } });
    return frame.result;
  }, page.url());
  assert.equal(stats.label, "received");
  assert.equal(stats.marks, 1);
  console.log(`${stats.size} characters, ${stats.scans} full checks in 45 moves, ${stats.ms.toFixed(1)} ms for the last 40.`);
} finally {
  await context.close();
}
