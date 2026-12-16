<p align="center">
  <img src="docs/brand/icon.svg" width="160" alt="CSwapBar logo">
</p>

<h1 align="center">CSwapBar</h1>

<p align="center">
  <strong>All your Claude Code accounts, one click away in the macOS menu bar.</strong><br>
  A native SwiftUI companion for <a href="https://github.com/realiti4/claude-swap">CSwap</a>. See 5-hour and 7-day usage at a glance, switch accounts instantly, and hide everything with one toggle when you share your screen.
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
  <img alt="SwiftUI" src="https://img.shields.io/badge/UI-SwiftUI-0A84FF">
  <img alt="MIT License" src="https://img.shields.io/badge/license-MIT-34C759">
  <img alt="Unofficial" src="https://img.shields.io/badge/status-unofficial-8E8E93">
  <a href="https://github.com/iamv1n/cswapbar/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/iamv1n/cswapbar?color=D77D60&label=release"></a>
</p>

<p align="center">
  <a href="https://iamv1n.github.io/cswapbar/"><b>Website</b></a> ·
  <a href="https://github.com/iamv1n/cswapbar/releases/latest"><b>Download</b></a> ·
  <a href="docs/INSTALL.md">Install guide</a> ·
  <a href="ROADMAP.md">Roadmap</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="DEVELOPMENT.md">Development</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

<p align="center">
  <img src="docs/images/hc-meters.png" width="300" alt="CSwapBar popover in High Contrast with boxy corners: four accounts with 5-hour and 7-day meters and a suggestion to switch">
  &nbsp;&nbsp;
  <img src="docs/images/hc-custom.png" width="300" alt="The same popover in a custom gradient theme">
</p>

> **Unofficial.** CSwapBar is a community project built on top of CSwap. It is not affiliated with or endorsed by the CSwap project or Anthropic.

---

## Features

- **Every account at a glance.** 5-hour and 7-day usage, reset countdowns, plan, and organization for each account CSwap manages.
- **One-click switching.** CSwapBar reports success only after CSwap confirms the switch.
- **Manage accounts in Settings.** Sign in to another account while the current one stays active, sign in again when a login runs out, rename, leave an account out of auto-switch, remove it, or add one from a setup-token. CSwap does the work on your Mac; CSwapBar never keeps a login.
- **Privacy Mode.** One toggle hides emails, names, organizations, and plans everywhere: cards, the menu-bar title, notifications, and screen-reader labels. Accounts become "Account 01", "Account 02", and so on. Toggle it from any app with a global shortcut (**⌃⌥⌘P** by default, and you can record your own).
- **Notifications.** Alerts when usage crosses 80%, 95%, or 100% (with the reset time), when CSwap or the terminal switches accounts, when a switch fails, and when an account needs a new login. The wording follows your privacy settings.
- **Usage Island.** Prefer the notch to the menu bar? CSwapBar can live in a small black bar at the top of the screen instead of the menu bar icon (one or the other). Hover to expand, click to open. Hugs the notch or floats below the menu bar.
- **Desktop widgets.** Three compact widgets (Gauge, Active Account, All Accounts) that sit on your desktop or float on top. Drag them anywhere; they follow your theme and Privacy Mode.
- **Four layouts.** Meters, Classic, Rings, or a dense List. Pages of 4 by default, and the popover's height always fits its content.
- **23 themes.** Including **macOS Widgets** (Apple system colors, like the Calendar and Battery widgets), **macOS** (system materials and your accent color), vivid gradients, and high-contrast options. Every theme passes WCAG contrast checks in the test suite.
- **Custom themes and shapes.** Right in the theme picker: make your own themes from five colors (solid or gradient), with readability warnings, and share them as small JSON files. Shape any theme: boxy to round corners, border weight, bar thickness, and pill or square buttons.
- **Mac-native typography.** SF Pro, SF Pro Rounded, New York, or SF Mono, in three text sizes.
- **History and dashboard.** 30 days of usage per account and every switch, charted with Swift Charts and exportable as CSV. Stored only on your Mac, with accounts as anonymous keys.
- **Suggestions and auto-switch.** See which account has the most quota left, or let CSwap's auto-switch (`cswap auto`) change accounts for you. Auto-switch is off unless you turn it on.
- **Updates from GitHub.** Checks GitHub Releases once a day, and can download, verify, and install new versions for you.
- **Local-first and private.** No backend, no telemetry, no stored credentials. The only network request is the optional daily update check to GitHub. CSwap stays the source of truth.
- **Tiny.** About 20 MB of memory and near-zero idle CPU.

