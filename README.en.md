<img src="docs/screenshots/app-icon.png" width="96" alt="App icon">

# Claude & Codex Multi-Account

[简体中文](README.md) · **English**

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-D85A30.svg)](LICENSE)
[![Platform: macOS 14+](https://img.shields.io/badge/platform-macOS_14%2B-1A1915.svg)](#requirements)
[![Swift](https://img.shields.io/badge/SwiftUI-native-F05138.svg)](app/)
[![Network: none](https://img.shields.io/badge/network-none-5DCAA5.svg)](#privacy--safety)

**Run several Claude and Codex (ChatGPT) accounts on one Mac — side by side, always signed in, with one native dashboard.**

Switch between your personal and work Claude accounts without logging out, open a second Codex account next to the first, keep chats and projects shared (or fully separate), and watch every account's 5-hour and weekly usage limits in one place.

![Overview — Claude and Codex accounts in one window](docs/screenshots/en/shell-overview.png)

> **Unofficial.** A community tool, not affiliated with or endorsed by Anthropic or OpenAI. "Claude" is a trademark of Anthropic, PBC; "Codex" and "ChatGPT" are trademarks of OpenAI. The app is a thin launcher around the official desktop apps and never modifies them.

## Why

Claude Desktop and the Codex app each sign in **one account at a time**. With a personal plan plus a work plan (or client accounts), you log out and back in all day — and lose track of which account has quota left. This app gives every account its own permanently signed-in instance, runs as many as you like at once, and shows them all on one dashboard.

## Features

### Claude
- **Unlimited Claude Desktop accounts**, each its own Dock app, all running at the same time and staying signed in.
- **Usage limits per account** — 5-hour and weekly usage bars with reset times, so you know which account to use next.
- **Claude Code per account** — one click opens Terminal running `claude` as that account. Conversation history (`projects/`, `history.jsonl`) is shared, so `claude --resume` sees everything from any account.
- **Shared memory (optional)** — a bundled local MCP server lets every Claude account read and write the same notes.
- **Live monitoring** — CPU, memory, terminals and a leak gauge for Claude Desktop's known terminal-handle leak, with one-click restart.
- **Sign-in routing** — send the browser login callback to the right account instead of whichever window macOS picks.

![Claude accounts with usage limits](docs/screenshots/en/page-claude-usage.png)

### Codex (ChatGPT desktop)
- **Multiple Codex accounts** — add as many logins as you need.
- **Shared or separate, per account**
  - *Shared*: same chats, projects, `AGENTS.md` and skills as your normal Codex; switching is one click.
  - *Separate*: everything of its own, and it can run **at the same time** as your other Codex accounts.
- **Usage limits** — 5-hour and weekly limits for each account, read from Codex's own local records.
- **Codex CLI per account** — open Terminal running `codex` with that account's login, in any recent project.

| Codex accounts | Account detail |
|---|---|
| ![Codex accounts](docs/screenshots/en/shell-codex.png) | ![Codex account detail with usage limits](docs/screenshots/en/codex-detail.png) |

| New Codex account: shared or separate | Menu bar switcher |
|---|---|
| ![Shared or separate account](docs/screenshots/en/sheet-new-codex.png) | ![Menu bar switcher](docs/screenshots/en/menu-content.png) |

### Everyday
- **Stack** — tile all Claude windows, Codex windows and terminals side by side in one click.
- **Menu bar switcher**, keyboard shortcuts, list or card view.
- **Warm or cool theme**, light and dark mode, **English and 简体中文** UI.
- **Cleanup** — clear regenerable caches per account (never logins or chats).

| Dark mode | Cool theme |
|---|---|
| ![Dark mode](docs/screenshots/en/shell-overview-dark.png) | ![Cool theme](docs/screenshots/en/shell-overview-cool-dark.png) |

## Switching accounts & what's shared

Running Claude Code / Codex CLI as a given account in Cursor or any terminal (Copy Terminal Command, one-word aliases, switching when a quota runs out), and what is shared between the desktop apps, the command line and accounts: see **[docs/SWITCHING.md](docs/SWITCHING.md#english)**.

## How it works

- **Claude**: Claude Desktop is an Electron app. Started with `--user-data-dir=<folder>`, it keeps its whole session in that folder. Each account gets its own folder under `~/.claude-instances/` and a tiny `.app` wrapper that launches the real Claude.app pointed at it.
- **Codex**: each account gets its own `CODEX_HOME`. Shared accounts link their chat folders to your normal `~/.codex`, and separate accounts keep their own.
- **Usage limits** come only from local files the official tools already write. Codex records them in its session files. For Claude, the bundled `ProfilesStatusLine` is installed as each account's Claude Code status line, and it saves the numbers Claude Code passes to it.

## Privacy & safety

- **Never touches credentials.** No passwords, tokens, cookies or Keychain. Each app manages its own login inside its own folder.
- **No network, no telemetry.** The app makes no network connections at all.
- **Never modifies Claude.app or the Codex app**, so their code signatures stay intact.
- Your normal Claude data folder is left alone, and deleting an account's data takes a typed confirmation.

## Requirements

- macOS 14 (Sonoma) or newer
- [Claude Desktop](https://claude.ai/download) and/or the [Codex app](https://openai.com/codex/)
- Optional: [Claude Code](https://docs.anthropic.com/en/docs/claude-code) and the Codex CLI for the terminal features

## Install

### Download (recommended)

**[⬇ Download the latest DMG](https://github.com/yf122233455-stack/claude-codex-multi-account/releases/latest)**, open it and drag **Claude & Codex Multi-Account.app** to Applications. It's a universal build for Apple silicon and Intel Macs.

> On first launch macOS says it can't verify the developer, because the app isn't notarized by Apple. To allow it, open System Settings → Privacy & Security and click "Open Anyway", or run this in Terminal:
> ```bash
> xattr -dr com.apple.quarantine "/Applications/Claude & Codex Multi-Account.app"
> ```
> See [docs/INSTALL.md](docs/INSTALL.md) for details.

### Build from source

Build with the free Xcode Command Line Tools (no full Xcode needed):

```bash
git clone https://github.com/yf122233455-stack/claude-codex-multi-account.git
cd claude-codex-multi-account
bash scripts/build.sh
ditto "dist/Claude & Codex Multi-Account.app" "/Applications/Claude & Codex Multi-Account.app"
open "/Applications/Claude & Codex Multi-Account.app"
```

## Development

```bash
cd app && swift build                       # build
cd app && swift run ProfilesCoreTests       # logic tests
cd app && swift run ProfilesSnapshotTests   # golden-image UI tests
bash tests/run-tests.sh                     # engine tests
```

The app is a SwiftPM package in `app/`, built with SwiftUI. Live data comes from the bash engine `src/engine.sh`. See [CLAUDE.md](CLAUDE.md) for the architecture and project rules.

## Credits

This project is a derivative of **[Claude Profiles by jyito](https://github.com/jyito/Claude-Profiles)** (Apache-2.0), which created the multi-instance Claude launcher and dashboard. This fork adds:

- Codex account switching with shared or separate modes
- Usage limits for Claude and Codex
- Claude Code per account, with shared history
- Shared memory
- A redesigned sidebar UI
- A Simplified Chinese interface

See [NOTICE](NOTICE).

## License

[Apache-2.0](LICENSE). Original work © 2026 jyito; additions and modifications © 2026 yf122233455-stack. Icons from [Reicon](https://reicon.dev) (MIT) — see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

If this saves you a few logouts a day, a ⭐ helps others find it.
