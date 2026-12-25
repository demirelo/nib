"use strict";
// Logic tests for the browser checker. Run with: node Source/browser-test.js
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const dir = path.join(__dirname, "..", "Browser");
for (const file of ["words.js", "engine.js", "sentences.js"]) {
  vm.runInThisContext(fs.readFileSync(path.join(dir, file), "utf8"), { filename: file });
}

let passed = 0;
let failed = 0;
function expect(condition, name) {
  if (condition) passed++;
  else {
    failed++;
    console.log("FAIL  " + name);
  }
}
function fixes(text) {
  return nibCheck(text, true, new Set(), new Set()).map(issue => issue.fragment + ">" + (issue.replacements[0] ?? ""));
}

expect(fixes("I recieved the report.").join() === "recieved>received", "typo");
expect(fixes("I should of gone.").join() === "should of>should have", "modal have");
expect(fixes("I could of course go.").length === 0, "of course is fine");
expect(fixes("It is a error.").join() === "a>an", "article");
expect(fixes("This is fine.").length === 0, "clean text");
const possessive = "Let's test this models capabilities";
expect(fixes(possessive).join() === "models>model's", "missing possessive before the sentence ends");
expect(fixes("Let's test these models capabilities").join() === "models>models'", "plural possessive");
expect(fixes("Let’s test this models capabilities.").join() === "models>model’s", "match curly apostrophes");
expect(fixes("Check this new systems performance.").join() === "systems>system's", "edit only the owner");
expect(fixes("Please check this models accuracy before the meeting.").join() === "models>model's", "before a meeting");
expect(fixes("Compare these systems performance after the update.").join() === "systems>systems'", "after an update");
expect(fixes("Check this servers latency during the test.").join() === "servers>server's", "during a test");
expect(fixes("TEST THIS MODELS ACCURACY").join() === "MODELS>MODEL'S", "keep capitals");
expect(fixes('"Let\'s test this models capabilities"').join() === "models>model's", "quoted draft");
expect(fixes("Let's see what this models capabilities are.").join() === "models>model's", "following verb");
expect(fixes("Test this models accuracy and check these tools capabilities.").join() === "models>model's,tools>tools'",
  "two owners in one sentence");
expect(nibCheck(possessive, false, new Set(), new Set(["models"])).length === 0, "respect the personal dictionary");
for (const text of [
  "This models capabilities accurately.", "A test that models performance.", "I think this models speed well.",
  "Let's test these models.", "Let's test this model's capabilities.", "Compare the models’ capabilities.",
  "Let's test these models' capabilities.", "Check these models work.", "Check these models speed up the task.",
  "Review this systems performance report.", "Check these systems reliability metrics.",
  "Check this models.txt file.", "Test this #models performance.", "Test this models capability.txt.",
  "Use `test this models capabilities` here."
]) expect(fixes(text).length === 0, "leave the sentence alone: " + text);
expect(fixes("See https://exmaple.com/recieve now.").length === 0, "links are protected");
expect(fixes("Mail recieve@exmaple.com now.").length === 0, "emails are protected");
expect(fixes("Run `recieve` now.").length === 0, "inline code is protected");
expect(fixes("The the cat sat.").join() === "The the>The", "repeated word");
for (const correct of ["The people who love it are happy.", "Those who know this are here.", "He gave her her book."]) {
  expect(fixes(correct).length === 0, "no mark on correct text: " + correct);
}
expect(fixes("I think that it are late.").join() === "it are>it is", "agreement directly after that");
expect(fixes("I saw her her.").join() === "her her>her", "repeated her at the end of a sentence");
expect(fixes("I recieved #teh from @adress.").join() === "recieved>received", "fix only the prose beside a hashtag and a handle");
expect(fixes("I recieved teh file from /tmp/teh and saved it as teh.txt.").join() === "recieved>received,teh>the",
  "keep file names and paths intact while fixing the surrounding prose");
expect(fixes("I should of saved #teh at /tmp/teh in a update.").join() === "should of>should have,a>an",
  "fix grammar around protected words");
