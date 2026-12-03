# 切换账号与共享说明 / Switching accounts & what's shared

**简体中文** · [English](#english)

这份说明回答两个问题：

1. 在 Cursor（或任何终端）里，怎么让 Claude Code / Codex CLI 用指定账号运行，额度用完时怎么换账号。
2. 桌面端和命令行之间、不同账号之间，哪些内容是共享的，哪些是各自独立的。

---

## 一、在 Cursor 终端里切换账号

### 原理

命令行工具用哪个账号，只看一个环境变量指向哪个文件夹：

| 工具 | 环境变量 | 每个账号的文件夹 |
|---|---|---|
| Claude Code | `CLAUDE_CONFIG_DIR` | `~/.claude-code-instances/<账号 slug>`（默认账号是 `default`） |
| Codex CLI | `CODEX_HOME`（共享账号还需 `CODEX_SQLITE_HOME`） | `~/Library/Application Support/Claude Profiles/Codex/<账号 ID>/codex`；原有账号是 `~/.codex` |

账号 slug 是账号名的小写字母和数字，例如 "Work" 对应 `work`。

### 方法一：复制终端命令（最省事）

1. 在应用里，点账号卡片或详情页上的**终端按钮**。
2. 菜单最上面选 **「复制终端命令」**。
3. 到 Cursor 的终端里 `cd` 到项目文件夹，粘贴回车。

复制出来的是一整行命令，路径都已加好引号，例如：

```bash
CLAUDE_CONFIG_DIR='/Users/you/.claude-code-instances/work' claude
```

```bash
CODEX_HOME='/Users/you/Library/Application Support/Claude Profiles/Codex/<ID>/codex' CODEX_SQLITE_HOME='/Users/you/.codex' codex
```

想接着上一段对话：Claude 在末尾加 ` -c`（或 ` --resume` 挑一段），Codex 在末尾加 ` resume --last`。

### 方法二：设成别名，以后一个词切换（推荐）

常用的账号设成别名后，在任何终端里输入一个词就能用对应账号启动，不用每次复制命令。

**1. 打开 `~/.zshrc`**（macOS 默认的 shell 配置文件）：

```bash
open -e ~/.zshrc
```

**2. 在文件末尾加上，每个账号一行**（把 `default`、`work` 换成你自己的账号 slug）：

```bash
# Claude Code：每个 Claude 账号一个别名
alias claude-default='CLAUDE_CONFIG_DIR=$HOME/.claude-code-instances/default claude'
alias claude-work='CLAUDE_CONFIG_DIR=$HOME/.claude-code-instances/work claude'

# Codex CLI：共享账号要带上 CODEX_SQLITE_HOME；独立账号只要 CODEX_HOME
alias codex-b='CODEX_HOME="$HOME/Library/Application Support/Claude Profiles/Codex/<账号 ID>/codex" CODEX_SQLITE_HOME="$HOME/.codex" codex'
```

Codex 账号的完整路径不好记：用「复制终端命令」复制一次，把 `codex` 前面的部分照抄进别名即可。

**3. 让配置生效**：保存后开一个新终端，或在当前终端运行：

```bash
source ~/.zshrc
```

**4. 以后这样用**（先 `cd` 到项目文件夹）：

```bash
claude-work          # 用 work 账号开一个新对话
claude-work -c       # 用 work 账号接着这个文件夹里最近的对话
claude-default -c    # 额度用完了，换默认账号接着干
codex-b resume --last
```

Claude 账号也可以用项目自带的命令行工具自动添加别名（它会写进 `~/.zshrc`）：

```bash
bash cli/claude-profiles.sh code-alias Work
```

### 额度用完时换账号

1. 看应用的**概览页 → 额度**卡片，右上角的「建议下一个用」就是剩余额度最多的账号。
2. 在当前终端退出 `claude`（或 `codex`），用下一个账号接着上一段对话：

```bash
claude-default -c
```

共享模式下所有账号看到同一份对话记录，换账号后上下文都还在。

### 注意

- **每个账号第一次要登录一次**：Claude Code 里输入 `/login`，用这个账号的 Claude 订阅登录；Codex 按提示登录。之后一直保持登录。Claude Code 里可以用 `/status` 看当前是哪个账号。
- 直接运行不带变量的 `claude` / `codex`，用的是你自己的 `~/.claude` / `~/.codex`，不属于应用里的任何额外账号，面板上不会显示它的命令行状态和 Claude 额度。
- 以上只针对 Cursor 里的**终端**。Cursor 的 Claude Code 插件面板不读这些变量。
- 重启后第一个任务额度消耗偏高，通常是提示缓存失效、要为整段上下文重新付费。长对话结束前用 `/compact` 压缩，新任务尽量开新对话（`/clear`），能明显减少消耗。

---

## 二、哪些是共享的，哪些是独立的

### Claude

| 内容 | 桌面端（每个账号） | Claude Code 命令行（每个账号） |
|---|---|---|
| 登录 | 各自独立 | 各自独立（`/login`） |
| 聊天 / 对话记录 | 存在 Anthropic 服务器上，**跟着账号走**，不同账号互相看不到 | **默认共享**：所有账号读写同一份 `~/.claude` 的对话记录（`projects/`、`history.jsonl`），`claude -c` / `--resume` 能接上任何账号的对话；可在账号详情页改为「独立」 |
| Projects、自定义指令、连接器 | 账号级，在服务器上，跟着账号走 | — |
| MCP 服务、偏好设置 | 每个账号一份，新账号需要重新配置 | 每个账号一份配置文件夹 |
| 共享记忆（可选） | 在「设置 → 共享记忆」打开后，**所有额外账号**读写同一份笔记 | — |
| 额度（5 小时 / 每周） | 和同账号的 Claude Code **共用一份额度** | 由状态栏记录，显示在卡片和概览页 |

要点：

- **桌面端和命令行之间不会自动同步对话**：桌面端的聊天在服务器上，Claude Code 的对话在本机文件里，两边是不同的记录。
- 想在**桌面端的不同账号之间**传递上下文：打开共享记忆，在 A 账号说「记住……」，在 B 账号说「查一下共享记忆」。
- 想让**桌面端和命令行**都知道同一份项目背景：把它写进项目文件夹里的 `CLAUDE.md`，Claude Code 每次都会读；桌面端可以把这个文件加进对话或 Project。
- 默认 Claude 账号的桌面端数据目录不会被本应用读写；共享记忆和改名对默认账号不可用。

### Codex

每个额外的 Codex 账号在新建时选择**共享**或**独立**，之后可在详情页切换：

| 内容 | 共享账号 | 独立账号 |
|---|---|---|
| 登录 | 各自独立 | 各自独立 |
| 对话、项目列表 | 与原有 Codex（`~/.codex`）**同一份** | 自己的一份 |
| `AGENTS.md`、技能、规则、记忆 | 自动链接原有 Codex 的 | 自己的一份 |
| `config.toml`、`auth.json` | **从不链接**（含凭证） | 自己的一份 |
| 能否同时运行 | 同一时间只运行一个共享账号，打开另一个会自动切换 | 可以和其他账号同时运行 |
| 额度 | 各自的，显示在卡片和概览页 | 各自的 |

Codex 的桌面端和 CLI 用的是同一个 `CODEX_HOME`，所以**同一个账号的桌面端和 CLI 看到同一份对话**。共享账号之间也能看到彼此的对话。

---

<a id="english"></a>

## English

This guide answers two questions: how to run Claude Code / Codex CLI as a given account in Cursor's terminal (and switch when a quota runs out), and what is shared between the desktop apps, the command line and different accounts.

### Switching accounts in Cursor's terminal

A CLI uses whichever account its environment variable points to:

| Tool | Variable | Per-account folder |
|---|---|---|
| Claude Code | `CLAUDE_CONFIG_DIR` | `~/.claude-code-instances/<slug>` (`default` for the default account) |
| Codex CLI | `CODEX_HOME` (+ `CODEX_SQLITE_HOME` for shared accounts) | `~/Library/Application Support/Claude Profiles/Codex/<id>/codex`; the original account is `~/.codex` |

**Easiest: Copy Terminal Command.** Click an account's terminal button and choose **Copy Terminal Command** at the top of the menu. Then paste the line into Cursor's terminal inside your project folder. Add ` -c` (Claude) or ` resume --last` (Codex) to continue the last conversation.

**Recommended: aliases, so one word switches account.** Add one line per account to `~/.zshrc`:

```bash
alias claude-default='CLAUDE_CONFIG_DIR=$HOME/.claude-code-instances/default claude'
alias claude-work='CLAUDE_CONFIG_DIR=$HOME/.claude-code-instances/work claude'
# Codex: shared accounts also need CODEX_SQLITE_HOME; separate ones only CODEX_HOME
alias codex-b='CODEX_HOME="$HOME/Library/Application Support/Claude Profiles/Codex/<id>/codex" CODEX_SQLITE_HOME="$HOME/.codex" codex'
```

Run `source ~/.zshrc` (or open a new terminal). Then use `claude-work`, `claude-work -c` (continue), `claude-default -c` when the quota runs out, or `codex-b resume --last`. Copy a Codex account's path from "Copy Terminal Command". For Claude accounts, `bash cli/claude-profiles.sh code-alias Work` adds the alias for you.

**When a quota runs out**, check **Overview → Usage limits**: "Use next" names the account with the most headroom. Exit `claude`, then run `claude-<next> -c`. In shared mode every account sees the same conversations, so the context carries over.

Notes:

- Sign in once per account: `/login` in Claude Code with that account's subscription. `/status` shows the current account.
- Plain `claude` / `codex` without the variable uses your own `~/.claude` / `~/.codex`, not an extra account.
- This applies to Cursor's **terminal**; the Claude Code extension panel doesn't read these variables.
- A costly first task after a restart is usually a cold prompt cache. Use `/compact` before ending long sessions, and start new tasks with `/clear`.

### What's shared

**Claude.**

- **Desktop chats** live on Anthropic's servers and follow each account. Other accounts can't see them.
- **Claude Code conversations** are shared by default: every account reads and writes the same `~/.claude` history. You can switch an account to separate on its detail page.
- **The two don't sync with each other.** Use the optional **shared memory** (Settings) to pass notes between desktop accounts. Use a project's `CLAUDE.md` for background that both the desktop app and the CLI should know.
- **Quota.** The desktop app and Claude Code of the same account share one quota.
- **The default Claude's desktop data folder** is never read or written.

**Codex.** Each extra account is **shared** or **separate**.

- **Shared accounts**:
  - use the same chats, projects, `AGENTS.md` and skills as the original `~/.codex`;
  - run one at a time; opening another switches.
- **Separate accounts** keep everything of their own and can run alongside others.
- **`config.toml` and `auth.json` are never linked**, because they hold credentials.
- **Desktop and CLI.** An account's Codex desktop app and CLI use the same `CODEX_HOME`, so they see the same chats.
