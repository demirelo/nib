// Real extension and native editing commands, with the page served entirely by Playwright.
import assert from "node:assert/strict";
import { fileURLToPath } from "node:url";
import { setTimeout as delay } from "node:timers/promises";

const { chromium } = await import(process.env.NIB_PLAYWRIGHT || "playwright");
const extension = fileURLToPath(new URL("../Browser", import.meta.url));
const draft = "We can accomodate them today 😄.";
const fixed = draft.replace("accomodate", "accommodate");
const fixture = `<!doctype html><meta charset="utf-8">
  <style>textarea,input,[contenteditable]{display:block;width:540px;margin:48px}textarea{height:80px}</style>
  <textarea id="plain">${draft}</textarea><input id="line" value="${draft}">
  <div id="rich" contenteditable><b>We can </b>${draft.slice(7)}</div>`;

const context = await chromium.launchPersistentContext("", { channel: "chromium", headless: true,
  args: [`--disable-extensions-except=${extension}`, `--load-extension=${extension}`] });
try {
  const worker = context.serviceWorkers()[0] ?? await context.waitForEvent("serviceworker");
  await worker.evaluate(() => chrome.storage.local.set({ context: false }));
  const page = await context.newPage();
  await page.route("**/*", route => route.fulfill({ contentType: "text/html", body: fixture }));
  const reset = () => page.goto("https://nib.test/edit");
  async function until(probe, description) {
    const deadline = Date.now() + 5000;
    do {
      const result = await probe();
      if (result) return result;
      await delay(40);
    } while (Date.now() < deadline);
    throw new Error("Timed out waiting for " + description);
  }
  const hit = selector => worker.evaluate(async ({ url, selector }) => {
    const tab = (await chrome.tabs.query({})).find(tab => tab.url === url);
    const [frame] = await chrome.scripting.executeScript({ target: { tabId: tab.id }, args: [selector], func: selector => {
      const host = document.querySelector("[data-nib-root]");
      const button = host && chrome.dom.openOrClosedShadowRoot(host).querySelector(selector);
      const rect = button?.getBoundingClientRect();
      return rect?.width && rect.height ? [rect.x + rect.width / 2, rect.y + rect.height / 2] : null;
    } });
    return frame.result;
  }, { url: page.url(), selector });
  const click = async selector => page.mouse.click(...await until(() => hit(selector), selector));
  const text = selector => page.locator(selector).evaluate(field => field.value ?? field.textContent);

  // Let the writer distinguish two occurrences and leave one of them out of a batch.
  await reset();
  const repeated = "I recieved the draft.\nWe recieved the file.\nI sent teh memo.";
  await page.fill("#plain", repeated);
  await click(".badge");
  await click(".card input[type=checkbox]");
  await click(".batch");
  assert.equal(await text("#plain"), "I recieved the draft.\nWe received the file.\nI sent the memo.",
    "unchecking one occurrence does not exclude the others");
  await page.keyboard.press(process.platform === "darwin" ? "Meta+z" : "Control+z");
  assert.equal(await text("#plain"), repeated, "one Undo restores the selected fixes");

  // A refresh after Ignore must not silently opt the first correction back in.
  await reset();
  await page.fill("#plain", "I recieved teh memo. We can accomodate them.");
  await click(".badge");
  await click(".card input");
  await click(".card:nth-child(2) .minor");
  await click(".batch");
  assert.equal(await text("#plain"), "I recieved teh memo. We can accommodate them.", "preserve unchecked fixes");

  // A batch must never include an issue from another page, even after going back and forth.
  await reset();
  const firstPage = "I recieved the report.\n".repeat(30);
  const lastPage = "We recieved teh file in order to help.";
  await page.fill("#plain", firstPage + lastPage);
  await click(".badge");
  await click(".next");
  await click(".previous");
  await click(".next");
  await click(".batch");
  assert.equal(await text("#plain"), firstPage + "We received the file in order to help.",
    "review and apply only the corrections after the first 30");
  await page.keyboard.press(process.platform === "darwin" ? "Meta+z" : "Control+z");
  assert.equal(await text("#plain"), firstPage + lastPage, "undo on the second page");

  // An input event clears clickable fixes immediately but the next scan can reuse unchanged lines.
  await reset();
  const paragraphs = "We agreed to meet on Monday.\n".repeat(80);
  await page.fill("#plain", paragraphs + "I recieved it");
  await until(() => hit(".chip"), "initial long draft");
  const scans = () => worker.evaluate(async url => {
    const tab = (await chrome.tabs.query({})).find(tab => tab.url === url);
    const [frame] = await chrome.scripting.executeScript({ target: { tabId: tab.id }, func: () => {
      if (!globalThis.scanSizes) {
        globalThis.scanSizes = [];
        const check = nibCheck;
        globalThis.nibCheck = (text, ...rest) => {
          scanSizes.push(text.length);
          return check(text, ...rest);
        };
      }
      return scanSizes;
    } });
    return frame.result;
  }, page.url());
  await scans();
  await page.keyboard.type(" today.");
  await until(() => hit(".chip"), "correction after typing");
  const sizes = await scans();
  assert.ok(sizes.length && sizes.every(size => size < 100), "no full scan after typing: " + sizes);
  await click(".chip");
  assert.equal(await text("#plain"), paragraphs + "I received it today.");
  await page.fill("#rich", paragraphs + "I recieved it today.");
  await until(() => hit(".chip"), "correction in another editor");
  assert.ok((await scans()).at(-1) >= paragraphs.length, "a different editor starts fresh");

  // A longer fix before the caret must not send the next keystroke into the middle of the sentence.
  for (const selector of ["#plain", "#line", "#rich"]) {
    await reset();
    await page.focus(selector);
    await page.keyboard.press("End");
    await click(".chip");
    assert.equal(await text(selector), fixed);
    await page.keyboard.press(process.platform === "darwin" ? "Meta+z" : "Control+z");
    assert.equal(await text(selector), draft, selector + " native undo");
    await page.keyboard.press("End");
    await click(".chip");
    await page.keyboard.type(" More");
    assert.equal(await text(selector), fixed + " More", selector + " continues at the end");
  }

  // A missing apostrophe should show a fix without the Mac helper or a final period.
  await reset();
  await page.locator("#plain").fill("Let's test this models capabilities");
  await click(".chip");
  assert.equal(await text("#plain"), "Let's test this model's capabilities");
  await page.keyboard.type(" now");
  assert.equal(await text("#plain"), "Let's test this model's capabilities now", "keep typing at the end");

  // The same caret can also be before the correction.
  await reset();
  await page.focus("#rich");
  await page.evaluate(() => getSelection().collapse(document.querySelector("b").firstChild, 3));
  await click(".chip");
  await page.keyboard.type("all ");
  assert.equal(await page.textContent("b"), "We all can ", "keep the caret inside bold text");

  // A correction in the list can be many lines away from the selection.
  await reset();
  const long = draft + "\nThe rest is fine.".repeat(30);
  await page.fill("#plain", long);
  const top = await page.locator("#plain").evaluate(field => {
    field.setSelectionRange(field.value.length - 5, field.value.length - 1, "backward");
    field.scrollTop = field.scrollHeight;
    return field.scrollTop;
  });
  await click(".badge");
  await click(".fix");
  await page.evaluate(() => new Promise(requestAnimationFrame));
  assert.deepEqual(await page.locator("#plain").evaluate(field => [
    field.value.slice(field.selectionStart, field.selectionEnd), field.selectionDirection, field.scrollTop
  ]), ["fine", "backward", top], "keep the selection and scroll position");

  await reset();
  await page.locator("#rich").evaluate(field => {
    field.focus();
    const node = field.lastChild;
    const start = node.data.indexOf("today");
    getSelection().setBaseAndExtent(node, start + 5, node, start);
  });
  await click(".badge");
  await click(".fix");
  assert.deepEqual(await page.evaluate(() => {
    const selection = getSelection();
    return [selection.toString(), selection.anchorOffset > selection.focusOffset];
  }), ["today", true], "keep a backward rich text selection");

  await reset();
  await page.focus("#rich");
  await page.locator("#rich").evaluate(field => field.addEventListener("input", () => {
    document.getElementById("line").focus();
  }, { once: true }));
  await click(".chip");
  assert.equal(await text("#rich"), fixed);
  assert.equal(await page.evaluate(() => document.activeElement.id), "line", "the page can move focus after an edit");

  // Focusing a field from the suggestion list can run the page's own focus handler.
  for (const redirect of [true, false]) {
    await reset();
    await page.focus("#plain");
    await until(() => hit(".chip"), "correction");
    await page.keyboard.press("Alt+Shift+KeyL");
    await until(() => hit(".fix"), "suggestion list");
    await page.locator("#plain").evaluate((field, redirect) => field.addEventListener("focus", () => {
      if (redirect) document.getElementById("line").focus();
      else field.value = "A new draft.";
    }, { once: true }), redirect);
    await click(".fix");
    assert.equal(await text("#line"), draft, "a focus change leaves the other field alone");
    assert.equal(await text("#plain"), redirect ? draft : "A new draft.", "do not edit a stale draft");
  }
  // A single undo must restore the whole draft. A style edit or a dictionary guess needs its own decision.
  const original = "I recieved teh memo in order to help.\nWe can accomodate them today 😄.";
  const corrected = "I received the memo in order to help.\nWe can accommodate them today 😄.";
  await reset();
  await page.locator("#plain").evaluate((field, original) => {
    field.value = original;
    field.focus();
    const caret = field.value.indexOf("them");
    field.setSelectionRange(caret, caret);
    window.changes = [];
    field.addEventListener("input", () => window.changes.push(field.value));
  }, original);
  await until(() => hit(".chip"), "single correction");
  await click(".badge");
  await click(".batch");
  assert.equal(await text("#plain"), corrected, "keep optional style suggestions");
  // Chromium can emit several events for a multi-line insertion. Editors must see only the finished value.
  assert.deepEqual(await page.evaluate(() => [...new Set(window.changes)]), [corrected], "no partial edits");
  assert.equal(await page.locator("#plain").evaluate(field => field.selectionStart), corrected.indexOf("them"));
  await page.keyboard.press(process.platform === "darwin" ? "Meta+z" : "Control+z");
  assert.equal(await text("#plain"), original, "one Undo restores all corrections");

  await reset();
  await page.fill("#line", draft + " I recieved it.");
  await page.locator("#line").evaluate(field => { field.maxLength = field.value.length; });
  await click(".badge");
  await click(".batch");
  assert.equal(await text("#line"), draft + " I recieved it.", "a character limit blocks the whole edit");

  await reset();
  await page.fill("#plain", "I recieved the report . We met in order to review the reprot.");
  await click(".badge");
  await click(".batch");
  assert.equal(await text("#plain"), "I received the report. We met in order to review the reprot.",
    "apply deletions but skip spelling guesses and style");

  await reset();
  await page.fill("#plain", "I recieved teh report.");
  await click(".badge");
  await page.keyboard.press("Enter");
  assert.equal(await text("#plain"), "I recieved teh report.", "opening the list does not focus Apply");
  await click(".badge");
  await click(".card .minor");
  assert.equal(await hit(".batch"), null, "ignoring a spelling issue refreshes the list");

  await reset();
  await page.fill("#plain", original);
  await click(".badge");
  await until(() => hit(".batch"), "batch action");
  await page.locator("#plain").evaluate(field => { field.value = "A different draft."; });
  await click(".batch");
  assert.equal(await text("#plain"), "A different draft.", "a stale list cannot replace new text");

  for (const [selector, value] of [["#rich", original], ["#plain", "I recieved the reprot in order to help."]]) {
    await reset();
    await page.fill(selector, value);
    await click(".badge");
    await until(() => hit(".card"), "suggestion cards");
    assert.equal(await hit(".batch"), null, "no bulk edit for rich text or guesses");
  }
} finally {
  await context.close();
}
console.log("Browser correction tests passed.");
