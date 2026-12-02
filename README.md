# Claude & Codex Multi-Account

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-D85A30.svg)](LICENSE)
[![Platform: macOS 14+](https://img.shields.io/badge/platform-macOS_14%2B-1A1915.svg)](#requirements)
[![Swift](https://img.shields.io/badge/SwiftUI-native-F05138.svg)](app/)
[![Network: none](https://img.shields.io/badge/network-none-5DCAA5.svg)](#privacy--safety)

**Run several Claude and Codex (ChatGPT) accounts on one Mac — side by side, always signed in, with per-account usage limits.**

**在一台 Mac 上同时运行多个 Claude 和 Codex（ChatGPT）账号：并排打开、一直保持登录、按账号显示额度。**

![Overview](docs/screenshots/en/shell-overview.png)

<details open>
<summary><b>🇬🇧 English</b> (click to collapse)</summary>

Switch between your personal and work Claude accounts without logging out, open a second Codex account next to the first, keep chats and projects shared (or fully separate), and watch every account's 5-hour and weekly usage limits in one place.

> **Unofficial.** A community tool, not affiliated with or endorsed by Anthropic or OpenAI. "Claude" is a trademark of Anthropic, PBC; "Codex" and "ChatGPT" are trademarks of OpenAI. The app is a thin launcher around the official desktop apps and never modifies them.

### Why

Claude Desktop and the Codex app each sign in **one account at a time**. With a personal plan plus a work plan (or client accounts), you log out and back in all day — and lose track of which account has quota left. This app gives every account its own permanently signed-in instance, runs as many as you like at once, and shows them all on one dashboard.

### Features

#### Claude
- **Unlimited Claude Desktop accounts**, each its own Dock app, all running at the same time and staying signed in.
- **Usage limits per account** — 5-hour and weekly usage bars with reset times, so you know which account to use next.
- **Claude Code per account** — one click opens Terminal running `claude` as that account. Conversation history (`projects/`, `history.jsonl`) is shared, so `claude --resume` sees everything from any account.
- **Shared memory (optional)** — a bundled local MCP server lets every Claude account read and write the same notes.
- **Live monitoring** — CPU, memory, terminals and a leak gauge for Claude Desktop's known terminal-handle leak, with one-click restart.
- **Sign-in routing** — send the browser login callback to the right account instead of whichever window macOS picks.

![Claude accounts with usage limits](docs/screenshots/en/page-claude-usage.png)

#### Codex (ChatGPT desktop)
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

#### Everyday
- **Stack** — tile all Claude windows, Codex windows and terminals side by side in one click.
- **Menu bar switcher**, keyboard shortcuts, list or card view.
- **Warm or cool theme**, light and dark mode, **English and 简体中文** UI.
- **Cleanup** — clear regenerable caches per account (never logins or chats).

| Dark mode | Cool theme |
|---|---|
| ![Dark mode](docs/screenshots/en/shell-overview-dark.png) | ![Cool theme](docs/screenshots/en/shell-overview-cool-dark.png) |

### How it works

- **Claude**: Claude Desktop is an Electron app. Started with `--user-data-dir=<folder>`, it keeps its whole session in that folder. Each account gets its own folder under `~/.claude-instances/` and a tiny `.app` wrapper that launches the real Claude.app pointed at it.
- **Codex**: each account gets its own `CODEX_HOME`. Shared accounts link their chat folders to your normal `~/.codex`, and separate accounts keep their own.
- **Usage limits** come only from local files the official tools already write. Codex records them in its session files. For Claude, the bundled `ProfilesStatusLine` is installed as each account's Claude Code status line, and it saves the numbers Claude Code passes to it.

### Privacy & safety

- **Never touches credentials.** No passwords, tokens, cookies or Keychain. Each app manages its own login inside its own folder.
- **No network, no telemetry.** The app makes no network connections at all.
- **Never modifies Claude.app or the Codex app**, so their code signatures stay intact.
- Your normal Claude data folder is left alone, and deleting an account's data takes a typed confirmation.

### Requirements

- macOS 14 (Sonoma) or newer
- [Claude Desktop](https://claude.ai/download) and/or the [Codex app](https://openai.com/codex/)
- Optional: [Claude Code](https://docs.anthropic.com/en/docs/claude-code) and the Codex CLI for the terminal features

### Install

Build from source with the free Xcode Command Line Tools (no full Xcode needed):

```bash
git clone https://github.com/yf122233455-stack/claude-codex-multi-account.git
cd claude-codex-multi-account
bash scripts/build.sh
cp -R "dist/Claude Profiles.app" ~/Applications/
open ~/Applications/"Claude Profiles.app"
```

### Development

```bash
cd app && swift build                       # build
cd app && swift run ProfilesCoreTests       # logic tests
cd app && swift run ProfilesSnapshotTests   # golden-image UI tests
bash tests/run-tests.sh                     # engine tests
```

The app is a SwiftPM package in `app/`, built with SwiftUI. Live data comes from the bash engine `src/engine.sh`. See [CLAUDE.md](CLAUDE.md) for the architecture and project rules.

### Credits

This project is a derivative of **[Claude Profiles by jyito](https://github.com/jyito/Claude-Profiles)** (Apache-2.0), which created the multi-instance Claude launcher and dashboard. This fork adds:

- Codex account switching with shared or separate modes
- Usage limits for Claude and Codex
- Claude Code per account, with shared history
- Shared memory
- A redesigned sidebar UI
- A Simplified Chinese interface

See [NOTICE](NOTICE).

### License

[Apache-2.0](LICENSE). Icons from [Reicon](https://reicon.dev) (MIT) — see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

If this saves you a few logouts a day, a ⭐ helps others find it.

</details>

<details>
<summary><b>🇨🇳 简体中文</b>（点击展开）</summary>

个人号和工作号不用再反复登出登入。第二个 Codex 账号可以和第一个同时开。聊天和项目可以共享，也可以完全独立。每个账号的 5 小时额度和每周额度都在一个地方看得到。

> **非官方工具。** 这是社区项目，与 Anthropic、OpenAI 无关，也未获其认可。"Claude" 是 Anthropic, PBC 的商标，"Codex"、"ChatGPT" 是 OpenAI 的商标。本应用只是官方桌面应用的启动器，不会修改它们。

### 为什么做这个

Claude 桌面端和 Codex 应用**一次都只能登录一个账号**。手里有个人套餐加工作套餐（或者客户账号）的话，一天要登出登入很多次，还搞不清哪个账号还有额度。这个应用让每个账号都有自己的、一直登录着的实例，想开几个开几个，全部显示在一个面板上。

### 功能

#### Claude
- **不限数量的 Claude 桌面账号**：每个账号是 Dock 里的一个独立应用，可以同时运行，一直保持登录。
- **按账号显示额度**：5 小时额度和每周额度的进度条，带重置时间，一眼看出下一个该用哪个账号。
- **每个账号的 Claude Code**：一键用这个账号在终端里运行 `claude`。对话记录（`projects/`、`history.jsonl`）是共享的，在任何账号里 `claude --resume` 都能看到全部对话。
- **共享记忆（可选）**：内置一个本地 MCP 服务，所有 Claude 账号读写同一份笔记。
- **实时监控**：CPU、内存、终端数，以及针对 Claude 桌面端终端句柄泄漏的仪表，一键重启回收。
- **登录路由**：浏览器登录回跳时，可以指定交给哪个账号，而不是由 macOS 随便挑一个窗口。

![带额度显示的 Claude 账号](docs/screenshots/zh/page-claude-usage.png)

#### Codex（ChatGPT 桌面端）
- **多个 Codex 账号**：需要几个加几个。
- **每个账号自选共享或独立**
  - **共享**：和你平时的 Codex 用同一份聊天、项目、`AGENTS.md` 和技能，一键切换。
  - **独立**：一切都是自己的，可以和其他 Codex 账号**同时运行**。
- **额度显示**：每个账号的 5 小时额度和每周额度，读取的是 Codex 自己写在本地的记录。
- **每个账号的 Codex CLI**：用这个账号的登录在终端里运行 `codex`，可以直接进最近的项目。

| Codex 账号 | 账号详情 |
|---|---|
| ![Codex 账号](docs/screenshots/zh/shell-codex.png) | ![带额度的 Codex 账号详情](docs/screenshots/zh/codex-detail.png) |

| 新建 Codex 账号：共享或独立 | 菜单栏切换器 |
|---|---|
| ![共享或独立](docs/screenshots/zh/sheet-new-codex.png) | ![菜单栏切换器](docs/screenshots/zh/menu-content.png) |

#### 日常
- **平铺**：一键把所有 Claude 窗口、Codex 窗口和终端并排摆好。
- **菜单栏切换器**、快捷键、卡片 / 列表视图。
- **暖色 / 冷色主题**，浅色和深色模式，**简体中文 / English** 界面。
- **清理**：按账号清理可再生成的缓存，绝不删登录信息和聊天。

| 深色模式 | 冷色主题 |
|---|---|
| ![深色模式](docs/screenshots/zh/shell-overview-dark.png) | ![冷色主题](docs/screenshots/zh/shell-overview-cool-dark.png) |

### 原理

- **Claude**：Claude 桌面端是 Electron 应用。用 `--user-data-dir=<文件夹>` 启动时，它会把整个登录会话放在那个文件夹里。每个账号在 `~/.claude-instances/` 下有自己的文件夹，再配一个很小的 `.app` 外壳，启动真正的 Claude.app 并指向这个文件夹。
- **Codex**：每个账号有自己的 `CODEX_HOME`。共享账号把聊天文件夹链接到你平时的 `~/.codex`，独立账号用自己的。
- **额度**只来自官方工具本来就会写的本地文件。Codex 写在自己的会话记录里。Claude 这边，内置的 `ProfilesStatusLine` 会被设为每个账号 Claude Code 的状态栏，由它保存 Claude Code 传过来的额度数字。

### 隐私与安全

- **绝不碰登录凭证。** 不读取密码、令牌、Cookie 或钥匙串，每个应用在自己的文件夹里自己管理登录。
- **不联网，不收集数据。** 本应用不发起任何网络连接。
- **不修改 Claude.app 和 Codex 应用**，它们的代码签名保持完好。
- 你平时的 Claude 数据文件夹不会被动到；删除某个账号的数据需要手动输入确认。

### 系统要求

- macOS 14（Sonoma）或更新版本
- [Claude 桌面端](https://claude.ai/download) 和 / 或 [Codex 应用](https://openai.com/codex/)
- 可选：[Claude Code](https://docs.anthropic.com/en/docs/claude-code) 和 Codex CLI（终端相关功能需要）

### 安装

用免费的 Xcode Command Line Tools 从源码构建，不需要完整的 Xcode：

```bash
git clone https://github.com/yf122233455-stack/claude-codex-multi-account.git
cd claude-codex-multi-account
bash scripts/build.sh
cp -R "dist/Claude Profiles.app" ~/Applications/
open ~/Applications/"Claude Profiles.app"
```

### 开发

```bash
cd app && swift build                       # 构建
cd app && swift run ProfilesCoreTests       # 逻辑测试
cd app && swift run ProfilesSnapshotTests   # 界面截图对比测试
bash tests/run-tests.sh                     # 引擎测试
```

应用是 `app/` 里的一个 SwiftPM 包，界面用 SwiftUI 写成，实时数据来自 bash 引擎 `src/engine.sh`。架构和项目规则见 [CLAUDE.md](CLAUDE.md)。

### 致谢

本项目基于 **[Claude Profiles（作者 jyito）](https://github.com/jyito/Claude-Profiles)**（Apache-2.0）二次开发。原项目实现了 Claude 多实例启动器和监控面板。本仓库在此基础上新增了：

- Codex 账号切换，支持共享 / 独立模式
- Claude 和 Codex 的额度显示
- 每个账号的 Claude Code，对话记录共享
- 共享记忆
- 重新设计的侧边栏界面
- 简体中文界面

详见 [NOTICE](NOTICE)。

### 许可证

[Apache-2.0](LICENSE)。图标来自 [Reicon](https://reicon.dev)（MIT），见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

如果它帮你省掉了每天好几次登出登入，点个 ⭐ 能让更多人找到它。

</details>
