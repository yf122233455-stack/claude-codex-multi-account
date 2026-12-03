import SwiftUI
import ProfilesCore

/// One account's command-line sessions (Claude Code or Codex CLI) as a dashboard
/// card: running status + session count, CPU / memory sparklines, the account's
/// usage limits, and a terminal action. It sits in the same grid as the desktop
/// cards, so a page reads as "everything running" first, then "not running".
public struct CLICardView<Actions: View>: View {
    let name: String
    let tool: String
    let session: CLISession
    let quota: CodexUsage?
    let actions: Actions

    public init(name: String, tool: String, session: CLISession, quota: CodexUsage? = nil,
                @ViewBuilder actions: () -> Actions) {
        self.name = name
        self.tool = tool
        self.session = session
        self.quota = quota
        self.actions = actions()
    }

    private var usage: CLIUsage { session.usage }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    TagChip(tool)
                }
                HStack(spacing: 6) {
                    StatusDot(running: true, size: 7)
                    Text(usage.sessions > 1 ? L10n.format("Running · %lld sessions", usage.sessions)
                                            : L10n.text("Running · 1 session"))
                        .font(.system(size: 11.5))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text2)
                        .lineLimit(1)
                }
            }
            HStack(alignment: .top, spacing: Theme.Space.sm) {
                MetricWell(icon: .cpu, label: "CPU", value: formatCPU(usage.cpu),
                           series: session.cpu.isEmpty ? [usage.cpu] : session.cpu, tint: Theme.cpuLine)
                MetricWell(icon: .memory, label: L10n.text("Memory"), value: formatMemoryMB(usage.memMB),
                           series: session.mem.isEmpty ? [usage.memMB] : session.mem, tint: Theme.memLine)
            }
            if let quota { CodexUsageView(usage: quota, compact: true, emptyText: nil) }
            Spacer(minLength: 0)
            CardFooter {
                actions
                Spacer(minLength: 0)
            }
        }
        .cardChrome(fillsHeight: true)
        .accessibilityIdentifier("cli-card")
    }
}
