// Real Chromium extension, synthetic X composers and a deterministic Mac helper.
import assert from "node:assert/strict";
import { mkdtemp, rm } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";
import { setTimeout as delay } from "node:timers/promises";

const { chromium } = await import(process.env.NIB_PLAYWRIGHT || "playwright");
const extension = fileURLToPath(new URL("../Browser", import.meta.url));
const profile = await mkdtemp(path.join(os.tmpdir(), "nib-tweet-"));
const draft = "We just shipped Nib today.";
const rewrite = "We shipped Nib today.";
const fixture = `<!doctype html><style>
  body{margin:90px} [contenteditable]{width:480px;min-height:50px;border:1px solid;margin:32px 0}
  </style><main>
  <div role="textbox" data-testid="tweetTextarea_0" contenteditable id="post"><div><span>${draft}</span></div></div>
  <div data-testid="tweetTextarea_1"><div role="textbox" contenteditable id="reply">${draft}</div></div>
  <div data-testid="dmComposerTextInput" contenteditable id="dm">Private message</div>
  <input id="search" type="search"><button id="publish">Post</button></main>
  <script>window.posts=0;publish.onclick=()=>window.posts++;</script>`;

let context;
try {
  context = await chromium.launchPersistentContext(profile, { channel: "chromium", headless: true,
    args: [`--disable-extensions-except=${extension}`, `--load-extension=${extension}`] });
  const worker = context.serviceWorkers()[0] ?? await context.waitForEvent("serviceworker");
  const page = await context.newPage();
  page.on("pageerror", error => console.error("Fixture error:", error.message));
  await context.route("**/*", route => route.fulfill({ contentType: "text/html", body: fixture }));
  await worker.evaluate(() => {
    globalThis.requests = [];
    chrome.runtime.sendNativeMessage = (host, message) => new Promise(resolve => {
      globalThis.requests.push({ host, ...message });
      globalThis.answerTweet = resolve;
    });
  });
  async function overlay() {
    return worker.evaluate(async url => {
      const tab = (await chrome.tabs.query({})).find(t => t.url === url);
      const [frame] = await chrome.scripting.executeScript({ target: { tabId: tab.id }, func: () => {
        const host = document.querySelector("[data-nib-root]");
        const root = host && chrome.dom.openOrClosedShadowRoot(host);
        const visible = Array.from(root?.querySelectorAll("button") ?? []).filter(b => b.getClientRects().length);
        const buttons = Object.fromEntries(visible.map(b => {
          const box = b.getBoundingClientRect();
          return [b.textContent, [box.x + box.width / 2, box.y + box.height / 2]];
        }));
        const status = root?.querySelector(".tweet-preview");
        return { buttons, focusedButton: root?.activeElement?.textContent,
          status: status?.getClientRects().length ? status.textContent : "" };
      } });
      return frame.result;
    }, page.url());
  }
  const buttons = async () => (await overlay()).buttons;
  async function until(probe, description) {
    const deadline = Date.now() + 5000;
    do {
      const result = await probe();
      if (result) return result;
      await delay(50);
    } while (Date.now() < deadline);
    const state = await page.evaluate(() => ({
      text: globalThis.controlledText, selection: globalThis.controlledSelection,
      visible: document.querySelector('[data-testid="tweetTextarea_2"] [contenteditable]')?.innerText,
      pasteSelection: globalThis.pasteSelection
    }));
    throw new Error("Timed out waiting for " + description + " " + JSON.stringify(state));
  }
  const offer = "Rewrite as tweet", use = "Use tweet";
  const at = label => until(async () => (await buttons())[label], label);
  const click = async label => page.mouse.click(...await at(label));
  const requests = () => worker.evaluate(() => globalThis.requests);
  const respond = value => worker.evaluate(value => globalThis.answerTweet(value), value);
  async function request(number, expected = draft) {
    await click(offer);
    const sent = await until(async () => (await requests())[number - 1], "native request " + number);
    assert.equal(sent.host, "com.nib.bridge");
    assert.equal(sent.tweet, true);
    assert.equal(sent.text.trim(), expected);
  }
  async function absent(label) {
    await delay(450); // Let the normal debounce finish before checking that the button stays hidden.
    assert.equal((await buttons())[label], undefined, label + " should be hidden on " + page.url());
  }

  await page.goto("https://x.com/home");
  await page.locator("#post").click();
  await at(offer);
  assert.equal((await requests()).length, 0, "recognition must not start a rewrite");
  await request(1);
  await respond({ status: "tweet", replacement: rewrite });
  await at(use);
  assert.equal(await page.locator("#post").innerText(), draft, "preview leaves the original intact");
  await click("Cancel");
  assert.equal(await page.locator("#post").innerText(), draft);

  await request(2);
  await click("Cancel");
  await click(offer);
  await at("Cancel");
  assert.equal((await requests()).length, 2, "a retry shares the unfinished generation for this draft");
  await page.locator("#reply").click({ position: { x: 8, y: 12 } });
  await respond({ status: "tweet", replacement: rewrite });
  await absent(use);
  assert.equal(await page.locator("#reply").innerText(), draft, "a late answer cannot change another composer");

  await request(3);
  await respond({ status: "tweet", replacement: rewrite });
  await click(use);
  assert.equal(await page.locator("#reply").innerText(), rewrite);
  assert.equal(await page.locator("#post").innerText(), draft);
  assert.equal(await page.evaluate(() => window.posts), 0);
  await page.keyboard.press(process.platform === "darwin" ? "Meta+z" : "Control+z");
  assert.equal(await page.locator("#reply").innerText(), draft, "Undo restores the draft");

  await page.locator("#post").click();
  await request(4);
  await page.locator("#post").fill("A new draft.");
  await respond({ status: "tweet", replacement: rewrite });
  await absent(use);
  assert.equal(await page.locator("#post").innerText(), "A new draft.");
  await at(offer);
  await worker.evaluate(() => chrome.storage.local.set({ context: false }));
  await absent(offer);
  await worker.evaluate(() => chrome.storage.local.set({ context: true }));
  await at(offer);
  for (const field of ["#dm", "#search"]) {
    await page.locator(field).click();
    await absent(offer);
  }
  for (const url of ["https://x.com/messages/123", "https://x.com/i/chat", "https://example.org/compose"]) {
    await page.goto(url);
    await page.locator("#post").click();
    await absent(offer);
  }
  // A controlled rich editor stores a second copy of the text in application state.
  // A DOM-only change can look correct until the next render, then disappear.
  await page.goto("https://x.com/compose/post");
  const require = createRequire(process.env.NIB_PLAYWRIGHT || import.meta.url);
  for (const script of ["react/umd/react.production.min.js", "react-dom/umd/react-dom.production.min.js",
    "immutable/dist/immutable.min.js", "draft-js/dist/Draft.js"]) {
    const [name, ...parts] = script.split("/");
    const root = path.dirname(require.resolve(name + "/package.json"));
    await page.addScriptTag({ path: path.join(root, ...parts) });
  }
  await page.evaluate(draft => {
    const container = document.createElement("div");
    container.dataset.testid = "tweetTextarea_2";
    document.body.prepend(container);
    const { Editor, EditorState, ContentState } = Draft;
    container.addEventListener("paste", () => { globalThis.pasteSelection = globalThis.controlledSelection; }, true);
    function Composer() {
      const [state, setState] = React.useState(() => EditorState.createWithContent(ContentState.createFromText(draft)));
      globalThis.controlledText = state.getCurrentContent().getPlainText();
      globalThis.controlledSelection = state.getSelection().toJS();
      return React.createElement(Editor, { editorState: state, onChange: setState });
    }
    ReactDOM.createRoot(container).render(React.createElement(Composer));
  }, draft);
  const controlled = page.locator('[data-testid="tweetTextarea_2"] [contenteditable=true]');
  await controlled.click();
  await request(5);
  await respond({ status: "tweet", replacement: rewrite });
  await click(use);
  await until(() => page.evaluate(text => globalThis.controlledText === text, rewrite), "updated Draft.js state");
  await page.keyboard.press(process.platform === "darwin" ? "Meta+z" : "Control+z");
  await until(() => page.evaluate(text => globalThis.controlledText === text, draft), "undo in Draft.js");
  assert.equal(await page.evaluate(() => window.posts), 0);
  assert.equal(await controlled.innerText(), draft, "Undo restores the visible Draft.js text");
  await controlled.press("End");
  await controlled.press("Enter");
  await page.keyboard.insertText("The tests passed.");
  const multiline = draft + "\nThe tests passed.";
  const combined = rewrite + "\nThe tests passed.";
  await request(6, multiline);
  await respond({ status: "tweet", replacement: combined });
  await click(use);
  await until(() => page.evaluate(text => globalThis.controlledText === text, combined), "replace a multi-paragraph Draft.js draft");
  await absent("Close");
  await absent("Cancel");
  await page.keyboard.press(process.platform === "darwin" ? "Meta+z" : "Control+z");
  await until(() => page.evaluate(text => globalThis.controlledText === text, multiline), "restore both paragraphs in Draft.js");
  assert.equal((await requests()).length, 6);
  // X opens its compose dialog inside the page and keeps keyboard focus in that dialog.
  await page.goto("https://x.com/compose/post");
  const dialogDraft = "We packed lunch, it's ready for the hike.";
  await page.evaluate(text => {
    const dialog = document.createElement("section");
    dialog.setAttribute("role", "dialog");
    dialog.setAttribute("aria-modal", "true");
    dialog.innerHTML = '<button id="back">Back</button><div data-testid="tweetTextarea_0" id="modal-post" contenteditable="true"></div>';
    document.body.replaceChildren(dialog);
    document.querySelector("#modal-post").textContent = text;
    document.addEventListener("focusin", event => {
      if (dialog.isConnected && !dialog.contains(event.target)) document.querySelector("#back").focus();
    });
  }, dialogDraft);
  await page.locator("#modal-post").click();
  await request(7, dialogDraft);
  assert.equal((await overlay()).status, "Rewriting tweet…", "show progress inside the compose dialog");
  assert.equal(await page.evaluate(() => document.activeElement.id), "modal-post", "a pointer click keeps the caret in the draft");
  // A page can refresh its accessible label without changing the draft.
  await page.locator("#modal-post").evaluate(e => e.setAttribute("aria-label", "Post text"));
  await delay(250);
  assert.equal((await overlay()).status, "Rewriting tweet…");
  await respond({ status: "no-change" });
  await until(async () => (await overlay()).status.includes("Your draft is unchanged"), "visible no-change feedback");
  await click("Cancel");
  await request(8, dialogDraft);
  await respond({ status: "disconnected" });
  await until(async () => (await overlay()).status.includes("Could not reach Nib"), "visible connection error");
  await click("Cancel");
  // Tab into the rewrite action and leave keyboard focus on Cancel through a re-render.
  await at(offer);
  const tabOrder = [];
  for (let index = 0; index < 8 && (await overlay()).focusedButton !== offer; index++) {
    await page.keyboard.press("Tab");
    tabOrder.push((await overlay()).focusedButton ?? await page.evaluate(() => document.activeElement.id || document.activeElement.tagName));
  }
  assert.equal((await overlay()).focusedButton, offer, "tab order: " + tabOrder.join(", "));
  await page.keyboard.press("Enter");
  await until(async () => (await requests()).length === 9, "keyboard rewrite request");
  assert.equal((await overlay()).focusedButton, "Cancel");
  await page.locator("#modal-post").evaluate(e => e.setAttribute("aria-label", "Compose a post"));
  await respond({ status: "tweet", replacement: "Lunch is packed for the hike." });
  await at(use);
  assert.equal((await overlay()).focusedButton, "Cancel", "the response preserves keyboard focus");
  await click(use);
  assert.equal(await page.locator("#modal-post").innerText(), "Lunch is packed for the hike.");
  // X removes the modal subtree on dismissal. A later composer still gets its own controls.
  await page.evaluate(text => {
    document.querySelector('[role="dialog"]').remove();
    const post = document.createElement("div");
    post.contentEditable = "true";
    post.dataset.testid = "tweetTextarea_0";
    post.id = "reopened";
    post.textContent = text;
    document.body.append(post);
  }, draft);
  await page.locator("#reopened").click();
  await request(10);
  await respond({ status: "no-change" });
  await until(async () => (await overlay()).status.includes("Your draft is unchanged"), "feedback after closing the dialog");

  // A reply box at the bottom leaves room only above it. Test real clicks, since a visible
  // suggestion can still be covered by the rewrite button in the same row.
  await page.goto("https://x.com/home");
  const reply = "I recieved teh report from Anna yesterday.";
  await page.locator("#post").evaluate((field, text) => {
    field.style.cssText = "position:fixed;bottom:0;left:40px;width:600px;height:120px;margin:0";
    field.textContent = text;
    field.focus();
    getSelection().collapse(field.firstChild, text.length);
  }, reply);
  await at(offer);
  await click("+1");
  assert.ok((await buttons()).Close, "+1 opens the list above a bottom-anchored composer");
  assert.equal((await requests()).length, 10, "+1 must not start a tweet rewrite");
  await click("Close");
  await request(11, reply);
  await respond({ status: "no-change" });
  await until(async () => (await overlay()).status.includes("Your draft is unchanged"), "rewrite at the bottom");
  await click("Cancel");
  await click("✓received");
  assert.equal(await page.locator("#post").innerText(), reply.replace("recieved", "received"));
  await page.goto("https://x.com/home");
  await page.locator("#post").click();
  await request(12);
  await respond({ status: "busy" });
  await at("Retry");
  await absent(use);
  assert.equal((await requests()).length, 12, "transient failure does not resend automatically");
  const cdp = await page.context().newCDPSession(page);
  await cdp.send("DOM.enable");
  async function retryBackendNode() {
    const { nodes } = await cdp.send("Accessibility.getFullAXTree");
    return nodes.find(({ role, name }) => role?.value === "button" && name?.value === "Retry")?.backendDOMNodeId;
  }
  const initialRetry = await retryBackendNode();
  assert.ok(initialRetry, "Retry must appear in the accessibility tree");
  const { object } = await cdp.send("DOM.resolveNode", { backendNodeId: initialRetry });
  await cdp.send("Runtime.callFunctionOn", {
    objectId: object.objectId, functionDeclaration: "function () { this.click(); }"
  });
  await delay(450);
  assert.equal((await requests()).length, 12, "a scripted click must not resend");
  await click("Retry");
  let retried = await until(async () => (await requests())[12], "pointer retry");
  assert.equal(retried.text.trim(), draft);
  await absent("Retry");
  await respond({ status: "timeout" });
  await at("Retry");
  const keyboardRetry = await retryBackendNode();
  assert.ok(keyboardRetry);
  await cdp.send("DOM.focus", { backendNodeId: keyboardRetry });
  await page.keyboard.press("Enter");
  retried = await until(async () => (await requests())[13], "keyboard retry");
  assert.equal(retried.text.trim(), draft);
  assert.equal((await overlay()).focusedButton, "Cancel", "focus stays in preview while retry is pending");
  await cdp.detach();
  await respond({ status: "invalid" });
  await until(async () => (await overlay()).status.includes("cannot be rewritten"), "permanent failure");
  await absent("Retry");
  assert.equal(await page.locator("#post").innerText(), draft, "retry never applies changes by itself");
  assert.equal(await page.evaluate(() => window.posts), 0);
  await click("Cancel");

  await request(15);
  await respond({ status: "disconnected" });
  await at("Retry");
  await page.locator("#post").fill("An edited draft.");
  await absent("Retry");
  assert.equal((await requests()).length, 15, "editing dismisses Retry without resending");

  // A successful Retry previews a replacement and resends the draft with its whitespace intact.
  const spacedDraft = draft.replace(" ", "  ").replace(/ (\S+)$/, "\n\n$1");
  assert.match(spacedDraft, /\S {2}\S[\s\S]*\S\n\n\S/, "fixture needs meaningful interior whitespace");
  const rawDraft = () => page.locator("#post").evaluate(element => element.textContent);
  await page.goto("https://x.com/home");
  // Set the text node directly: typed input may turn repeated spaces into non-breaking spaces.
  await page.locator("#post").evaluate((element, text) => { element.textContent = text; }, spacedDraft);
  await page.locator("#post").click();
  await request(16, spacedDraft);
  const busySent = (await requests())[15];
  await respond({ status: "busy" });
  await at("Retry");
  await absent(use);
  assert.equal((await requests()).length, 16, "busy does not resend automatically");
  await click("Retry");
  const retrySent = await until(async () => (await requests())[16], "retry after busy");
  assert.equal(retrySent.host, "com.nib.bridge");
  assert.equal(retrySent.tweet, true);
  assert.equal(retrySent.text, busySent.text, "Retry resends the exact raw payload");
  await respond({ status: "tweet", replacement: rewrite });
  await at(use);
  await absent("Retry");
  assert.equal((await requests()).length, 17, "one explicit Retry sends exactly one request");
  assert.equal(await rawDraft(), spacedDraft, "a successful retry only previews the replacement");
  assert.equal(await page.evaluate(() => window.posts), 0, "a successful retry never publishes");
  await click("Cancel");
  await absent(use);
  assert.equal(await rawDraft(), spacedDraft, "cancelling the retried preview keeps the draft");
  assert.equal(await page.evaluate(() => window.posts), 0);
  console.log("X composer detection, accept, cancel, undo, stale drafts, exclusions and manual Retry passed.");
} finally {
  await context?.close();
  await rm(profile, { recursive: true, force: true });
}
