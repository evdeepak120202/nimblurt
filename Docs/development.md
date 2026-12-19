# Development

Open `Package.swift` in Xcode or build from the project root. Run `make check` before submitting changes. Use `make format` to apply the checked-in Swift formatting rules. The default test run uses temporary storage, synthetic audio, isolated pasteboards and intercepted HTTP requests.

## Source layout

| Directory under `Sources/Nimblurt` | Responsibilities |
| --- | --- |
| `App` | Application lifecycle, setup progress, window, menu bar, commands and update policy |
| `Dictation` | Session state, speech and editing routes, formatting and expansion |
| `Speech` | Capture, file import, PCM conversion and on-device recognition |
| `MacIntegration` | Login item, shortcut gestures, floating panel, guarded insertion and managed Ollama |
| `Library` | Provider selection, phrases, history and persistence |
| `Providers` | Service protocols, HTTP transport, downloads and Keychain credentials |
| `Views` | SwiftUI workspace, controls and preference editors |

## Lifecycle

The first window is selected by `SetupStage`. Only explicit button actions can request access in the permissions steps. Store the step, query macOS for the actual grant, and avoid using a saved completion flag as proof of permission. After setup, `AppDelegate` starts services and registers global shortcuts even when no window is open. Closing the window with ⌘Q leaves them running. Termination through ⌥⌘Q, the Quit menu item or an update releases the shortcuts and stops managed services. The practice step borrows the talk shortcut while active and clears its in-memory result on exit.

`LoginItem` reads the current `SMAppService.mainApp` status. Registration changes only on an explicit user action. Refresh after returning from System Settings. A login launch keeps the workspace closed. On macOS 14, the app dismisses the automatically created window. A manual launch or reopen brings back the workspace or the current setup step.

`ThemedRoot` shares the appearance preference across the main window and floating recorder. Preview both themes with isolated defaults and a stand-in login service. Check approval and failure states without changing the developer’s login items.

A recording snapshots the current configuration. A switch of model during a recording applies to the next one. If text cleanup fails, the original transcription with local replacements remains available. A failed speech request never retries on a different provider.

Parse commands before editing. Only the recognizer’s transcript can request a Return or a snippet. Check cancellation before each network request and again before insertion. Keep the captured process and Accessibility element together to detect focus changes.

## Update reminders

The app delegate starts Sparkle once after setup. Sparkle selects releases, checks the signed feed, enforces skip decisions and schedules checks. A routine background offer gets a temporary dismissal so the next check can discover a newer or withdrawn release even if the user never opens the menu. The menu and sidebar share the resulting reminder. Review runs a user-initiated Sparkle check to revalidate the offer. Critical releases and user-initiated checks use Sparkle’s standard dialog.

The app stores the build, version and channel of a pending offer, the last successful check and reminder preferences. A fresh launch revalidates a saved offer before displaying it. Only an explicit opt-in requests Notification Center access. Signing failures never expire.

Before publishing, exercise reminders in an isolated bundle with a separate test key and a signed local feed. Check an eligible beta, stable-only selection, a skipped build, a tampered feed, an offline response and a withdrawn offer. Start dictation while a check is pending and confirm the reminder appears only after insertion. Verify that reviewing an update requires confirmation and that relaunch clears the reminder.

## Insertion

Capture the original process, window and strongest available focus identity before recording. Recheck them immediately before sending Paste. A field that disappears during processing must never fall back to a less specific window target. A custom editor can accept Paste without reporting character offsets. In that case, restore the clipboard after a delay and suppress Return.

The local insertion log records the permission flag, target category and outcome code. Keep transcripts, field values, window titles, bundle identifiers and clipboard data out of diagnostics.

## Test on a Mac

Enable the optional integration checks only on a Mac with an on-device English model, Apple Intelligence and an installed Ollama runtime. The Ollama check uses port 11434. Stop other servers on that port before starting it. The integration tests require no live microphone or model download. The welcome test dispatches clicks only to its own offscreen AppKit window.

```sh
NIMBLURT_TEST_APPLE=1 NIMBLURT_TEST_OLLAMA=1 make check
mkdir -p .build/previews
NIMBLURT_PREVIEWS="$PWD/.build/previews" swift test --filter WorkspaceTests
```

For a manual release check, try Skip and replay setup. Check that the first window never asks for a permission. Deny and retry each permission explicitly. Practice and check that the clipboard and history stay unchanged. Then record in the window, insert into a scratch document using both shortcut modes and cancel a recording. Change fields during cleanup to check that insertion stops. Check microphone denial, a disconnected server and an unavailable language. Close the window mid-recording, finish in the floating bar, reopen and check the shortcut. In a disposable macOS account, enable Open at login, sign out and back in, then confirm that dictation works before opening the workspace. Disable it and repeat. Review the light and dark renders of each theme before updating documentation images.

## Packaging

`make build` compiles the host architecture, assembles the application bundle and verifies its signature. Set `CONFIGURATION=debug` for a debug bundle or `SIGN_IDENTITY` for a local signing identity. Replacing an ad hoc build can require granting macOS permissions again. See [beta releases](releases.md) for the project signing process and the limits of pre-notarization distribution.

### Local signing and permissions

macOS can bind a permission to the exact code hash of an ad hoc build. If the switch is on but a replacement build cannot use it, quit every running copy. Keep the intended app at its final location. Remove the old app entry in System Settings, add the current bundle, then reopen it. Use a consistent signing identity across builds when available.

If a stale entry persists, these commands revoke only Nimblurt’s insertion and microphone decisions. Run only the command for the affected permission. The next access request requires user approval again.

~~~sh
tccutil reset Accessibility app.nimblurt.mac
tccutil reset Microphone app.nimblurt.mac
~~~

### Release contents

The source package contains the MIT license. The build script copies it and Sparkle’s license notices into the application’s Resources folder before signing. Keep the framework symlinks intact when copying a bundle.

The vector masters are in `Brand`. Run `make assets` with `rsvg-convert` and macOS `iconutil` installed to regenerate the checked-in app icon and artwork. These tools are unnecessary for a normal build.