## Screenshots

### Layouts

<table>
  <tr>
    <td align="center"><img src="docs/images/hc-classic.png" width="240" alt="Classic layout in High Contrast"><br><sub><b>Classic</b></sub></td>
    <td align="center"><img src="docs/images/hc-rings.png" width="240" alt="Rings layout in High Contrast"><br><sub><b>Rings</b></sub></td>
    <td align="center"><img src="docs/images/hc-list.png" width="240" alt="List layout in High Contrast"><br><sub><b>List</b></sub></td>
  </tr>
</table>

### Themes and shapes

Every theme can be boxy or round. These use **Boxy** corners with no borders; Soft, Rounded, and Round are one click away in Settings → Appearance → Shape.

<table>
  <tr>
    <td align="center"><img src="docs/images/hc-light.png" width="240" alt="High Contrast Light theme with ring gauges"><br><sub><b>High Contrast Light</b> · Rings</sub></td>
    <td align="center"><img src="docs/images/hc-midnight.png" width="240" alt="Midnight theme with classic bars"><br><sub><b>Midnight</b> · Classic</sub></td>
    <td align="center"><img src="docs/images/hc-custom.png" width="240" alt="A custom gradient theme"><br><sub><b>Your own theme</b> · Gradient</sub></td>
  </tr>
</table>

### Usage Island

Turn it on in **Settings → General → Show CSwapBar in → Usage Island**. It replaces the menu bar icon, hugs the notch (or floats below the menu bar on screens without one), and expands when you hover.

<p align="center">
  <img src="docs/images/hc-island.png" width="640" alt="Usage Island collapsed around the notch: a 5-hour ring and 42%">
</p>
<p align="center">
  <img src="docs/images/hc-island-expanded.png" width="640" alt="Usage Island expanded: active account with 5-hour and weekly usage, a suggestion to switch, and the other accounts">
</p>

### History

Press **⌘Y** (or History in the popover) for 30 days of usage per account and every switch, charted with Swift Charts.

<p align="center">
  <img src="docs/images/hc-dashboard.png" width="720" alt="Usage History dashboard: switches, busiest account, readings, and a chart of 5-hour usage per account over 7 days">
</p>

### Settings

<p align="center">
  <img src="docs/images/hc-settings.png" width="720" alt="Settings, Privacy page: Privacy Mode, a global keyboard shortcut, and identity options">
</p>

<details>
<summary><b>More: Layout, Appearance, Widgets, and Privacy settings</b></summary>
<br>
<p align="center">
  <img src="docs/images/settings-layout.png" width="720" alt="Settings: choose a layout with live preview">
</p>
<p align="center">
  <img src="docs/images/settings-appearance.png" width="720" alt="Settings: theme gallery, accent colors, typography">
</p>
<p align="center">
  <img src="docs/images/settings-widgets.png" width="720" alt="Settings: desktop widgets">
</p>
<p align="center">
  <img src="docs/images/settings-privacy.png" width="720" alt="Settings: Privacy Mode and individual privacy controls">
</p>
<p align="center">
  <img src="docs/images/popover-paper-list.png" width="240" alt="List layout, Paper theme">
  &nbsp;
  <img src="docs/images/popover-sky.png" width="240" alt="Meters layout, Sky gradient theme">
  &nbsp;
  <img src="docs/images/popover-privacy.png" width="240" alt="Privacy Mode in the light macOS Widgets theme">
</p>
</details>

<sub>All screenshots use made-up sample accounts.</sub>

## Desktop widgets

Turn them on in **Settings → Widgets**. Right-click a widget to hide it or open Settings.

<p align="center">
  <img src="docs/images/hc-widget-gauge.png" height="160" alt="Gauge widget: 42% 5-hour usage ring">
  &nbsp;
  <img src="docs/images/hc-widget-active.png" height="160" alt="Active Account widget with 5-hour and 7-day rings">
  &nbsp;
  <img src="docs/images/hc-widget-accounts.png" height="160" alt="All Accounts widget listing usage for each account">
</p>

These are built into the app, not WidgetKit, so they need no Xcode extension or Apple Developer account.

## Requirements

