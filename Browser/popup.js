"use strict";

const enabled = document.querySelector("#enabled");
const site = document.querySelector("#site");
const model = document.querySelector("#context");
const host = document.querySelector("#host");
const error = document.querySelector("#error");
let tab;
let revision = 0;

// A setting is on until the user turns it off. With optIn it is off until the user turns it on.
function bind(settings, input, key, inverse = false, optIn = false) {
  input.checked = optIn ? settings[key] === true : inverse ? settings[key] !== true : settings[key] !== false;
  input.disabled = false;
  input.addEventListener("change", async () => {
    revision++;
    error.textContent = "";
    const next = input.checked;
    input.disabled = true;
    try {
      await chrome.storage.local.set({ [key]: inverse ? !next : next });
    } catch {
      input.checked = !next;
      error.textContent = "Nib could not save this setting. Try again.";
    } finally {
      input.disabled = false;
    }
    showStatus(input === enabled || input === site);
  });
}

async function init() {
  document.querySelector("#version").textContent = "v" + chrome.runtime.getManifest().version;
  const [current] = await chrome.tabs.query({ active: true, currentWindow: true });
  const url = current?.url && new URL(current.url);
  if (["http:", "https:"].includes(url?.protocol)) tab = current;
  const keys = ["enabled", "context", "style", "log"];
  if (tab) keys.push("paused:" + url.origin);
  const settings = await chrome.storage.local.get(keys);
  bind(settings, enabled, "enabled");
  bind(settings, model, "context");
  bind(settings, document.querySelector("#style"), "style");
  bind(settings, document.querySelector("#log"), "log", false, true);
  host.textContent = tab ? url.host : "No website selected";
  if (tab) bind(settings, site, "paused:" + url.origin, true);
  await showStatus();
}

function say(text, warn = false, connect = false) {
  const status = document.querySelector("#status");
  status.textContent = text;
  status.classList.toggle("warn", warn);
  document.querySelector("#connect").hidden = !model.checked || !connect;
}

async function showStatus(resuming = false) {
  // A slow frame can answer after the user has paused checking or changed the model setting.
  const request = ++revision;
  if (!enabled.checked) return say("Checking is off. Turn on “Enable checking” to resume.");
  if (!tab) return say("Open a website to check your text. Nib cannot check browser pages.");
  if (!site.checked) return say("Nib is paused here. Turn on “Check this site” to resume.");
  if (resuming) {
    // On resume the page waits 180 ms before checking the field. An immediate count would be zero.
    say("Nib is checking this page…");
    await new Promise(resolve => setTimeout(resolve, 250));
    if (request !== revision) return;
  }
  let answer = null;
  try {
    // Every frame hears this. The frame that holds the text field answers first, the top page a moment later.
    answer = await chrome.tabs.sendMessage(tab.id, { type: "nib:status" });
  } catch {
    answer = null;
  }
  if (request !== revision) return;
  if (!answer?.running) {
    // A tab that opened before the extension loaded may have no page script yet.
    try {
      await chrome.scripting.executeScript({ target: { tabId: tab.id, allFrames: true }, files: ["content.js"] });
      if (request === revision) say("Nib started. Click a text field and start typing.", false, true);
    } catch {
      if (request === revision) say("Nib cannot check this page. Check site access in your browser’s extension settings.", true);
    }
    return;
  }
  if (!answer.enabled) return say("Nib is paused in this field. Reload the page and try again.", true);
  // Google Docs and similar editors draw their text as a picture.
  if (answer.unsupported) {
    // A document has the "Check document" button in the page. Sheets and slides have no such button.
    if (answer.docsPanel) return say("In Google Docs, click “Check document” at the lower right of the page.");
    return say("Nib cannot check this page as you type. Select text and press Control-Option-F to open the Nib editor.", true);
  }
  if (!answer.editor) return say("Click a text field and start typing. Nib checks when you pause.", false, answer.model !== "on");
  const count = answer.issues === 1 ? "1 suggestion" : answer.issues + " suggestions";
  const result = answer.issues ? "Nib found " + count + ". Click an underline to review." : "Nib has no suggestions for this field.";
  const state = model.checked && answer.model;
  const detail = state === "off" ? " The Mac model is not connected." : state === "on" ? " The Mac model is connected." : "";
  say(result + detail, state === "off", state !== "on");
}
init().catch(() => say("Nib could not load your settings. Close this popup and try again.", true));
