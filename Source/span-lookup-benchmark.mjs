// Compare isolated rich-text span matching. This is not browser or app latency.
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const current = fileURLToPath(new URL("../Browser", import.meta.url));
function load(folder) {
  const source = fs.readFileSync(path.join(folder, "content.js"), "utf8");
  const start = source.indexOf("  function singleSegment(");
  const end = source.indexOf("\n  function replacementRange(", start);
  assert.ok(start >= 0 && end > start, "could not isolate the production span matcher");
  // Compile in this realm so both arms use the same warmed JS engine.
  return vm.runInThisContext(`(${source.slice(start, end).trim()})`);
}

const segments = Array.from({ length: 450 }, (_, i) => ({ start: i * 41, end: i * 41 + 40 }));
const data = { segments };
const queries = segments.flatMap(({ start, end }) => [
  { start: start + 3, end: start + 11 }, // in one span
  { start: end - 1, end: end + 2 }, // crosses formatting
  { start: end, end }, // exact endpoint; match earlier span
  { start: end, end: end + 1 }, // no single span
]);
const adjacent = { segments: [{ start: 0, end: 5 }, { start: 5, end: 10 }] }; // shared boundary; not measured
const args = process.argv.slice(2);
const testOnly = args.includes("--test-only"); // check matches without measuring
const base = args.find(arg => arg !== "--test-only");
const pair = base ? [["base", load(path.resolve(base))]] : [];
pair.push(["candidate", load(current)]);
for (const [, lookup] of pair) {
  for (const issue of queries) assert.equal(lookup(data, issue),
    segments.find(segment => segment.start <= issue.start && segment.end >= issue.end));
  // An insertion at the shared boundary belongs to the left span.
  assert.equal(lookup(adjacent, { start: 5, end: 5 }), adjacent.segments[0]);
}
if (testOnly) process.exit();
const results = Object.fromEntries(pair.map(([name]) => [name, []]));
let found = 0;
for (let run = 0; run < 12; run++) {
  for (const [name, lookup] of run % 2 ? pair.slice().reverse() : pair) {
    const started = performance.now();
    for (let turn = 0; turn < 120; turn++) {
      for (const issue of queries) if (lookup(data, issue)) found++;
    }
    if (run >= 2) results[name].push(performance.now() - started);
  }
}
assert.equal(found, 12 * 120 * pair.length * 2 * segments.length);
for (const [name, samples] of Object.entries(results)) {
  const ordered = samples.toSorted((a, b) => a - b);
  const median = (ordered[4] + ordered[5]) / 2;
  console.log(JSON.stringify({ name, operationsPerRun: queries.length * 120, median, samples }));
}
