"use strict";
// Run the real service worker with a slow model and a clock we can advance.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

const listeners = [], timers = new Set(), requests = [];
const channel = {
  postMessage: request => requests.push(request),
  onMessage: { addListener: handler => { channel.deliver = handler; } },
  onDisconnect: { addListener: handler => { channel.disconnect = handler; } }
};
const chrome = { runtime: {
  connectNative: () => channel,
  onMessage: { addListener: handler => listeners.push(handler) },
  onInstalled: { addListener() {} }, onStartup: { addListener() {} }
} };
vm.runInNewContext(fs.readFileSync(__dirname + "/../Browser/background.js", "utf8"), {
  chrome, URL, setTimeout(fn, delay) {
    const timer = { fn, delay };
    timers.add(timer);
    return timer;
  }, clearTimeout: timer => timers.delete(timer)
});

function check(text, options = {}, origin = "https://a.test") {
  const responses = [];
  for (const listener of listeners) {
    listener({ type: "nib:sentence", text, ...options }, { origin, tab: {} }, answer => responses.push(answer));
  }
  return responses;
}

const draft = "I recieved it.";
const same = Array.from({ length: 12 }, () => check(draft));
assert.equal(requests.length, 1, "one pending check for an unchanged sentence");
const distinct = [check(draft, { before: "We met today." }), check(draft, { improve: true }),
  check(draft, {}, "https://b.test"), check("Another sentence.")];
assert.equal(requests.length, 5, "separate requests for different context, mode, site and text");
channel.deliver({ id: requests[0].id, status: "model", replacement: "I received it." });
for (const answer of [...same, check(draft)]) {
  assert.equal(answer.length, 1);
  assert.equal(answer[0].replacement, "I received it.");
}
assert.equal(requests.length, 5, "the completed answer stays cached");
assert.ok(distinct.every(answer => !answer.length));
channel.disconnect();
assert.ok(distinct.every(answer => answer.length === 1 && answer[0].status === "disconnected"));

const failed = [check("Another sentence."), check("Another sentence.")];
const previous = requests.at(-1);
for (const timer of timers) if (timer.delay === 30000) timer.fn();
assert.ok(failed.every(answer => answer[0]?.status === "timeout"));
const retry = check("Another sentence.");
assert.notEqual(previous.id, requests.at(-1).id, "a timeout allows a retry");
channel.deliver({ id: previous.id, status: "model", replacement: "Late answer." });
assert.equal(retry.length, 0);
channel.deliver({ id: requests.at(-1).id, status: "no-change" });
assert.equal(retry[0].status, "no-change");
console.log("Model request sharing, separation, timeout, retry and disconnect passed.");
