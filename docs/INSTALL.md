# 安装 / Install — Claude & Codex Multi-Account

## 简体中文

1. 从 [Releases](https://github.com/yf122233455-stack/claude-codex-multi-account/releases/latest) 下载 `Claude-Codex-Multi-Account-*.dmg`。
2. 打开 DMG，把 **Claude & Codex Multi-Account.app** 拖进「应用程序」文件夹。
3. **第一次打开**：这个应用没有经过 Apple 公证（需要付费开发者账号），所以 macOS 会提示「无法验证开发者」。选一种方法放行，只需一次：
   - **方法 A（推荐）**：双击打开，看到提示后点「完成」。然后打开「系统设置 → 隐私与安全性」，在页面下方点「仍要打开」，再确认一次。
   - **方法 B（终端）**：
     ```bash
     xattr -dr com.apple.quarantine "/Applications/Claude & Codex Multi-Account.app"
     ```
     然后正常双击打开。
4. 支持 macOS 14 及以上，Apple 芯片和 Intel Mac 都能用。

为什么安全：源码全部公开，应用不联网，也不读取任何登录凭证。想自己核对的话可以从源码构建（见 README）。

## English

1. Download `Claude-Codex-Multi-Account-*.dmg` from [Releases](https://github.com/yf122233455-stack/claude-codex-multi-account/releases/latest).
2. Open the DMG and drag **Claude & Codex Multi-Account.app** to Applications.
3. **First launch.** The app isn't notarized by Apple (that needs a paid developer account), so macOS says it can't verify the developer. Allow it once, either way:
   - **Option A (recommended):** double-click the app and click "Done" on the warning. Then open System Settings → Privacy & Security, scroll down, click "Open Anyway", and confirm.
   - **Option B (Terminal):**
     ```bash
     xattr -dr com.apple.quarantine "/Applications/Claude & Codex Multi-Account.app"
     ```
     Then open it normally.
4. Works on macOS 14 or later, on both Apple silicon and Intel Macs.

Why it's safe: the full source is public, the app makes no network connections, and it never reads login credentials. To check for yourself, build from source (see the README).
