// Time synchronous work on caret movement in rich text. Excludes model, startup and paint.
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
    body: '<!doctype html><div contenteditable style="width:600px;height:220px;overflow:auto"></div>'  }));
  await page.goto("https://nib.test/draft");
  await page.locator("[contenteditable]").evaluate(field => {
    const paragraphs = Array.from({ length: 330 }, (_, i) => {
      const line = document.createElement("div");
      line.textContent = `I recieved report ${i} yesterday.`;
      return line;
    });
    const formatted = document.createElement("div");
    formatted.innerHTML = "I re<span>cieved</span> another report.";
    paragraphs.splice(10, 0, formatted);
    field.append(...paragraphs);
    field.focus();
    window.getSelection().collapse(field.lastChild.firstChild, 15);
  });
  await page.waitForSelector("[data-nib-root]");
  await page.waitForTimeout(400);
  const stats = await worker.evaluate(async url => {
    const tab = (await chrome.tabs.query({})).find(item => item.url === url);
    const [frame] = await chrome.scripting.executeScript({ target: { tabId: tab.id }, func: () => {
      const field = document.querySelector("[contenteditable]");
      const selection = window.getSelection();
      const root = chrome.dom.openOrClosedShadowRoot(document.querySelector("[data-nib-root]"));
      function move(row) {
        const child = field.children[row];
        selection.collapse(child.firstChild, Math.min(2, child.firstChild.length));
        field.dispatchEvent(new KeyboardEvent("keyup", { key: "ArrowLeft", bubbles: true }));
      }
      move(10);
      const unsupported = root.querySelector(".chip").hidden;
      const times = [];
      for (let i = 0; i < 70; i++) {
        const row = [329, 300, 250, 180, 120, 70, 2][i % 7];
        const before = performance.now();
        move(row);
        if (i >= 10) times.push(performance.now() - before);
        if (root.querySelector(".chip").hidden ||
            root.querySelector(".chip-label").textContent !== "received") {
          throw new Error("ordinary rich-text correction changed on row " + row);
        }
      }
      return { size: field.textContent.length, unsupported, times };
    } });
    return frame.result;
  }, page.url());
  assert.equal(stats.unsupported, true, "a formatting-spanning correction must stay non-applicable");
  const times = stats.times.toSorted((a, b) => a - b);
  console.log(JSON.stringify({ characters: stats.size, moves: times.length,
    median: (times[times.length / 2 - 1] + times[times.length / 2]) / 2,
    p95: times[Math.ceil(times.length * .95) - 1],
    total: times.reduce((a, b) => a + b, 0) }));

} finally {
  await context.close();
}