- macOS 14 Sonoma or later
- [CSwap](https://github.com/realiti4/claude-swap) 1.1.0 or later (1.6.0 or later to sign in to accounts from Settings → Accounts):

  ```bash
  uv tool install claude-swap
  cswap add          # once per Claude account, or use Settings → Accounts
  ```

## Install

### Download the DMG (recommended)

1. Download **CSwapBar-&lt;version&gt;.dmg** from the [latest release](https://github.com/iamv1n/cswapbar/releases/latest).
2. Open it and drag **CSwapBar** onto **Applications**.
3. Allow the first launch. CSwapBar is open source but **not notarized** by Apple, so macOS blocks it once:
   - **macOS 15 Sequoia or later:** try to open it and click **Done**. Then go to **System Settings → Privacy & Security** and click **Open Anyway**.
   - **macOS 14 Sonoma:** right-click the app in Applications, choose **Open**, then click **Open**.
   - **Any version:** `xattr -dr com.apple.quarantine /Applications/CSwapBar.app`

The [install guide](docs/INSTALL.md) has step-by-step details, a fix for the "damaged" message, checksum verification, updating, and uninstalling.

### One-line install from source

Builds locally, so there's no Gatekeeper prompt. Needs the Command Line Tools (`xcode-select --install`):

```bash
curl -fsSL https://raw.githubusercontent.com/iamv1n/cswapbar/main/scripts/get.sh | bash
```

### Build from source

```bash
git clone https://github.com/iamv1n/cswapbar.git
cd cswapbar
./scripts/install.sh
```

## Using CSwapBar

| Action | How |
| --- | --- |
| Open the popover | Click the ⇄ icon in the menu bar, or **⌃⌥⌘C** from any app |
| Switch account | Click **Switch**, press **⌘1**–**⌘9**, or highlight a card with **↑ / ↓** and press **Return** |
| Privacy Mode | **⌃⌥⌘P** from any app, the eye icon, or **⇧⌘P** while the popover is open |
| Refresh now | **⌘R** |
| Next / previous page | **→ / ←** |
| Settings | Gear icon, or **⌘,** (then **⌘1**–**⌘9** for each page) |
| Close | **Esc** (popover), **⌘W** (Settings) |
| Quit | **⌘Q** |

Both global shortcuts can be changed or turned off (Settings → General → Keyboard, and Settings → Privacy). Settings → General lists every shortcut.

## How it works

CSwapBar holds no credentials and has no backend. Apart from the update check (an anonymous request to GitHub's public API, which you can turn off), it makes no network requests. It runs the `cswap` CLI directly, without a shell and with timeouts (`list --json`, `status --json`, `switch <n> --json`), and shows the results. Settings → Accounts runs `cswap login`, `add`, `add-token`, `alias`, `enable`/`disable` and `remove` the same way, then lists the accounts again to confirm the change. Signing in uses claude.ai in a browser window you pick; a pasted token goes to CSwap on standard input, never on the command line. After every switch it asks CSwap for the active account and reports success only once CSwap confirms it.

CSwap also ships its own menu bar (`cswap menubar`). CSwapBar is an alternative front end focused on a native interface, Privacy Mode, and customization. If you run both, both will poll usage.

Privacy Mode hides information on screen. It doesn't protect files, processes, or memory on your Mac.

Using multiple Claude accounts is your responsibility under Anthropic's terms.

## Development

```bash
git clone https://github.com/iamv1n/cswapbar.git && cd cswapbar
./scripts/setup.sh --run     # checks tools, builds, tests, launches a debug build
```

[DEVELOPMENT.md](DEVELOPMENT.md) covers the architecture, scripts, debug and snapshot flags, testing, and the release process. [CONTRIBUTING.md](CONTRIBUTING.md) covers the ground rules and PR workflow. See [ROADMAP.md](ROADMAP.md) for what's next and [CHANGELOG.md](CHANGELOG.md) for what's shipped. CSwapBar uses [Semantic Versioning](https://semver.org); the current version is in [`VERSION`](VERSION).

## About the author

**Vineet Likhitkar** · [@iamv1n](https://github.com/iamv1n)

## Credits

Built on [CSwap (claude-swap)](https://github.com/realiti4/claude-swap) by Onur Cetinkol, MIT License. See [NOTICE](NOTICE).

"Claude" and "Claude Code" are trademarks of Anthropic, used here only to describe compatibility.

## License

MIT © 2026 Vineet Anil Likhitkar. See [LICENSE](LICENSE).
