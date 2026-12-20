"use strict";
// Time local checks after edits. Run with Node, optionally passing another build's Browser folder.
// Excludes the typing delay, DOM layout and model calls. Verify each result outside the timed section.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const dir = process.argv[2] || path.join(__dirname, "..", "Browser");
for (const file of ["words.js", "engine.js", "sentences.js"]) {
  vm.runInThisContext(fs.readFileSync(path.join(dir, file), "utf8"), { filename: file });
}
const ignored = new Set(), personal = new Set();
function full(text) {
  const sentences = nibSentences(text);
  const issues = nibCheck(text, true, ignored, personal, sentences);
  return { text, sentences, issues };
}
const check = globalThis.nibCheckDraft || full;
const lines = Array.from({ length: 450 }, (_, i) =>
  i % 35 ? "We are planning a meeting to discuss release " + i + " next week." : "I recieved the report for " + i + ".");
let previous;
const times = [];
for (let i = 0; i < 65; i++) {
  // Alternate inserts, replacements and deletions near the beginning, middle and end.
  const row = [2, 225, 449][i % 3];
  lines[row] = ["I recieved it.", "I received it yesterday.", ""][Math.floor(i / 3) % 3];
  const text = lines.join("\n");
  const start = performance.now();
  previous = check(text, true, ignored, personal, previous);
  if (i >= 5) times.push(performance.now() - start);
  const expected = full(text);
  assert.deepEqual(previous.sentences, expected.sentences);
  assert.deepEqual(previous.issues, expected.issues);
}
times.sort((a, b) => a - b);
const median = (times[times.length / 2 - 1] + times[times.length / 2]) / 2;
const p95 = times[Math.ceil(times.length * 0.95) - 1];
console.log(`${lines.length} lines, ${previous.text.length} characters, ${times.length} edits. Median ${median.toFixed(3)} ms, p95 ${p95.toFixed(3)} ms.`);