// Check the other side of each guard. A real error must still get the same small edit.
for (const [text, fix] of [
  ["I think they is late.", "they is>they are"],
  ["Yesterday we was happy.", "we was>we were"],
  ["Every week she have ten meetings.", "she have>she has"],
  ["He says she are late.", "she are>she is"],
  ["Tell me if she have time.", "she have>she has"],
  ["They said he don’t know.", "he don’t>he doesn’t"],
  ["I are happy.", "I are>I am"],
  ["Anna said, “He are late.”", "He are>He is"],
  ["The day ended. We has more time.", "We has>We have"],
  ["I know that she had wrote it.", "had wrote>had written"],
  ["He has saw the report.", "has saw>has seen"],
  ["This is is an error.", "is is>is"],
  ["A update is ready.", "A>An"],
  ["We can meet at 3 pm.\nShe have time.", "She have>She has"]
]) expect(fixes(text).join() === fix, "check the clause: " + text);
expect(nibCheck("I recieved it.", true, new Set(["spell:recieved"]), new Set()).length === 0, "ignored key");
expect(nibCheck("I use zkfoo daily.", true, new Set(), new Set(["zkfoo"])).length === 0, "personal dictionary");

expect(fixes("thi sis a chapter in may life.").join() === "thi sis>this is", "misplaced space");
expect(fixes("I wil lgo there.").join() !== "", "misplaced space, other direction");
expect(fixes("The zkfoo bar is open.").every(f => !f.includes(" ")), "unknown word keeps its neighbour");

// Text in another language gets no English checks. From a user report: German words were underlined.
expect(fixes("Sorry für die späte Antwort! Wir sind nur 4 Personen momentan und sind kurz vor dem Release.").length === 0, "German text is not checked as English");
expect(fixes("Lass uns vielleicht.").length === 0, "short German sentence");
expect(fixes("Merci beaucoup pour votre réponse rapide, je vous appelle demain.").length === 0, "French text");
expect(fixes("Gracias por tu ayuda con el proyecto, nos vemos el lunes.").length === 0, "Spanish text");
expect(fixes("Lass uns vielleicht morgen telefonieren. I recieved the report.").join() === "recieved>received", "mixed languages: English sentence still checked");
expect(fixes("We walked home. Lass uns vielleicht morgen telefonieren. I recieved the report. We left at noon.").join() === "recieved>received", "language filtering preserves the sole finding among clean multilingual sentences");
expect(fixes("I recieved teh report form him and it was vrey good.").length >= 3, "English with several typos stays English");
expect(nibLanguage("Wir sind kurz vor dem Release.") === "other" && nibLanguage("We are close to the release.") === "en", "language of a sentence");

// The word list lacks some short and irregular forms. From a user report: "A human has to read" was underlined.
expect(fixes("A human has to read the spec.").length === 0, "has is a word");
for (const word of "has began blew forgave forgiven heard held paid woken withdrew".split(" ")) {
  expect(fixes("Then it " + word + " there.").length === 0, "irregular form: " + word);
}

// From a user report: a check of a real document marked "using" as "suing". The word list lacked many
// common words. These are correct and must get no spelling mark.
for (const word of `using earlier newest cheaper larger fewer box byte cookie database download coordinate desktop
    checklist clipboard shortcut dialog behaviour baseline timeout keyword startup workspace rewritten newer
    stronger deeper broader slower lowest smallest filename homepage prioritize uninstall widget pixel
    easier happiest taller wisest nicer making hoping used tied`.split(/\s+/)) {
  expect(fixes("We " + word + " here.").every(fix => !fix.startsWith(word + ">")), "common word: " + word);
}
// Real typos must still get a mark, also ones that look like a word with an ending.
for (const typo of "recieve teh wierd definately seperate adress goverment enviroment tommorow usign earlyer boxx thier".split(" ")) {
  expect(fixes("We " + typo + " here.").some(fix => fix.startsWith(typo + ">")), "typo still marked: " + typo);
}

// Every labelled sentence must get the right language, or English text would lose its checks.
const labelled = fs.readFileSync(path.join(__dirname, "eval-cases.tsv"), "utf8").split("\n")
  .filter(line => line && !line.startsWith("#")).map(line => line.split("\t"));
