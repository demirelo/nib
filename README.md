<img src="Browser/icons/nib-128.png" width="96" alt="Nib icon: the tip of a fountain pen">

# Nib

**Nib checks grammar and spelling on your Mac.** It works in Mac apps and Chromium browsers. No account, cloud service or subscription required.

[**Download Nib 0.4.3 for Mac**](https://github.com/demirelo/nib/releases/download/v0.4.3/Nib-0.4.3.dmg) · [Install](#install) · [Update](#update) · [Release notes](https://github.com/demirelo/nib/releases/tag/v0.4.3)

Requires an Apple silicon Mac with macOS 26 or later.

Type a sentence and pause. Click a suggestion to apply it. In Mac apps, you can also press **Control–Option–Return**.

<img src="docs/suggestion.png" width="720" alt="A message with two typos and a wrong word. Nib underlines them and offers the corrected sentence.">

## New in 0.4

- **Catch missing apostrophes.** Nib checks common English possessives as you type, even without a model. It suggests “test this model’s capabilities” for one model and “test these models’ capabilities” for several.
- **Check for updates on demand.** Starting with 0.4.1, click the nib icon in the menu bar and choose **Check for Updates…**. Nib contacts GitHub only when you ask.
- **See what Nib is doing.** The menu shows the active app, its status and a suggestion count when fixes are available. Pause or resume checks for just that app.
- **Try a correction immediately.** The setup guide lets you fix a sample sentence before you grant access to other apps. Browser and model setup are optional.
- **Keep your place.** Nib keeps the cursor with your text after a correction. In the browser, moving through an unchanged draft skips repeat checks.
- **Fix several errors at once.** In a plain browser text field, click **+N** to review suggestions. Choose **Apply N fixes** to apply the corrections. Press **Command–Z** once to undo them.

## Features

- **Sentence checks.** A local model can catch a wrong word even when the spelling is correct, as in “I went two the store.” It can also check German, French, Spanish and other languages.
- **Optional style suggestions.** A star marks a suggestion to improve a sentence. In English, Nib checks for changes to meaning, such as removing “might” or dropping “Alice said.”
- **Writing tools.** In Mac apps, ask Nib to explain a fix, rewrite or translate a selection, or read it aloud. Add snippets and dictionary entries. Set separate instructions for each app.
- **Browser tools.** [Check a Google Doc](#google-docs) or [preview a rewrite on X](#drafting-a-tweet). You decide which changes to apply.
- **Local processing.** Use basic checks, Apple’s on-device model, or a model you run in Ollama or LM Studio. Nib collects no telemetry.

## Install

Open [Nib-0.4.3.dmg](https://github.com/demirelo/nib/releases/download/v0.4.3/Nib-0.4.3.dmg). Drag **Nib** to **Applications**, then open it from there.

**Having trouble opening Nib?** Apple has not notarized this build. If macOS says it cannot verify Nib, click **Done**. If you trust the download, double-click **Privacy & Security** in the installer and click **Open Anyway** next to Nib. See [Apple’s first-launch guidance](https://support.apple.com/en-us/102445).

### Try your first correction

In **Get started**, click **✓ received** or press **Control–Option–Return**. Nib changes “I recieved the report.” to “I received the report.” You can try this without a model or any permissions.

To get suggestions in Mac apps, click **Open Accessibility Settings…** and turn on **Nib**. The guide updates automatically. If Nib is missing, click **+** in Accessibility and select **Nib.app**. **Show Nib in Finder** shows you the right copy.

Open Notes and type the same sentence. Pause for a moment, then click the suggestion. Nib uses Apple’s model when available. Spelling and basic grammar work without a model.

To return to the guide, click the nib icon in the menu bar and choose **More → Setup Guide…**.

<img src="docs/setup-guide.png" width="530" alt="Get started with a sample correction and a button to open Accessibility Settings.">

To build from source instead, see [CONTRIBUTING.md](CONTRIBUTING.md). In short: `bash Source/install.sh`.

### Browser extension

The optional extension works in Chrome, Brave, Edge, Arc, Opera, Vivaldi and Chromium.

1. In the setup guide, choose **Browser → Add to Browser**. Nib opens the Extensions page of your browser and shows the folder **Nib Browser Extension** in Finder.
2. On the Extensions page, turn on **Developer mode**.
3. Drag the folder onto the page.
4. Open a website and click the Nib extension icon. The popup tells you if Nib can check that page.

## Update

Click the nib icon in the menu bar and choose **Check for Updates…**. Nib compares your version with the latest stable release on GitHub. If a newer installer is available, click **Download** to open it in your browser. Nib never checks or installs updates in the background.

**Using 0.4.0 or earlier?** Download the disk image from the [latest release](https://github.com/demirelo/nib/releases/latest) once to get the new menu item.

1. Open the disk image. Quit Nib from the menu bar. Replace the copy in **Applications** with the new one and open it.
2. If Nib asks for Accessibility access again, turn on **Nib** in **System Settings → Privacy & Security → Accessibility**.
3. If you use the extension, open your browser’s **Extensions** page and click **Reload** for Nib. Reload any open tabs where you want suggestions. The Nib popup should show the new version.

## Use

### Mac shortcuts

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

Click the nib icon in the menu bar to see the active app and the status of its checks. For example, choose **Pause in Notes** to stop live suggestions in Notes. Choose **Resume in Notes** to bring them back. You can still proofread selected text while live checks are paused.

<img src="docs/menu.png" width="312" alt="Nib menu with two suggestions in Notes, Pause in Notes, writing tools, Settings and Check for Updates.">

If Nib cannot detect a text field, click in the field or choose **Open Editor**. For technical details, choose **More → Diagnose Front App…**. In supported browsers, **Set Up Browser Extension…** opens the browser guide.

Terminals, code editors, password managers and remote desktop tools are never checked. Password fields are never checked.

## Browser suggestions

Click a suggestion to apply it. Click **+N** or press **Option–Shift–L** to review the list. To pause checks on one site, open the Nib popup and turn off **Check this site**.

**Apply N fixes** groups corrections in plain text fields. Nib leaves style suggestions and spelling guesses for you to review. In rich text, apply each fix separately to keep formatting.

### In the source build

Each card highlights the original words in context. Use **Next** and **Previous** to review more than 30 suggestions. When at least two corrections qualify on a page, uncheck any you want to skip. **Apply N fixes** changes only the checked items on that page. Press **Command–Z** once to undo the group.

As you type in a long draft, Nib reuses local checks for unchanged paragraphs where it can. Both the Mac app and the extension also catch missing apostrophes before time phrases, as in “check this model’s accuracy before the meeting.”

### Drafting a tweet

Start writing a post or reply on X with the Nib extension enabled. **Rewrite as tweet** appears beside the draft. Click it to ask your Mac model for a freshly worded tweet that keeps your point, even when your draft is already grammatical. Click **Use tweet** to put the preview in the composer, or **Cancel** to keep writing. The extra checks for attribution and uncertainty are tuned for English. You decide when to post. Editing the draft or moving to another composer discards the preview.

The button requires **Use Mac sentence model** in the extension. Search and direct messages keep their usual checks. In a supported Mac app you can also select a draft and choose **Rewrite Selection → Rewrite as tweet** from the Nib menu.

### Google Docs

Google Docs draws its text as a picture, so Nib cannot check there while you type. Click **Check document** at the lower right of a document. Nib reads the text and lists the fixes. You copy a fix and make the change in the document.

<img src="docs/check-document.png" width="720" alt="The Check document panel beside a document. It lists three fixes with the old words struck out and the new words in bold.">

## Choose a model (optional)

Start with Apple’s on-device model for everyday checks. You do not need to download a separate model. Spelling and basic grammar also work without one.

To try another model, start Ollama or LM Studio and load a model that runs on your Mac. For example, with [Ollama](https://ollama.com) installed, run `ollama pull qwen3`. Open **More → Setup Guide… → Model**, choose **Ollama or LM Studio on this Mac** and select the model. If you already run [Qwen 4](https://ollama.com/library/qwen4) locally, you can select it there too. Check its disk and memory requirements first. Avoid cloud models if you want your writing to stay on your Mac.

## Privacy

- Nib checks your writing on your Mac. The optional model server must be on this Mac.
- **Check for Updates…** requests the latest release from GitHub. The request contains no drafts, app settings or installed version. Your browser handles downloads.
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
| Qwen 3 (8B) through Ollama | 13 of 15 | 0 of 15 |

The sets are small, and model answers vary a little between runs. A correct sentence can still get a wrong suggestion. If you see one, please [report the sentence](https://github.com/demirelo/nib/issues).

## Limits

- Each app decides what it shows to Nib. Some apps get the suggestion button but no underlines.
- In Google Docs, Nib lists fixes on a click. It shows no underlines there. Google Sheets and Slides are not checked.
- The Mac app has the full rewrite and translation menus, explanations, snippets and autocomplete. The browser extension offers tweet rewrites on X.
- The fixed grammar rules and the browser word list are English only. Other languages need the sentence model.
- The app is not notarized by Apple, so macOS blocks the first launch, and asks for the Accessibility permission again after each update.

## Troubleshooting

- **No suggestion shows.** Open the Nib menu. The line under the app name says why. In the browser, click the Nib icon in the toolbar to check the page status.
- **The permission is on, but Nib says it is missing.** Remove **Nib** from the Accessibility list, add `Nib.app` again with the plus button, and restart Nib.
- **A click on a suggestion changes nothing.** Select the text and press **⌃⌥P**.
- **No sentence fixes in the browser.** Choose **More → Connect Browsers…** in the Nib menu and reload the extension.

## Development

The Mac app is in `Source/` and the extension is in `Browser/`. [CONTRIBUTING.md](CONTRIBUTING.md) has the build and test commands, the rules and a file map. [SECURITY.md](SECURITY.md) says how to report a vulnerability. [CHANGELOG.md](CHANGELOG.md) lists the changes.

The pictures on this page show the real extension and app. The web pages in them are test pages.

## Credits and license

The browser spelling list is derived from Webster's Second International via the Berkeley `web2` distribution, with additional modern vocabulary. See [NOTICE.md](NOTICE.md).

Nib is released under the [MIT License](LICENSE).
