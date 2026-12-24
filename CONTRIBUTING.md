# Contributing

Keep regular SSH usable on a server without Herdr or Python. Changes should build from a clean checkout without a team account, notification service, signing secrets or hardcoded hosts. Use disposable data and redact identifying information from bug reports.

## Build from source

### Android

Use Android 7.0 or later, Flutter 3.41.x, JDK 17, Android SDK 36 and NDK 28.2.13676358. Run `bash tool/check.sh`, then `flutter run` on a connected device. For a local unsigned release bundle, run `flutter build appbundle --release`. Override the sample application ID with the Gradle property `shepherdApplicationId` for your own distribution. Sign separately with your own upload key. The iOS background watch is unavailable on Android. Alerts check while connected and catch up on resume.

### iPhone and iPad

Open Shepherd runs on iOS and iPadOS 15 or later. For development, use Flutter (Dart 3.11+), Xcode, CocoaPods and an iOS simulator.

For TestFlight and App Store archives, use Xcode 27 or later with the iOS 27 SDK or newer. Check the selected SDK with `xcrun --sdk iphoneos --show-sdk-version`. If you have multiple Xcode installations, set `DEVELOPER_DIR` to the intended Xcode app's `Contents/Developer` directory before running `bash tool/archive-ios.sh`.

```sh
flutter pub get --enforce-lockfile
open -a Simulator
flutter run
```

For a physical device, open `ios/Runner.xcworkspace`, supply your own bundle identifier and signing team, then select the device. No push entitlement is required.

## Project layout

Start at [main.dart](lib/main.dart). The app uses three directories under `lib/`.

- `ui/` groups the connection screen, terminal, Herdr picker and notification button by feature. Shared widgets and the theme live in `ui/core/`.
- `data/` handles SSH, device storage and local notifications. [terminal_text.dart](lib/data/ssh/terminal_text.dart) decodes the SSH stream before the terminal renders it.
- `domain/` defines the SSH endpoint, Tailscale device and agent alert types without Flutter dependencies.

Tests mirror those directories under `test/`. Device scenarios start at [shell_test.dart](integration_test/shell_test.dart). Edit the Python helper in `host/` and run `python3 tool/generate_herdr.py` to update the bundled Dart source.

## Compatibility

Keep the native TUI usable with **Mobile UI** turned off. Test changes with a disposable SSH account. Start a named Herdr session from a separate terminal, set a shell variable, disconnect, attach from Open Shepherd and verify the value. Set a second variable on the phone, disconnect and read it over ordinary SSH. The simulator test in `integration_test/continuity.dart` exercises this round trip when `SSH_SWITCHER_QA` is set.

When reporting an incompatibility, include the client and Herdr versions, host operating system, whether **Mobile UI** was on and a short reproduction using throwaway data. Keep credentials and terminal contents private.

## Tests

```sh
bash tool/check.sh
```

For iOS integration tests use a disposable Mac environment, a simulator with Open Shepherd notifications allowed and a loopback OpenSSH server on port 22991. The fixture account is `relaysim`, with a `relaysim$` prompt, Herdr on PATH and onboarding completed. Run the following with a private temporary JSON file outside the checkout. It supplies `SSH_TEST_PASSWORD`, `SSH_TEST_PIN` (the SHA256 fingerprint) and `SSH_TEST_KEY_B64` (a base64-encoded disposable private key encrypted with the test-only passphrase in the suite). Set `SSH_ALERTS_QA` to true to test Notification Center. Never distribute a test build.

```sh
flutter build ios --simulator --debug --config-only \
  --dart-define-from-file="$TEST_SETTINGS" -t integration_test/shell_test.dart
cd ios
pod install
xcodebuild test -workspace Runner.xcworkspace -scheme Runner \
  -configuration Debug -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO
```

Set `SSH_VAULT_ONLY` to true and leave `SSH_ALERTS_QA` off for the focused connection-storage run. Use a disposable simulator and fixture credentials only. The tests cover password and key authentication, credential replacement, failed sign-in, reconnect, deletion, opt-out and native storage attributes. The document picker response is simulated with the disposable encrypted key.

On a clean simulator, add `SSH_MIGRATION_QA` to the banner run to seed the previous preference format before startup. Run the full suite with `SSH_REOPEN_QA` in the next process on the same install to verify one-tap SSH after relaunch.

The alert scenario sends generic working and idle reports through a real Herdr session. It starts a task, switches tabs, checks that the open picker changes from Working to Done and reads the notification payload back from iOS Notification Center. It passes the payload to the tap handler, verifies the original pane is focused and checks disconnection, reattachment and opt-out. For a separate system banner test, set both `SSH_ALERTS_ONLY` and `SSH_TAP_QA` to true, run the test app and tap the iOS banner when it appears. The test waits for a real tap in that mode. No model account is required. Destroy the disposable environment after testing.

Set `SSH_SWITCHER_QA` to true to run the Herdr switching, keyboard recovery and mobile control and automatic Herdr startup scenarios together. These exercise workspace selection, flat list persistence, a generic active agent and reading its output before focusing it. Start with a clean simulator and the disposable SSH fixture described above.

The switcher run can include local alerts with `SSH_ALERTS_QA`. Add `SSH_CLI_QA` to exercise direct checks on a server where the Python helper is unavailable. The disposable fixture for that scenario must reject the Python `bind` invocation for session names starting with `cli-`. Keep other sessions available for the full control suite.

For the focused controls test, set `SSH_CONTROLS_ONLY` to true. It creates a dedicated named Herdr session on the disposable SSH fixture. The test manages workspaces, tabs and panes, verifies remote terminal resize, pans the viewport, reads output and closes only test-created items. Never target a personal session.

Set `SSH_TAPS_ONLY` to true for the focused tap test. It splits a dedicated Herdr session into two panes and draws a generic framed input. A tap on a pane must focus it, a tap on the input must also open the keyboard, and while typing only a tap on an input may move the focus.

Set `SSH_KEYS_ONLY` to true for the focused special keys test. In a plain shell, the special keys must take the keyboard's place and give it back without moving the key bar, and their keys must edit and recall a command. Ctrl on the bar must interrupt a program and reach Herdr's prefix.

## Editing the Herdr helper

Edit `host/relay_herdr.py` and run `python3 tool/generate_herdr.py`. Commit the generated Dart file alongside the helper. This embeds the remote command as a string in the signed iOS application. Open Shepherd sends it over authenticated SSH when Herdr is configured or detected in the foreground. The Flutter test decodes the command and compares it byte for byte with the Python source.

## Adding an alert source

Implement [TerminalAlertSource](lib/domain/terminal_alert_source.dart) and opt it in explicitly where the shell creates an alert button. See [HerdrAlerts](lib/data/notifications/herdr_alerts.dart). Sources are bundled with the app. There is no runtime download or execution of third-party plugins.

- Scope identity to the plugin, verified host key, account, port and session. Expose the active transport so replacements close the old subscription.
- Use a dedicated channel on the authenticated connection. Never infer events from terminal text. Bound frame sizes, validate counters and stop reading on cancellation.
- Send a stable generation and per-pane completion counters. A new generation begins silently. Persist only the cursor, never the body of a message.
- Leave preview support disabled unless the source has a clear consent description. Completion-only mode must work without reading transcripts.
- Test a first connection, repeated frames, account changes, reconnection, malformed events and opt-out.

## Visual identity

Run `swift tool/render_mark.swift` from the project root on macOS to regenerate the iOS icons, launch images and Flutter header mark. Terminal and interface colors live in `lib/ui/core/theme.dart`.