// The older sets hold a few German sentences too.
const german = /[äöüß]|\b(?:Wir|Lass|Ich|Das|Der)\b/;
for (const [set, text, target] of labelled) {
  const expected = set === "other" || german.test(text) ? "other" : "en";
  expect(nibLanguage(text) === expected, "language " + expected + ": " + text);
  if (set === "reported" && text === target) {
    expect(nibCheck(text, false, new Set(), new Set()).length === 0, "no false alarm: " + text);
  }
}

// From a review: English text with typos, names or accents lost every check, because it counted as another language.
// Each row: the text, and a typo that must be flagged ("" where the checker has no rule for the typo).
for (const [text, typo] of [
  ["Recieved teh documnets yesterday, thnaks!", "teh"],
  ["Teh quik brwon fox jumsp.", "Teh"],
  ["Meeting moved, pls confrim attendence asap.", "confrim"],
  ["Plz fix asap thx", ""],
  ["Deployed Kubernetes Grafana dashbords yesterday.", "dashbords"],
  ["I recieved Zoë Müller's résumé.", "recieved"],
  ["Plese send the résumé to Zoë Müller.", ""],
  ["Naïve Bayes beats teh baseline.", "teh"],
  ["Might've hapened.", "hapened"],
  ["Should've, might've recieved more.", "recieved"],
  ["Flying form Las Vegas to Los Angelas tomorow.", "tomorow"],
  ["MIT et al. recieved funding.", "recieved"],
  ["Come quickly!", ""],
  ["Sim card missing.", ""]
]) {
  expect(nibLanguage(text) === "en", "English with typos or names is English: " + text);
  if (typo) expect(fixes(text).some(fix => fix.startsWith(typo + ">")), "typo " + typo + " is flagged in: " + text);
}
// Names with accents are not misspellings of the English words inside them.
expect(fixes("I recieved Zoë Müller's résumé.").join() === "recieved>received", "accented names get no suggestion");
// Short text in languages that the first word lists did not cover was checked as English.
for (const text of ["Ciao, come stai?", "Nos vemos pronto amigo.", "Was machst du?", "Jag har en bil och en hund.",
  "Saya mau makan nasi goreng.", "Dobrze, dziekuje bardzo.", "Dobrze, dziękuję bardzo.", "Kiitos paljon avusta.",
  "Danke!", "Schöne Grüße"]) {
  expect(nibLanguage(text) === "other", "not English: " + text);
  expect(fixes(text).length === 0, "no English checks for: " + text);
}

// U+FFFC stands for a part the user cannot edit, such as a mention. It is one opaque word in its sentence.
const mention = "Hi ￼ can you send teh report? wor￼d the￼ the ￼, fine.";
expect(nibSentences("Hi ￼ can you send it.").length === 1, "a mention does not split a sentence");
expect(fixes(mention).join() === "teh>the", "words that touch a mention get no suggestion: " + fixes(mention).join());
expect(nibCheck(mention, true, new Set(), new Set()).every(issue => !issue.fragment.includes("￼")), "no fix covers a mention");

const draft = "I went two the store. It was closed.\nSecond line";
expect(nibSentence(draft, 3).text === "I went two the store.", "sentence at caret");
expect(nibSentence(draft, draft.length).text === "Second line", "sentence at end");
expect(nibSentence(draft, 999) === null, "caret out of range");
const all = nibSentences(draft);
expect(all.map(s => s.text).join("|") === "I went two the store.|It was closed.|Second line", "all sentences");
expect(all.every(s => draft.slice(s.start, s.end) === s.text), "sentence offsets match text");

