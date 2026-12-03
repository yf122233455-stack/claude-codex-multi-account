<img src="docs/screenshots/app-icon.png" width="96" alt="应用图标">

# Claude & Codex 多账号管理

**简体中文** · [English](README.en.md)

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-D85A30.svg)](LICENSE)
[![Platform: macOS 14+](https://img.shields.io/badge/platform-macOS_14%2B-1A1915.svg)](#系统要求)
[![Swift](https://img.shields.io/badge/SwiftUI-原生-F05138.svg)](app/)
[![Network: none](https://img.shields.io/badge/联网-无-5DCAA5.svg)](#隐私与安全)

**在一台 Mac 上同时运行多个 Claude 和 Codex（ChatGPT）账号：并排打开，一直保持登录，用一个原生面板统一管理。**

个人号和工作号不用再反复登出登入。第二个 Codex 账号可以和第一个同时开。聊天和项目可以共享，也可以完全独立。每个账号的 5 小时额度和每周额度都在一个地方看得到。

![概览：Claude 和 Codex 账号在同一个窗口](docs/screenshots/zh/shell-overview.png)

> **非官方工具。** 这是社区项目，与 Anthropic、OpenAI 无关，也未获其认可。"Claude" 是 Anthropic, PBC 的商标，"Codex"、"ChatGPT" 是 OpenAI 的商标。本应用只是官方桌面应用的启动器，不会修改它们。

## 为什么做这个

Claude 桌面端和 Codex 应用**一次都只能登录一个账号**。手里有个人套餐加工作套餐（或者客户账号）的话，一天要登出登入很多次，还搞不清哪个账号还有额度。这个应用让每个账号都有自己的、一直登录着的实例，想开几个开几个，全部显示在一个面板上。

## 功能

### Claude
- **不限数量的 Claude 桌面账号**：每个账号是 Dock 里的一个独立应用，可以同时运行，一直保持登录。
- **按账号显示额度**：5 小时额度和每周额度的进度条，带重置时间，一眼看出下一个该用哪个账号。
- **每个账号的 Claude Code**：一键用这个账号在终端里运行 `claude`。对话记录（`projects/`、`history.jsonl`）是共享的，在任何账号里 `claude --resume` 都能看到全部对话。
- **共享记忆（可选）**：内置一个本地 MCP 服务，所有 Claude 账号读写同一份笔记。
- **实时监控**：CPU、内存、终端数，以及针对 Claude 桌面端终端句柄泄漏的仪表，一键重启回收。
- **登录路由**：浏览器登录回跳时，可以指定交给哪个账号，而不是由 macOS 随便挑一个窗口。

![带额度显示的 Claude 账号](docs/screenshots/zh/page-claude-usage.png)

### Codex（ChatGPT 桌面端）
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

### 日常
- **平铺**：一键把所有 Claude 窗口、Codex 窗口和终端并排摆好。
- **菜单栏切换器**、快捷键、卡片 / 列表视图。
- **暖色 / 冷色主题**，浅色和深色模式，**简体中文 / English** 界面。
- **清理**：按账号清理可再生成的缓存，绝不删登录信息和聊天。

| 深色模式 | 冷色主题 |
|---|---|
| ![深色模式](docs/screenshots/zh/shell-overview-dark.png) | ![冷色主题](docs/screenshots/zh/shell-overview-cool-dark.png) |

## 切换账号与共享

在 Cursor 等终端里用指定账号运行 Claude Code / Codex CLI（复制终端命令、设别名一键切换、额度用完怎么换），以及桌面端、命令行和不同账号之间哪些内容共享：见 **[切换账号与共享说明](docs/SWITCHING.md)**。

## 原理

- **Claude**：Claude 桌面端是 Electron 应用。用 `--user-data-dir=<文件夹>` 启动时，它会把整个登录会话放在那个文件夹里。每个账号在 `~/.claude-instances/` 下有自己的文件夹，再配一个很小的 `.app` 外壳，启动真正的 Claude.app 并指向这个文件夹。
- **Codex**：每个账号有自己的 `CODEX_HOME`。共享账号把聊天文件夹链接到你平时的 `~/.codex`，独立账号用自己的。
- **额度**只来自官方工具本来就会写的本地文件。Codex 写在自己的会话记录里。Claude 这边，内置的 `ProfilesStatusLine` 会被设为每个账号 Claude Code 的状态栏，由它保存 Claude Code 传过来的额度数字。

## 隐私与安全

- **绝不碰登录凭证。** 不读取密码、令牌、Cookie 或钥匙串，每个应用在自己的文件夹里自己管理登录。
- **不联网，不收集数据。** 本应用不发起任何网络连接。
- **不修改 Claude.app 和 Codex 应用**，它们的代码签名保持完好。
- 你平时的 Claude 数据文件夹不会被动到；删除某个账号的数据需要手动输入确认。

## 系统要求

- macOS 14（Sonoma）或更新版本
- [Claude 桌面端](https://claude.ai/download) 和 / 或 [Codex 应用](https://openai.com/codex/)
- 可选：[Claude Code](https://docs.anthropic.com/en/docs/claude-code) 和 Codex CLI（终端相关功能需要）

## 安装

### 下载安装包（推荐）

**[⬇ 下载最新版 DMG](https://github.com/yf122233455-stack/claude-codex-multi-account/releases/latest)**，打开后把 **Claude & Codex Multi-Account.app** 拖进「应用程序」。支持 Apple 芯片和 Intel Mac。

> 第一次打开时 macOS 会提示「无法验证开发者」，因为应用没有经过 Apple 公证。放行方法：打开「系统设置 → 隐私与安全性」，点「仍要打开」。或者在终端运行：
> ```bash
> xattr -dr com.apple.quarantine "/Applications/Claude & Codex Multi-Account.app"
> ```
> 详见 [安装说明](docs/INSTALL.md)。

### 从源码构建

用免费的 Xcode Command Line Tools 构建，不需要完整的 Xcode：

```bash
git clone https://github.com/yf122233455-stack/claude-codex-multi-account.git
cd claude-codex-multi-account
bash scripts/build.sh
ditto "dist/Claude & Codex Multi-Account.app" "/Applications/Claude & Codex Multi-Account.app"
open "/Applications/Claude & Codex Multi-Account.app"
```

## 开发

```bash
cd app && swift build                       # 构建
cd app && swift run ProfilesCoreTests       # 逻辑测试
cd app && swift run ProfilesSnapshotTests   # 界面截图对比测试
bash tests/run-tests.sh                     # 引擎测试
```

应用是 `app/` 里的一个 SwiftPM 包，界面用 SwiftUI 写成，实时数据来自 bash 引擎 `src/engine.sh`。架构和项目规则见 [CLAUDE.md](CLAUDE.md)。

## 致谢

本项目基于 **[Claude Profiles（作者 jyito）](https://github.com/jyito/Claude-Profiles)**（Apache-2.0）二次开发。原项目实现了 Claude 多实例启动器和监控面板。本仓库在此基础上新增了：

- Codex 账号切换，支持共享 / 独立模式
- Claude 和 Codex 的额度显示
- 每个账号的 Claude Code，对话记录共享
- 共享记忆
- 重新设计的侧边栏界面
- 简体中文界面

详见 [NOTICE](NOTICE)。

## 许可证

[Apache-2.0](LICENSE)。原作 Copyright © 2026 jyito；新增与修改部分 Copyright © 2026 yf122233455-stack。图标来自 [Reicon](https://reicon.dev)（MIT），见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

如果它帮你省掉了每天好几次登出登入，点个 ⭐ 能让更多人找到它。
