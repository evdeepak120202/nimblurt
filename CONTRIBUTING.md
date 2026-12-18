# Contributing to Nimblurt

Build with Xcode 26 or later on macOS. Start with [development notes](Docs/development.md) for the project layout, local model checks and UI previews.

## Report a problem

Describe the macOS and Nimblurt versions, what you expected, and the shortest way to reproduce it. For dictation issues, include the target app, editor type, shortcut mode and exact recorder status. A comparison with a blank note helps isolate input problems.

Use an invented sentence and a blank document. Remove names, account details, server URLs and keys from screenshots. Keep your history, preferences, clipboard contents, recordings and system logs private.

## Submit a change

1. Keep one behavior change per pull request. Explain the user-visible result.
2. Include a regression test when fixing a bug. Use temporary directories, unique pasteboards and local HTTP fixtures.
3. Run the checks below. Mention any manual checks, such as granting access, changing windows during cleanup or trying a custom editor.
4. For interface changes, review light and dark appearances at 880 × 610 and include a screenshot with sample data.

~~~sh
make format
make check
make build
~~~

Keep the default test suite usable offline without keys, downloads or live microphone access. When adding a provider, document which data leaves the Mac and test the failure path.

Contributions are distributed under the [MIT license](LICENSE).