// After an edit, every range (including its id) must match a fresh scan of the whole draft.
{
  const { isDeepStrictEqual } = require("node:util");
  const ignored = new Set(), personal = new Set();
  const intro = "Here’s the plan.\n";
  const tail = "Please review teh file.\n".repeat(12) + "Wir haben das Problem gestern gelöst.";
  let last;
  const original = nibCheck;
  let scanned;
  globalThis.nibCheck = (text, ...args) => {
    scanned += text.length;
    return original(text, ...args);
  };
  function edit(text, label, style = true) {
    scanned = 0;
    last = nibCheckDraft(text, style, ignored, personal, last);
    const sentences = nibSentences(text);
    expect(isDeepStrictEqual(last.sentences, sentences) &&
      isDeepStrictEqual(last.issues, original(text, style, ignored, personal, sentences)), label);
  }
  edit(intro + tail, "initial draft");
  edit(intro + "Check this models accuracy. 😄!\n" + tail, "curly apostrophe on previous line and shifted suffix");
  expect(scanned > 0 && scanned < tail.length / 2, "only nearby paragraphs need checking");
  edit(intro + "Check this models accuracy. 😄!\n" + tail + " I recieved it.", "edit at end");
  edit("We met in order to help.\n" + tail, "delete across paragraph breaks");
  edit("We met in order to help.\n" + tail, "style disabled", false);
  edit("We met in order to help.\n" + tail, "style enabled");
  personal.add("teh");
  edit("We met in order to help.\n" + tail, "new personal word");
  ignored.add("style-order:in order to");
  edit("We met in order to help.\n" + tail, "ignore updates unchanged text");
  for (const prefix of ["Don’t loose\nyour keys.", "We could of\ncourse go.", "I recieved it.\n```",
    "```\nI recieved it.\n```", "I recieved it.", "😃!\n@recieved ￼.\nHe and\nI are here.", ""]) {
    edit(prefix + "\n" + tail, "paragraph context: " + prefix);
  }
  edit("", "clear the draft");
  globalThis.nibCheck = original;
}

{
  const { isDeepStrictEqual } = require("node:util");
  const ignored = new Set(), personal = new Set();
  const a = "Here are the notes.\n".repeat(200), b = "I recieved your report.\n".repeat(180);
  let previous;
  for (const [label, text] of [
    ["large baseline", a + "We are ready.\n" + b],
    ["large middle insert", a + "We are 😄 ready.\n" + b],
    ["large repeated suffix", a + "We are 😄 not yet ready.\n" + b],
    ["large tail append", a + "We are 😄 not yet ready.\n" + b + "We recieved it."],
    ["large tail truncate", a + "We are 😄 not yet ready.\n" + b + "We recieved"],
    ["large middle delete", a + b]
  ]) {
    previous = nibCheckDraft(text, true, ignored, personal, previous);
    const sentences = nibSentences(text);
    expect(isDeepStrictEqual(previous.sentences, sentences) &&
      isDeepStrictEqual(previous.issues, nibCheck(text, true, ignored, personal, sentences)), label);
  }
}

// Google Docs: the address of the text of a document comes from the path of its page.
expect(nibDocsExport("/document/d/ID/edit") === "/document/d/ID/export?format=txt", "export address of a document");
expect(nibDocsExport("/document/u/1/d/ID/edit") === "/document/u/1/d/ID/export?format=txt", "export address for a second account");
expect(nibDocsExport("/document/d/ID/") === "/document/d/ID/export?format=txt", "export address without a page name");
expect(nibDocsExport("/document/d/a-B_9") === "/document/d/a-B_9/export?format=txt", "export address with only the id");
expect(nibDocsExport("/spreadsheets/d/ID/edit") === null && nibDocsExport("/presentation/d/ID/edit") === null, "no export address for sheets and slides");
expect(nibDocsExport("/document/u/0/") === null && nibDocsExport("/document/d//edit") === null &&
  nibDocsExport("/x/document/d/ID/edit") === null, "no export address without an id");
// The text starts with a byte order mark and has Windows line ends. A long text is cut at a line end.
expect(JSON.stringify(nibDocsText("﻿One.\r\nTwo.\r\n", 100)) === '{"text":"One.\\nTwo.\\n","cut":false}', "document text is cleaned");
const long = nibDocsText("Line one.\r\nLine two.\r\nLine three.", 25);
expect(long.cut && long.text === "Line one.\nLine two.", "a long document is cut at a line end: " + JSON.stringify(long.text));
expect(nibDocsText("x".repeat(30), 20).text.length === 20, "one long line is cut at the limit");
expect(nibDocsText("x".repeat(19) + "😀", 20).text.length === 19, "the cut does not split a character");

console.log(passed + " passed, " + failed + " failed (browser)");
process.exit(failed ? 1 : 0);
