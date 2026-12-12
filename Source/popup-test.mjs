// Open the real popup with local extension storage. Stand in for the active tab and its replies.
import assert from "node:assert/strict";
import { fileURLToPath } from "node:url";

const { chromium } = await import(process.env.NIB_PLAYWRIGHT || "playwright");
const extension = fileURLToPath(new URL("../Browser", import.meta.url));
const context = await chromium.launchPersistentContext("", { channel: "chromium", headless: true,
  args: [`--disable-extensions-except=${extension}`, `--load-extension=${extension}`] });
try {
  const worker = context.serviceWorkers()[0] ?? await context.waitForEvent("serviceworker");
  const page = await context.newPage();
  page.setDefaultTimeout(3000);
  await page.addInitScript(() => {
    const mode = location.search.slice(1);
    const url = mode === "browser" ? "chrome://extensions/" : mode === "docs" ?
      "https://docs.google.com/document/d/test/edit" : "https://nib.test/edit";
    if (mode === "live") {
      const query = chrome.tabs.query.bind(chrome.tabs);
      chrome.tabs.query = async () => (await query({})).filter(tab => tab.url === url);
      return;
    }
    chrome.tabs.query = async () => [{ id: 1, url }];
    globalThis.probes = 0;
    globalThis.starts = 0;
    chrome.tabs.sendMessage = async () => {
      probes++;
      if (mode === "late" && probes === 1) return new Promise(resolve => {
        globalThis.release = () => resolve({ running: true, enabled: true, editor: true, issues: 99 });
      });
      if (mode === "blocked" || (mode === "fresh" && !starts)) throw new Error("No receiver");
      if (mode === "docs") return { running: true, enabled: true, unsupported: "Google Docs", docsPanel: true };
      return { running: true, enabled: true, editor: true, issues: 2, model: "off" };
    };
    chrome.scripting.executeScript = async () => {
      starts++;
      if (mode === "blocked") throw new Error("Access denied");
    };
    if (mode === "unreadable") chrome.storage.local.get = async () => { throw new Error("Unavailable"); };
  });
  const open = mode => page.goto(new URL("popup.html?" + mode, worker.url()).href);
  const status = text => page.locator("#status").filter({ hasText: text }).waitFor();
  const body = () => page.locator("body").innerText();
  const counts = () => page.evaluate(() => [probes, starts]);

  await open("browser");
  await status(/website/i);
  assert.equal(await page.isDisabled("#site"), true);
  assert.equal(await page.isChecked("#enabled"), true);
  assert.equal(await page.isChecked("#log"), false);
  assert.deepEqual(await counts(), [0, 0]);

  await open("page");
  await status(/2 suggestions/);
  assert.match(await body(), /Connect Browsers/);
  await page.uncheck("#context");
  await page.waitForFunction(() => !document.body.innerText.includes("Connect Browsers"));
  assert.doesNotMatch(await body(), /not connected/i);
  await page.uncheck("#site");
  await status(/Check this site/);
  await open("page");
  await status(/Check this site/);
  assert.deepEqual(await counts(), [0, 0], "a paused site needs no probe or injection");
  await page.uncheck("#enabled");
  await status(/Enable checking/);
  await page.check("#site");
  await status(/Enable checking/);
  await page.check("#enabled");
  await status(/2 suggestions/);
  assert.doesNotMatch(await body(), /Connect Browsers|not connected/i);

  await open("late");
  await page.waitForFunction(() => !!window.release);
  await page.uncheck("#site");
  await status(/Check this site/);
  await page.evaluate(() => window.release());
  await status(/Check this site/);
  await page.check("#site");
  await status(/2 suggestions/);
  await page.evaluate(() => { chrome.storage.local.set = async () => { throw new Error("Storage full"); }; });
  await page.click("#site");
  await page.locator("#error").filter({ hasText: /save/ }).waitFor();
  assert.equal(await page.isChecked("#site"), true, "a failed write restores the switch");
  await status(/2 suggestions/);

  await open("docs");
  await status(/Check document/);
  await open("blocked");
  await status(/access|allow/i);
  assert.doesNotMatch(await body(), /On all sites/);
  await open("fresh");
  await status(/started|2 suggestions/i);
  assert.equal((await counts())[1], 1, "start the missing content script once");
  await open("unreadable");
  await status(/settings/i);

  // Use the actual content script here. It waits for a short pause before it checks a field again.
  const editor = await context.newPage();
  await editor.route("**/*", route => route.fulfill({ contentType: "text/html", body: "<textarea>I recieved the memo.</textarea>" }));
  await editor.goto("https://nib.test/edit");
  await editor.focus("textarea");
  await editor.locator("[data-nib-root]").waitFor({ state: "attached" });
  await open("live");
  await status(/1 suggestion/);
  for (const selector of ["#site", "#enabled"]) {
    await page.uncheck(selector);
    await status(/paused|off/);
    await page.check(selector);
    await status(/1 suggestion/);
  }
} finally {
  await context.close();
}
console.log("Browser popup tests passed.");
