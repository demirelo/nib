<img src="Browser/icons/nib-128.png" width="96" alt="Nib icon: the tip of a fountain pen">

# Nib

**Private grammar and spelling suggestions for your Mac.** Nib checks what you type in most desktop apps and in Chromium browsers. Everything runs on your device. Nothing you write leaves your Mac.

Type, pause for a second, and Nib shows the fix. Click it, or press **⌃⌥↩**, and the text is corrected in place.

<img src="docs/suggestion.png" width="720" alt="A message with two typos and a wrong word. Nib underlines them and offers the corrected sentence.">

## Features

- **Private by design.** No account, no cloud, no telemetry. The checks run on your Mac.
- **Works where you write.** Mail, chat and notes apps on the Mac, and web pages in Chrome, Brave, Edge, Arc and Vivaldi.
- **Reads the sentence, not only the word.** An on-device model fixes errors that a spell checker cannot see: `their going to be late`, `I went two the store`.
- **Keeps your wording.** The grammar checker screens corrections for changes to names, numbers and meaning. `gonna` and `lol` stay as you wrote them.
- **Suggests improvements.** For a sentence without errors, Nib can offer a tighter version in your own words. In English, it checks for changes such as removing “might” or dropping “Alice said.” A star marks it, so you can tell it from a correction.
- **Speaks your language.** Text in German, French, Spanish and other languages gets fixes in that language.
- **Checks Google Docs.** One click lists the fixes for a whole document.
- **More tools on the Mac.** Explain a fix, rewrite or translate a selection, read it aloud, snippets, a personal dictionary, and your own instructions per app.
- **Your choice of model.** Apple's on-device model needs no setup. A larger model from Ollama or LM Studio finds more.

## Install

You need an Apple silicon Mac with macOS 26 or later.

