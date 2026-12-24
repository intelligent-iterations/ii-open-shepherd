# Open Shepherd support

[Connect](#connect) · [Touch-friendly UI](#manage-herdr-on-a-phone) · [Local alerts](#get-local-herdr-alerts) · [What runs where](#what-runs-and-where)

## Try a demo

Choose **Advanced > Try demo session** at the bottom right of the connection screen. You can do this in airplane mode. Tap the tab name or robot icon to browse agents, switch between **Cart** and **Receipts**, or type a message. Try **Run tests** for a quick reply.

For a local alert, tap **Notify me** while the agent is free, allow notifications and go to your Home Screen. Tap the reply to reopen its pane. Delivery time depends on your device settings. Tap **X** to exit and reset the demo.

## Choose a theme

Open **Advanced > Theme** on the connection screen. Tap a theme to preview it and apply it immediately. Use the back arrow when you are done. Open Shepherd remembers your choice on this device.

Rosé Pine is the default. You can choose any of the 17 [Herdr TUI palettes](https://github.com/herdrdev/herdr/blob/fc0f99a5c54e40e60270c4f91c20ebaef03bb924/src/config/theme.rs) or select **Terminal** for the original Open Shepherd colors. The app adjusts some colors to keep small text readable.

Your choice applies to the app, the offline demo and the terminal's default and ANSI colors. It leaves the server's configuration alone. Remote programs can still specify their own colors.

## Connection options

Tap **Advanced** at the bottom right to change **Mobile UI**, **Open Herdr at startup** or **Show my Tailscale devices**. Mobile UI starts on. Startup and Tailscale are opt-in. For local Wi-Fi discovery, tap **Find nearby** below **SSH address**.

## Troubleshooting

- **Resume work** with **Open Herdr** and choose the same session you use at your desk. If listing fails, select **Open SSH shell** and run `herdr` manually.
- **Connect** by entering your server, port and username. Choose a password or private key. Check the server fingerprint with the administrator before trusting it.
- **Work without internet** by connecting your phone or tablet to the same local network as your SSH server. On iOS, allow local network access in Settings. You can enter the address manually if discovery shows no hosts.
- **Open Herdr automatically** by enabling **Save on this device**, **Mobile UI** and **Open Herdr at startup**. Sign in once. To stop, close the session and turn off the startup switch.
- **Get agent replies** by keeping **Mobile UI** on and allowing notifications. The bell menu shows **Include reply previews** when the Python helper is available. This is the default for new sessions. Select **Completion only** to hide replies or **Off** to stop alerts.
- **No reply alert** can mean the host lacks Python 3.9+, the agent integration did not provide a session ID, or the final Codex or Claude reply was unavailable. The app stays quiet when it cannot match a reply. A suspended or closed app cannot check over SSH.
- **Find tabs and agents** by enabling **Mobile UI** before connecting and tapping the title in a running Herdr session. Choose a workspace, or use **All tabs**. Open **Agents** for active work.
- **Check a host key warning** with the server administrator before reconnecting. Never accept an unfamiliar fingerprint.

For help, email support@intelligentiterations.com with the app version, operating system version and steps that reproduce the problem. Leave out credentials, addresses, private keys and terminal contents. Report vulnerabilities privately using the [security policy](SECURITY.md).

On iOS 26 or later, tap the bell and select **Watch for 15 minutes**. It stops at the next completion or earlier if iOS ends it. Reopen the app to check missed turns.

## Connect

Nearby search lists computers advertising SSH over Bonjour on the same network. It starts only on request. If your computer is missing, enter its hostname or IP address. On iOS, check **Settings → Privacy & Security → Local Network** to change access. Selecting a result fills in the form without signing in.

**Mobile UI** adds Herdr tab and pane controls and alerts over the authenticated SSH connection. The optional **Show my Tailscale devices** switch uses the server's Tailscale network after sign-in. Leave it off for ordinary Wi-Fi discovery.

1. Enter an SSH address such as `dev@mac.local` or `server.example:2222` and tap the arrow. To search your Wi-Fi network instead, tap **Find nearby**. Allow Local Network access if iOS asks. Tap a computer to fill its hostname and port, then enter your username. You can also enter the address manually or paste an SSH URL.
2. Use a password or select your OpenSSH or PEM key in Files. Leave **Save on this device** checked to remember the login, or clear it for a one-time login. Tap **Open Herdr**.
3. Compare the first fingerprint with one you know belongs to the server. A changed key stops the connection.
4. Pick an existing session. With six or more running sessions, type part of a name to filter the list. If none are running, Herdr opens the default session. Closing the phone connection leaves your remote session with Herdr. To return from another terminal, SSH to the same account and use `herdr` or `herdr session attach NAME`.

**Open SSH shell** gives you a regular login prompt. Use it for an older TUI release, a custom shell alias or a host that restricts SSH command channels. The terminal works independently of Herdr.

**Mobile UI** is on by default for new connections. To control Herdr directly, switch it off and choose **Use native TUI**. You keep the terminal keyboard, paste and touch scrolling. The workspace picker, pane controls, local alerts and automatic startup are unavailable in this mode. Your existing saved preference is respected. See [what runs on your server](#what-runs-and-where).

Once the shell opens, Open Shepherd can save the password or the private key and its passphrase. Tap the saved login to reconnect. Signing in with new credentials replaces the saved login for that server, port and username only after the new shell opens. A failed login leaves your previous credentials intact. Tap the trash button and confirm **Forget** to remove a login. Skipping a save leaves any existing login unchanged.

The keyboard button opens the keyboard. Tap the terminal to dismiss it, drag to scroll and use the paste button with the keyboard open or closed. Open Shepherd asks before sending multiline text or control characters.

## Manage Herdr on a phone

**Mobile UI** lets you switch workspaces, tabs and panes with a tap. Leave it on when you connect, then tap **Open Herdr** or start Herdr from your shell. If the app cannot load tabs, use **Try again**.

To launch Herdr on startup, turn on **Mobile UI**, **Save on this device** and **Open Herdr at startup**. Connect once and verify the server. The next time the app starts it reconnects to the last saved account if you enabled startup for that account. It resumes the live Herdr session or opens the default one. If Herdr is unavailable the shell stays usable. A notification takes precedence over startup.

To stop automatic connections, close the session and switch off **Open Herdr at startup**. Forgetting a login also removes its startup preference.

Tap the title or **switch** on the terminal header. Open Shepherd draws the picker in Flutter using the workspace, tab and pane metadata from Herdr.

- **Tabs** opens your workspaces. Choose a workspace, then tap a tab to switch. Browsing a workspace leaves the terminal where it is. The back arrow returns to workspaces. Choose **All tabs** (the list icon on smaller screens) for one list with workspace names. Use **Workspaces** (the folder icon) to switch back. Open Shepherd remembers this choice on the phone.
- **Agents** shows blocked agents first, followed by working agents across all workspaces. The robot button on the terminal opens this view directly. Its badge counts both states and turns gold when an agent needs input. Tap an agent to focus its pane, or use the lines icon to review recent output without moving focus. **Show all** includes finished and idle agents.
- **Panes** are behind the split icon beside each tab. Expand a tab and tap a pane to focus it. The folder-plus button on the workspace list creates a workspace. The plus button inside a workspace creates a tab there. In **All tabs** it adds a tab to the active workspace.

Use the menu beside a workspace, tab or pane to rename, focus or close it. The workspace menu can add a tab in that workspace. The pane menu can split right or down, zoom the pane or show all panes. Closing can stop running commands. Open Shepherd shows the affected pane count and checks the pane IDs again before sending a close request.

On a phone, only side-by-side panes get a wider terminal. Stacked panes stay at screen width, including while typing. Swipe sideways across the terminal to pan. The subtitle shows the pane receiving input. Panning leaves focus where it was. Tap a pane in the picker to bring it into view and send input there. Zooming or returning to a single pane restores a screen-width terminal. The keyboard bar and controls stay in place.

Choose **Review output** for the active pane or open it from another pane's menu. Scroll, filter and select text in the reader without focusing that pane or sending scroll events to the shell. The reader requests up to 300 recent unwrapped lines over SSH. **Load more history** requests up to 1,500 lines. Responses are limited to the last 100,000 characters. Tap refresh to take a new snapshot. The reader keeps text in memory while open and writes no history file. Live terminal scrolling still goes to Herdr.

## Send an image

Tap the photo button beside the paste button on the terminal keyboard bar and choose up to four photos or screenshots. Or copy an image in another app and tap the paste button. Open Shepherd saves each image on your server and pastes its file path into the focused pane. Codex and Claude Code attach an image from its path, so the agent receives the picture with your next message. A shell pane just shows the path.

The photo button opens the system photo picker. Open Shepherd needs no photo library permission and receives only the photos you choose.

Up to four images are sent at a time. PNG, GIF and WebP files up to 10 MB are sent unchanged, so screenshots stay sharp. Photos, such as JPEG and HEIC, and larger files are converted to JPEG with the longest side at most 2,048 pixels. The conversion turns photos upright and removes location and camera details. The connection form's **Paste** accepts text only.

The server needs a writable home with `/bin/sh`, `mktemp`, `head` and `find`. Python and the helper are not required. See [What runs and where](#what-runs-and-where) for the folder used.

## Get local Herdr alerts

1. Keep **Mobile UI** on and open Herdr over SSH. The first time the app detects a session, allow notifications on your device. **Include reply previews** is the default when the helper is available. Saved choices, including **Completion only** and **Off**, take priority.
2. Tap the bell to change the setting for this login and session. When available, a preview shows the final Codex or Claude reply. Your phone may show this text on the lock screen. With no matching reply the phone stays quiet. Choose **Completion only** to show just the session, pane and turn number. On hosts without the helper, alerts start off until you choose this option.
3. Choose **Off** to stop checking and clear the completion checkpoint. If you denied permission, enable notifications for Open Shepherd in device settings.

**Live status.** Icons and labels update while the picker is open, even with alerts off. A tab shows the highest-priority status among its panes, including background panes. A gold hand means **Blocked** (needs input), a blue bolt means **Working**, a purple check means **Done** (unseen completion) and a pause means **Idle**. A terminal icon indicates a shell or unknown status. Open Shepherd uses Herdr's tab status when individual statuses are unavailable. Browsing does not request terminal output.

**Open a notification.** Tap a local alert to return to the exact pane that finished, even if the tab name or position changed. If Open Shepherd needs a new SSH login it fills in the matching server and username. Tap the matching saved login or sign in manually to continue. If another connection is open, tap **Switch** to leave it first. A changed host key, restarted Herdr session or removed pane prevents automatic focus.

For automatic detection use a Linux or macOS SSH server with a PTY, concurrent SSH command channels, `/bin/ps`, `awk`, `stat` and the Herdr CLI. Tab browsing, switching and completion checks work without Python. Opening a particular pane without the helper also uses `nc -U`. Advanced pane controls, automatic startup and previews use Python 3.9+ with SQLite and a writable home. Herdr must be installed for the SSH user and use its standard sockets under `~/.config/herdr`. Launch it directly in that shell. Wrappers and nested terminal multiplexers may hide the foreground process. The reference test uses macOS and Herdr 0.9.5. No additional app installation, service, special account, certificates or additional listening ports are needed on the host.

**Watch while switching apps.** On iOS 26 or later, wait for the bell to turn on, open it and tap **Watch for 15 minutes**. The app asks iOS to continue the current checks until the next completion, 90 successful checks or 15 minutes, whichever comes first. Cancel in the system activity or the bell menu. Changing sessions or losing the connection ends the watch. iOS may decline or stop a request. The app does not use push notifications.

**When alerts arrive.** The phone checks `herdr agent list` over the existing SSH connection every ten seconds in completion-only mode, and again on resume. A new completion only triggers a preview when the app has a matching final reply. No notification server, installed plugin or additional network port is required. Android and iOS can suspend an app after a switch or lock. A suspended or closed app cannot read fresh SSH events. On reconnect, Open Shepherd checks the same Herdr session and reports the latest missed completion per pane if Herdr still has its counter. Several turns can become one alert. A removed pane or restarted session may lose that history. The first connection establishes a quiet baseline.

## What runs and where

- **Direct terminal** runs `herdr session list --json` after SSH host verification and authentication. A selection opens a PTY using `herdr` or `herdr session attach NAME`. Only running names are offered. With Mobile UI off, the app leaves your Herdr configuration alone and skips the Python helper. **Open SSH shell** skips the list.
- **Mobile UI**, when enabled, sends the bundled [Python source](host/relay_herdr.py) as a compressed SSH command. It binds the terminal to a random ID, checks the foreground process and talks to Herdr over the account's Unix socket. It watches agent status changes on a separate channel of the authenticated SSH connection. Reply previews use that helper, which can also supply completion counters if the CLI is unavailable. Terminal output cannot request a notification. The watcher exits when its channel closes.
- **Completion only** skips transcript access. **Include reply previews** permits the plugin to read the tail of a matching local Codex or Claude transcript and, for Codex, look up the session in its local index. Only fresh final replies qualify. The preview is capped at 500 characters and may appear on the lock screen. The helper waits up to 12 seconds for a late reply from the same conversation and turn. If it cannot find one, tap the session alert to open the pane. The host needs the corresponding Herdr agent integration to report the session ID. Without Python, alerts use completion counters only.
- **Phone storage** includes the last endpoint and username, trusted fingerprints, preferences, last Herdr session, per-session counters, reply ID hashes and destinations for up to 64 recent alerts. Each notification carries a random lookup ID. Its destination stays on the phone and records the verified account, session, socket generation and pane ID. Alert settings are scoped to the host, port, username, verified key and session. Open Shepherd encrypts login records and connection settings in separate local files excluded from backup. The random encryption key stays in the device-only iOS Keychain or Android Keystore. The original key file stays where you selected it. It does not save a transcript or preview text in preferences. iOS may retain delivered notifications in Notification Center.
- **Host storage with the optional helper** is a per-user terminal registry at `~/.local/share/relay-terminal/terminals.sqlite` with terminal IDs, TTYs, process IDs and creation times. Entries older than seven days are pruned on a subsequent plugin login. A pre-existing `~/.config/herdr/relay-phone.toml` is used if present. The optional [profile generator](host/phone_config.py) needs `tomlkit` and runs only when invoked manually with source and destination paths.
- **Images you paste or choose** are sent over a separate channel of the authenticated SSH connection to `~/.cache/open-shepherd/images/` (or `$XDG_CACHE_HOME/open-shepherd/images/`). Each image gets its own folder that only your account can read. Folders older than a day are deleted the next time you send an image. The app pastes only the file path into the terminal.
- **Show my Tailscale devices** is a separate opt-in. It reads the host's existing Tailscale status and SSH known hosts over SSH. Only matching online peers are listed and cached for that account. Each new host still requires fingerprint verification. Open Shepherd can be used entirely on a local network without Tailscale.
