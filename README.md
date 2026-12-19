# Nimblurt

**Early beta** · [Releases](https://github.com/evdeepak120202/nimblurt/releases) · [Report a bug](https://github.com/evdeepak120202/nimblurt/issues/new/choose) · [MIT](LICENSE)

Dictate into a text field on your Mac. Hold **Control + Option + Space**, speak and release. If you switch windows during dictation, click the right field and press **Control + Option + V** to insert the last transcript. You can do this without repeating yourself or running a model again.

![The welcome window with a leaping hare in a moonlit mountain landscape](Docs/welcome.png)

## Get started

Nimblurt runs on macOS 14 or later. This is an early beta. Check the destination before sending text, and keep a separate copy of important notes.

The [beta download](https://github.com/evdeepak120202/nimblurt/releases) supports Apple silicon and Intel. The build uses a project signing certificate and has no Apple notarization. macOS may block a downloaded copy. You can build the app yourself with Xcode 26 or newer and Swift 6.2 or later. Swift Package Manager fetches the pinned [Sparkle](https://sparkle-project.org/) updater on the first build.

```sh
make build
```

Move **dist/Nimblurt.app** to Applications and open it from there. macOS may ask for access again when you replace a locally signed build. Avoid running two copies at once because only one can register the shortcuts.

### Updates

When a new release is ready, an upward arrow appears beside the hare in the menu bar. Choose **Review Update** at the top of its menu or **Update available** above Settings in the sidebar. Both open the release notes and let you install, wait or skip that version. The indicators wait until dictation and model downloads finish.

Release builds check GitHub about every four hours after setup. At launch Nimblurt also checks if the previous attempt was at least an hour ago or a saved reminder needs verification. To check manually, use **Nimblurt → Check for Updates…**.

In **Settings → Updates**, you can disable automatic checks, opt out of betas or enable macOS notifications. Notifications are off by default and appear at most once per build while Nimblurt is in the background. Choosing stable keeps the current build until a newer stable release ships.

Nimblurt verifies the signed feed and archive before extraction. You choose when to install. The updater waits for dictation and model downloads to finish before relaunching. Source builds stay on the revision you built. To update one, pull the changes and rebuild.

### First launch

Choose **Appearance** on the welcome screen to preview the two themes, then select **Get started**. The first screen makes no permission requests. **Skip setup** opens the workspace. If you close the app midway, the next launch resumes at the same step. Replay the guide at any time with **Settings → General → Run setup again**.

1. **Microphone.** Click **Allow microphone** and approve the macOS prompt. Choose an input or keep the system default. Choose **Set up later** to work with audio files only.
2. **Text insertion.** Click **Enable insertion** and enable Nimblurt in System Settings → Privacy & Security → Accessibility. On macOS 27.0 through 27.2, look for Device Control and Data Access. See [Apple’s permission changes](https://developer.apple.com/news/?id=oqng0zjk). Come back to the app and choose **Use automatic insertion**, or choose **Copy instead** to paste manually.
3. **Preferences.** Pick the language, optional text cleanup, shortcut, recording mode and history preference. You can also change the appearance or turn on **Open at login**. The language menu shows installed speech models, downloads and alternatives. On macOS 26 and later, Nimblurt prefers an installed SpeechTranscriber model. Older on-device Dictation may ask for Speech Recognition access.
4. **Practice.** Hold the shortcut, say a sentence and release. Practice runs on this Mac and bypasses external servers, snippets, history and the clipboard. It exercises speech recognition in the app. After finishing, try a blank draft in another app to check insertion.

![The dictation workspace showing language, microphone and cleanup controls](Docs/dictation.png)

To dictate outside the app, put your cursor in a text field and use the global shortcut. The **Record & copy** button in Nimblurt works when there is no external field. Paste that result with **Command + V**.

### The shortcut bar

![Shortcut bar with a hands-free timer, Notes destination, live input level, cancel and finish buttons](Docs/shortcut.png)

Check the destination as you speak. The app name, **Clipboard**, **Review in app** or **Secure field** reflects the captured target and your output settings. The lock beside the timer means hands-free mode. Click the checkmark to finish or **×** to discard. During processing, the hare replaces the checkmark and Cancel stays in place until delivery begins.

The bar never shows a transcript or window title. Reduce Motion switches the waveform to a segmented level meter. VoiceOver announces results after recording. Clicks pass through messages that have no action.

### Shortcuts and recovery

| Action | How |
| --- | --- |
| Talk hands-free | Double-tap the dictation shortcut, then tap again to finish. Switch to press-to-toggle in Settings → General. |
| Place the latest transcript again | Focus the destination and press **⌃⌥V**. This never sends Return. Disable the shortcut in Settings → General if it conflicts with another app. |
| Paste after a permission or focus problem | The recorder explains what stopped insertion. If it shows **⌘V**, check the original field, then paste if needed. **Copy text** lets you replace a newer clipboard item explicitly. |
| Resolve an uncertain paste | If the recorder says **Paste sent · Check the field**, the editor provided no confirmation. Check before trying again. Nimblurt skips Return and never sends a second paste automatically. |
| Review before inserting | Choose **Review in app** for all recordings or make an app rule. Use the menu bar to copy or place a reviewed transcript. |
| Transcribe a file | Drop a WAV, AIFF, MP3 or M4A into Dictation, or choose **Import audio**. Files up to 10 minutes are supported. Imports stay in the window. |

If the shortcut fails, check **Settings → General** for a conflict or missing access. If macOS still lists an old build, quit the app, remove its stale entry in Privacy & Security, then add the current application and reopen it. A secure field or an app without an accessible editor can prevent insertion.

### Editors that hide the cursor

Automatic insertion checks the app, window and focused control, and can locate an editable parent of the focused element. Some chat and web editors expose only a container or window. In those cases, Nimblurt can send one Paste to the original app. Stay in the same field while dictating. A window check alone cannot detect a change between two fields within it.

Use **App rules → Add app → Insertion** to adjust this behavior for one app. Choose **Allow window-level paste** for an editor that accepts ⌘V but reports no editable control. Choose **Require an editable field** to disable the compatibility fallback. Secure input and a different active window prevent insertion in either mode.

### Keep Nimblurt handy

When Nimblurt is frontmost, **⌘Q** closes its window. The menu bar hare and shortcuts stay active after setup. If you close the window during a recording, use the floating bar to finish or cancel. To quit completely, press **⌥⌘Q** or choose **Quit Nimblurt** from the hare menu.

Use the hare to change microphones, choose what happens after dictation, recover the last transcript or open History. The icon shows when Nimblurt is listening or processing. An exclamation mark indicates a shortcut conflict and an arrow indicates an update.

In **Settings → General**, turn on **Open at login** to start in the menu bar when you sign in. This is optional and off by default. If macOS needs approval, choose **Open Login Items…** and allow Nimblurt. Return to Nimblurt to see the current status.

**Classic** is the default theme. Choose **Liquid Glass** in setup or **Settings → General** to use your Mac’s accent and translucent controls. Both themes follow light and dark appearance. Liquid Glass uses native glass on macOS 26 and later and system materials on earlier versions. Reduce Transparency and Increase Contrast give the panels a solid background.

## Make dictation fit the app

- **App rules** can change writing style, skip cleanup, limit processing to Apple’s on-device models, omit history or change the output. For example, keep notes private, review email and copy terminal commands without editing them. The example rules take effect only after you save them.
- **Transcript protection** checks for changes to digits, times, amounts, links, email addresses and common code identifiers. When cleanup changes a recognized detail, Nimblurt keeps the unedited wording with local replacements and suppresses Return. This check is conservative. It cannot detect a mistake in the initial recognition or guarantee all facts are correct.
- **Dictionary** adds speech hints and spelling replacements. For instance, “swift you eye” can become “SwiftUI”. **Snippets** turn short phrases into reusable text. Import and export entries as JSON. Existing triggers win on import.
- **Voice commands** recognize “new line” and “new paragraph”. With cleanup enabled, begin with “make this formal”, “make this concise” or “make this a list” for a one-time style change. These commands are in English. Snippets and explicit line breaks bypass cleanup to preserve formatting.
- **Press enter** is off by default. Enabling it in Settings → Editing lets a spoken “press enter” at the end of dictation send Return. This can submit a chat or execute a command.
- **History** can search, filter by date and speech provider, compare original wording and export the current results to Markdown or plain text.

## Choose models

![The model setup shows speech and text cleanup separately, with a sample editor](Docs/models.png)

**My setup** separates speech recognition from optional text cleanup. Start with Apple Speech and, where available, Apple Intelligence. Choose **Off** to keep the recognized text with local phrase and formatting rules. **Run sample** sends only your sample and editing instructions to the selected cleanup model. It leaves history unchanged.

| Service | Speech | Cleanup | Default endpoint |
| --- | --- | --- | --- |
| Apple Speech | Yes | — | On-device language assets |
| Apple Intelligence | — | Yes | On-device system model, macOS 26+ |
| Ollama | Audio-capable models | Yes | `http://127.0.0.1:11434` |
| llama.cpp | — | Yes | `http://127.0.0.1:8080/v1` |
| LM Studio | — | Yes | `http://127.0.0.1:1234/v1` |
| whisper.cpp | Yes | — | `http://127.0.0.1:8080` |
| OpenAI, Groq and compatible servers | With a transcription endpoint | With a chat endpoint | Configurable |

### Local models

If you already run Ollama, open **Models → Local models**. To install the optional, checksum-verified runtime just for Nimblurt, run the following command from the source directory.

```sh
./Scripts/setup-ollama.sh
```

Select **Start Ollama** if needed. Choose **Use for cleanup** on an installed model, or download a suggested one. For compact text cleanup alongside Apple Speech, try [Llama 3.2 3B](https://ollama.com/library/llama3.2:3b) or [Qwen 3 4B Instruct](https://ollama.com/library/qwen3:4b-instruct). [Gemma 4 E2B](https://docs.ollama.com/capabilities/audio) also accepts audio. Model downloads use the shared Ollama folder.

The managed server binds to loopback and disables cloud inference. Nimblurt stops its own server on quit. Automatic startup is optional. An independently running server remains under your control.

### Connections

Add a profile in **Models → Connections**. Enter the URL and any required key. Use HTTPS outside the loopback interface. Choose **Find models** to query the server, or enter model IDs yourself. For whisper.cpp, use **Check server**. Save, then return to **My setup → Change** to select the profile. Advanced settings include timeout, sampling temperature where supported and Ollama context length. You can keep multiple profiles at one address.

Start [llama-server](https://github.com/ggml-org/llama.cpp/tree/master/tools/server) with a compatible GGUF file, or start [LM Studio’s local server](https://lmstudio.ai/docs/developer/openai-compat). For [whisper-server](https://github.com/ggml-org/whisper.cpp/tree/master/examples/server), select the speech model at server startup. If you also run llama.cpp, assign a different port to one of them and update its profile.

## Data and permissions

- Update checks request the signed release feed from GitHub. GitHub receives normal network metadata such as the IP address and app version. System profiling is disabled. Audio, transcripts and provider details stay out of update checks.
- By default, Apple models process speech and text locally. A configured speech server receives audio, language and dictionary hints. A cleanup server receives the transcript and editing instructions. An independently configured local server may forward data elsewhere. The app never retries failed speech with a different provider.
- Temporary mono WAV files are removed after transcription, cancellation or normal quit. A crash may leave files in the macOS temporary directory.
- Profiles, phrases and up to 500 original and edited transcripts live in local JSON files under `~/Library/Application Support/Nimblurt`. The current user can read these files. API keys are stored separately in macOS Keychain.
- Turning off history stops new saves. Clear existing items in **History**. An unsaved result stays in memory for retry until you click **Forget**, replace it or quit. Removing a transcript does not erase a copy already on the clipboard.
- Automatic insertion checks the original app and window plus the focused field when available. It uses a temporary pasteboard item and checks selection or character count when the receiving app provides them. A confirmed paste restores the previous clipboard unless you copied something else. Unconfirmed pastes may leave the transcript available for manual pasting. Clipboard managers may observe it.

## Development

See [development notes](Docs/development.md) for the architecture and checks, and [release instructions](Docs/releases.md) for packaging, signing and verification. Read [Contributing](CONTRIBUTING.md) before submitting changes and [Security](SECURITY.md) for sensitive reports.

## License

Nimblurt is available under the [MIT License](LICENSE). The app bundles Sparkle and its [license notices](https://github.com/sparkle-project/Sparkle/blob/2.11.0/LICENSE). Separately installed model runtimes and weights have their own licenses.