1. Get `Nib-<version>.dmg` from the [Releases](https://github.com/demirelo/nib/releases) page and open it.
2. Drag **Nib** to the **Applications** folder and open it.
3. macOS blocks the first launch, because Apple has not checked the app. Click **Done**, then follow the steps in the installer window: they open **Privacy & Security**, where you click **Open Anyway**.

In **Get started**, click **✓ received** to correct the sample sentence. This works before you give Nib access to other apps.

To get suggestions in Mac apps, click **Open Accessibility Settings…** and turn on **Nib**. The guide updates automatically. If Nib is missing, click **+** in Accessibility and select **Nib.app**. **Show Nib in Finder** shows you the right copy.

You can start writing now. Nib uses Apple’s model when available. Spelling and basic grammar work without a model. **Browser** and **Model** are optional. To return, click the nib icon in the menu bar and choose **More → Setup Guide…**.

<img src="docs/setup-guide.png" width="530" alt="Get started with a sample correction and a button to open Accessibility Settings.">

To build from source instead, see [CONTRIBUTING.md](CONTRIBUTING.md). In short: `bash Source/install.sh`.

### Browser extension

A browser does not let an app add an extension, so one step is yours.

1. In the setup guide, choose **Browser → Add to Browser**. Nib opens the Extensions page of your browser and shows the folder **Nib Browser Extension** in Finder.
2. On the Extensions page, turn on **Developer mode**.
3. Drag the folder onto the page.
4. Open a website and click the Nib extension icon. The popup tells you if Nib can check that page.

After an update of Nib, reload the extension on the Extensions page.

## Use

| Action | How |
|---|---|
| Apply the suggestion | Click it, or press **⌃⌥↩** |
| Dismiss the suggestion | Click **×**, or press **⌃⌥⌫** |
| Explain the suggestion | Press **⌃⌥E** |
| Proofread selected text | Press **⌃⌥P** |
| Rewrite or translate selected text | Press **⌃⌥R** |
| Open the selection in the Nib editor | Press **⌃⌥F** |
| Insert a snippet | Type `\name` and a space |

In Mac apps, the suggestion button follows the sentence nearest the caret, even when the same sentence appears twice. **+N** shows how many other suggestions are in the field. **Apply All** counts and applies corrections only. Style suggestions stay optional. If you switch text fields or change the draft during Apply All, Nib stops.

The Nib menu in the menu bar names the app in front and says what Nib sees there. Turn off **Check Text in This App** to pause Nib in one app.

In the browser, click the suggestion to apply it. Click **+N** or press **Option–Shift–L** to review the list. In plain text fields, **Apply N fixes** groups corrections into one Undo step. Nib leaves style suggestions and spelling guesses for you to review. The button appears when the list shows all suggestions and at least two corrections qualify. In rich text, apply each fix separately to keep formatting.

Terminals, code editors, password managers and remote desktop tools are never checked. Password fields are never checked.

### Drafting a tweet

Start writing a post or reply on X with the Nib extension enabled. **Rewrite as tweet** appears beside the draft. Click it to ask your Mac model for a freshly worded tweet that keeps your point, even when your draft is already grammatical. Click **Use tweet** to put the preview in the composer, or **Cancel** to keep writing. The extra checks for attribution and uncertainty are tuned for English. You decide when to post. Editing the draft or moving to another composer discards the preview.

The button requires **Use Mac sentence model** in the extension. Search and direct messages keep their usual checks. In a supported Mac app you can also select a draft and choose **Rewrite Selection → Rewrite as tweet** from the Nib menu.

### Google Docs

Google Docs draws its text as a picture, so Nib cannot check there while you type. Click **Check document** at the lower right of a document. Nib reads the text and lists the fixes. You copy a fix and make the change in the document.

<img src="docs/check-document.png" width="720" alt="The Check document panel beside a document. It lists three fixes with the old words struck out and the new words in bold.">

### A larger model

Apple's model is small. To find more errors and get better suggestions, install [Ollama](https://ollama.com), run `ollama pull qwen3`, and choose the model in **Settings… → Model**. Nib accepts a model server on this Mac only, so your text still stays on your device.

## Privacy

- Nib sends nothing to other machines. The optional model server must be on this Mac.
- Nib does not save your drafts. It saves your settings, your dictionary and your snippets.
- The extension can read the text fields on all sites. It checks them inside the page. With the Mac model on, it sends sentences to the Nib helper on the same Mac, and only after you type.
- For **Check document**, the extension asks Google Docs for the text of that document, with your own sign-in, and only when you click.
- The logs never hold your text. The browser log is off by default.

The full policy is in [PRIVACY.md](PRIVACY.md).

## Accuracy

`bash Source/test.sh --eval` scores Nib on labelled sentences. One run on a Mac gave these results on the `fresh` set of 15 sentences with errors and 15 correct sentences.

| Mode | Exact fixes | False alarms |
|---|---|---|
| Without a model | 4 of 15 | 0 of 15 |
| Apple's model | 12 of 15 | 0 of 15 |

The sets are small, and model answers vary a little between runs. A correct sentence can still get a wrong suggestion. If you see one, please [report the sentence](https://github.com/demirelo/nib/issues).

## Limits

- Each app decides what it shows to Nib. Some apps get the suggestion button but no underlines.
- In Google Docs, Nib lists fixes on a click. It shows no underlines there. Google Sheets and Slides are not checked.
- The Mac app has the full rewrite and translation menus, explanations, snippets and autocomplete. The browser extension offers tweet rewrites on X.
- The fixed grammar rules and the browser word list are English only. Other languages need the sentence model.
- The app is not notarized by Apple, so macOS blocks the first launch, and asks for the Accessibility permission again after each update.

## Troubleshooting

- **No suggestion shows.** Open the Nib menu. The line under the app name says why. In the browser, click the Nib icon in the toolbar: the popup says what Nib does on that page.
- **The permission is on, but Nib says it is missing.** Remove **Nib** from the Accessibility list, add `Nib.app` again with the plus button, and restart Nib.
- **A click on a suggestion changes nothing.** Select the text and press **⌃⌥P**.
- **No sentence fixes in the browser.** Choose **More → Connect Browsers…** in the Nib menu and reload the extension.

## Development

The Mac app is in `Source/` and the extension is in `Browser/`. [CONTRIBUTING.md](CONTRIBUTING.md) has the build and test commands, the rules and a file map. [SECURITY.md](SECURITY.md) says how to report a vulnerability. [CHANGELOG.md](CHANGELOG.md) lists the changes.

The pictures on this page show the real extension and app. The web pages in them are test pages.

## Credits and license

The browser spelling list is derived from Webster's Second International via the Berkeley `web2` distribution, with additional modern vocabulary. See [NOTICE.md](NOTICE.md).

Nib is released under the [MIT License](LICENSE).
