<h1 align="center">
  <a href="https://open-shepherd.web.app/"><img src="assets/readme/banner.png" width="100%" alt="Open Shepherd"></a>
</h1>

<p align="center">
  <strong>Herdr TUI on iPhone, iPad and Android.</strong>
</p>

<p align="center">
  <a href="https://apps.apple.com/app/open-shepherd-ssh-terminal/id6847090531">Download on the App Store</a> ·
  <a href="https://open-shepherd.web.app/">Website</a> ·
  <a href="https://join.slack.com/t/intelligentit-edj1226/shared_invite/zt-4js1aoysi-o5J8vT6IMdV23p2yQ4VRdA">Join Slack</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#build-from-source">Build</a>
</p>

Open Shepherd connects over SSH to the [Herdr TUI](https://github.com/herdrdev/herdr) sessions you already use. Answer an agent from your phone, then pick up in the same pane at your desk. Your agents keep running on your machine.

<p align="center">
  <a href="assets/readme/sessions.png"><img src="assets/readme/sessions.png" width="31%" alt="Choose a running Herdr session on your SSH host"></a>
  <a href="assets/readme/agents.png"><img src="assets/readme/agents.png" width="31%" alt="The agent list puts a blocked reviewer above two working agents"></a>
  <a href="assets/readme/terminal.png"><img src="assets/readme/terminal.png" width="31%" alt="A live terminal showing passing tests above the phone shortcut keys"></a>
</p>

- **See who needs you.** Blocked agents appear first. Tap one to jump to its pane, or read its output without changing focus.
- **Read the reply.** By default, alerts only appear when Open Shepherd can show the final Codex or Claude reply. Tap to reopen the pane. Choose [Completion only](SUPPORT.md#get-local-herdr-alerts) to keep replies off your lock screen.
- **Keep your shortcuts.** Tap through workspaces, tabs and panes, or switch off **Mobile UI** under **Advanced** for the native TUI. Esc, Tab, Ctrl and the arrow keys work in both modes.

## Quick start

You need a reachable SSH host with Herdr TUI installed. You can connect directly, even on a local network without internet. No Open Shepherd account or relay required.

1. Run `herdr` on your usual machine and start an agent.
2. On your phone, enter an SSH address such as `dev@mac.local` and tap the arrow, or tap **Find nearby** on the same Wi-Fi.
3. Enter your SSH username and choose a key or password. Tap **Open Herdr**, verify the host fingerprint and pick your session.

[Themes](SUPPORT.md#choose-a-theme) · [Touch-friendly UI](SUPPORT.md#manage-herdr-on-a-phone) · [Notifications](SUPPORT.md#get-local-herdr-alerts) · [What runs on your server](SUPPORT.md#what-runs-and-where) · [Troubleshooting](SUPPORT.md)

## Build from source

Install [Flutter](https://docs.flutter.dev/get-started/install) and connect a device or start a simulator.

```sh
git clone https://github.com/intelligent-iterations/ii-open-shepherd.git
cd ii-open-shepherd
flutter pub get --enforce-lockfile
flutter run
```

[Android setup](CONTRIBUTING.md#android) · [iOS setup](CONTRIBUTING.md#iphone-and-ipad) · [Contributing](CONTRIBUTING.md) · [Privacy](PRIVACY.md) · [Security](SECURITY.md)

---

Open Shepherd is an independent project by [Intelligent Iterations](https://intelligentiterations.com/), unaffiliated with Herdr. [MIT license](LICENSE).

[![OpenSSF Scorecard](https://img.shields.io/badge/OpenSSF-Scorecard-16775e)](.github/workflows/scorecard.yml)
