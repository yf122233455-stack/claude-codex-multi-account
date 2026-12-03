import SwiftUI
import ProfilesCore
import ProfilesUI

/// The registry of golden-PNG cases. Each Phase-2 task appends its view's cases
/// here. Kept separate from the harness so view tasks touch only this list.
@MainActor
enum SnapshotCases {
    static func all() -> [SnapshotCase] {
        var cases: [SnapshotCase] = []

        // Task 3 — BadgeDisc + StatusDot
        cases.append(SnapshotCase("badge-business", size: CGSize(width: 60, height: 60)) {
            BadgeDisc(name: "Business", colorHex: "#3B7DD8", slug: "business", size: 34)
        })
        cases.append(SnapshotCase("badge-default-lock", size: CGSize(width: 60, height: 60)) {
            BadgeDisc(name: "Claude (default)", colorHex: "#6E6A62", slug: "", size: 34, isDefault: true)
        })
        cases.append(SnapshotCase("dot-running", size: CGSize(width: 40, height: 40)) {
            StatusDot(running: true, size: 8)
        })
        cases.append(SnapshotCase("dot-stopped", size: CGSize(width: 40, height: 40)) {
            StatusDot(running: false, size: 8)
        })

        // Task 4 — Sparkline (Swift Charts)
        cases.append(SnapshotCase("spark-cpu", size: CGSize(width: 140, height: 44)) {
            Sparkline(values: Fixtures.cpuSeries, tint: Theme.cpuLine)
                .padding(.horizontal, 6)
        })
        cases.append(SnapshotCase("spark-mem", size: CGSize(width: 140, height: 44)) {
            Sparkline(values: Fixtures.memSeries, tint: Theme.memLine)
                .padding(.horizontal, 6)
        })
        cases.append(SnapshotCase("spark-ghost", size: CGSize(width: 140, height: 44)) {
            Sparkline.ghosted(Fixtures.cpuSeries)
                .padding(.horizontal, 6)
        })

        // Task 5 — running ProfileCard: a calm card (gray gauge, no accent border) +
        // an actively-leaking card (amber gauge "N leaked ↑ climbing" + amber border).
        cases.append(SnapshotCase("card-running-business", size: CGSize(width: 340, height: 300)) {
            ProfileCardView(stat: Fixtures.business, cpu: Fixtures.cpuSeries,
                            mem: Fixtures.memSeries, state: .calm, selected: false)
                .padding(Theme.Space.lg)
        })
        cases.append(SnapshotCase("card-running-research-leaking", size: CGSize(width: 340, height: 300)) {
            // Unselected so the amber leak border shows (the coral selection ring would
            // otherwise mask it — that path is covered by window-full).
            ProfileCardView(stat: Fixtures.research, cpu: Fixtures.cpuSeriesHot,
                            mem: Fixtures.memSeriesHot, state: .leaking, selected: false)
                .padding(Theme.Space.lg)
        })

        // Task 6 — stopped + default ProfileCard variants
        cases.append(SnapshotCase("card-stopped-clientx", size: CGSize(width: 340, height: 250)) {
            ProfileCardView(stat: Fixtures.clientX, cpu: Fixtures.cpuSeries,
                            mem: Fixtures.memSeries, state: .calm, selected: false)
                .padding(Theme.Space.lg)
        })
        cases.append(SnapshotCase("card-default", size: CGSize(width: 340, height: 280)) {
            ProfileCardView(stat: Fixtures.defaultInstance, cpu: Fixtures.cpuSeries,
                            mem: Fixtures.memSeries, state: .calm, selected: false)
                .padding(Theme.Space.lg)
        })
        // The default card while leaking: the INFORMATIONAL amber "⚠ N leaked" line
        // (read-only — NO restart/clean/Details CTA, restricted-default contract intact)
        // replaces the calm "protected · N handles" note. The maintainer's core ask.
        cases.append(SnapshotCase("card-default-leaking", size: CGSize(width: 340, height: 280)) {
            ProfileCardView(stat: Fixtures.defaultLeaking, cpu: Fixtures.cpuSeries,
                            mem: Fixtures.memSeries, state: .leaking, selected: false)
                .padding(Theme.Space.lg)
        })
        // The quit default: stopped status line + protected note + an Open / Remote
        // row (the relaunch affordance the bug suppressed). Restricted-default
        // contract holds — no metrics, no Details, no clean tiers.
        cases.append(SnapshotCase("card-default-stopped", size: CGSize(width: 340, height: 200)) {
            ProfileCardView(stat: Fixtures.defaultStopped, cpu: Fixtures.cpuSeries,
                            mem: Fixtures.memSeries, state: .calm, selected: false)
                .padding(Theme.Space.lg)
        })

        // Task 7 — KPI instrument strip
        cases.append(SnapshotCase("kpi-strip", size: CGSize(width: 1080, height: 110)) {
            KPIStripView(profiles: Fixtures.all)
                .padding(Theme.Space.lg)
        })

        // Sign-in banner (v0.8) — the strip shown while other instances are closed
        // for a sign-in. Replaces the retired sidebar case.
        cases.append(SnapshotCase("signin-banner", size: CGSize(width: 820, height: 80)) {
            SignInBanner(targetName: "Business", closedCount: 2)
                .padding(Theme.Space.lg)
        })

        // Task 9 — full window (KPI strip + card grid; tile-first, no sidebar), looser tolerance.
        let cards: [CardModel] = [
            CardModel(stat: Fixtures.defaultInstance, cpu: Fixtures.cpuSeries,
                      mem: Fixtures.memSeries, state: .calm),
            CardModel(stat: Fixtures.business, cpu: Fixtures.cpuSeries,
                      mem: Fixtures.memSeries, state: .calm),
            CardModel(stat: Fixtures.research, cpu: Fixtures.cpuSeriesHot,
                      mem: Fixtures.memSeriesHot, state: .leaking),
            CardModel(stat: Fixtures.clientX, cpu: Fixtures.cpuSeries,
                      mem: Fixtures.memSeries, state: .calm),
        ]
        cases.append(SnapshotCase("window-full", size: CGSize(width: 1080, height: 860), tolerance: 0.01) {
            DashboardContent(profiles: Fixtures.all, cards: cards, selection: "research", scrolls: false)
                .frame(width: 1080, height: 860)
        })
        // Codex — stock install running (with live metrics), two named logins.
        let seen = Date(timeIntervalSince1970: 1_781_000_000)
        func usage(_ five: Double, _ week: Double) -> CodexUsage {
            CodexUsage(primary: .init(usedPercent: five, windowMinutes: 300, resetsAt: seen.addingTimeInterval(2 * 3600 + 25 * 60)),
                       secondary: .init(usedPercent: week, windowMinutes: 10080, resetsAt: seen.addingTimeInterval(3 * 86400)),
                       plan: "plus", observedAt: seen)
        }
        let codexStats = [
            CodexStat(id: CodexStat.stockID, name: "Current Codex installation", running: true,
                      cpu: 31.5, mem: 860, procs: 9, opens: 41, last: "2026-06-21", usage: usage(12, 76),
                      cli: CLIUsage(sessions: 1, cpu: 4.2, memMB: 236)),
            CodexStat(id: "A", name: "Work", running: false, opens: 17, last: "2026-06-20", shared: false,
                      usage: usage(3, 94)),
            CodexStat(id: "B", name: "Personal", running: false, opens: 3, last: "2026-06-11"),
        ]
        let codexModel = CodexSectionModel(stats: codexStats,
                                           cpu: [CodexStat.stockID: Fixtures.cpuSeries.map { $0 * 0.7 }],
                                           mem: [CodexStat.stockID: Fixtures.memSeries.map { $0 * 0.4 }],
                                           cli: ["A": CLISession(usage: CLIUsage(sessions: 2, cpu: 9.8, memMB: 342),
                                                                 cpu: Fixtures.cpuSeries.map { $0 * 0.3 },
                                                                 mem: Fixtures.memSeries.map { $0 * 0.25 })])
        cases.append(SnapshotCase("codex-section", size: CGSize(width: 1080, height: 440)) {
            CodexSection(model: codexModel)
                .padding(Theme.Space.xxl)
        })
        cases.append(SnapshotCase("codex-section-error", size: CGSize(width: 1080, height: 470), scheme: .dark) {
            CodexSection(model: CodexSectionModel(stats: codexModel.stats, cpu: codexModel.cpu, mem: codexModel.mem,
                                                  error: "Close extra Codex windows before switching accounts."))
                .padding(Theme.Space.xxl)
        })
        cases.append(SnapshotCase("codex-detail", size: CGSize(width: 760, height: 640), tolerance: 0.015) {
            CodexDetailView(stat: codexStats[0], cpu: codexModel.cpu[CodexStat.stockID]!,
                            mem: codexModel.mem[CodexStat.stockID]!, otherRunning: false)
        })
        cases.append(SnapshotCase("codex-detail-stopped-dark", size: CGSize(width: 760, height: 520), tolerance: 0.015, scheme: .dark) {
            CodexDetailView(stat: codexStats[1], cpu: [], mem: [], otherRunning: true)
        })
        cases.append(SnapshotCase("compact-rows", size: CGSize(width: 760, height: 260)) {
            VStack(spacing: Theme.Space.lg) {
                CompactList([Fixtures.clientX, Fixtures.defaultStopped]) { ClaudeCompactRow(stat: $0) }
                CompactList(Array(codexStats.dropFirst())) { CodexCompactRow(stat: $0, otherRunning: true) }
            }
            .padding(Theme.Space.xl)
        })
        cases.append(SnapshotCase("fleet-bar-leaking", size: CGSize(width: 1080, height: 100)) {
            KPIStripView(profiles: Fixtures.all, codex: codexStats, leaking: ["Research"])
                .padding(Theme.Space.lg)
        })
        cases.append(SnapshotCase("sheet-new-codex", size: CGSize(width: 440, height: 460)) {
            NewCodexAccountSheet(snapshotText: "Client", snapshotShared: false, onCreate: { _, _ in nil }, onCancel: {})
        })
        // The full window shell: quiet sidebar + a page, light and dark.
        func shell(_ page: DashboardPage) -> some View {
            HStack(spacing: 0) {
                SidebarView(page: .constant(page), claudeRunning: 3, codexRunning: 1, claudeAlert: true)
                    .frame(width: 216)
                Rectangle().fill(Theme.hairline).frame(width: 1)
                DashboardContent(profiles: Fixtures.all, cards: cards, scrolls: false,
                                 codex: codexModel, page: page, totalMemoryMB: 16384)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .environment(\.claudeCode, ClaudeCodeActions(projects: [], open: { _, _ in }, chooseFolder: { _ in }))
            .environment(\.claudeUsage, ["default": usage(41, 63), "research": usage(93, 88), "business": usage(8, 22)])
            .environment(\.claudeCLI, ["research": CLISession(usage: CLIUsage(sessions: 2, cpu: 6.4, memMB: 412),
                                                             cpu: Fixtures.cpuSeries.map { $0 * 0.2 },
                                                             mem: Fixtures.memSeries.map { $0 * 0.3 })])
        }
        cases.append(SnapshotCase("shell-overview", size: CGSize(width: 1200, height: 1640), tolerance: 0.01) { shell(.overview) })
        cases.append(SnapshotCase("shell-overview-dark", size: CGSize(width: 1200, height: 1640), tolerance: 0.01, scheme: .dark) { shell(.overview) })
        cases.append(SnapshotCase("shell-claude-dark", size: CGSize(width: 1200, height: 1240), tolerance: 0.01, scheme: .dark) { shell(.claude) })
        cases.append(SnapshotCase("page-claude-only-default", size: CGSize(width: 980, height: 620), tolerance: 0.01) {
            DashboardContent(profiles: Fixtures.all.filter(\.isDefault), cards: cards.filter { $0.stat.isDefault }, scrolls: false,
                             codex: codexModel, page: .claude)
                .environment(\.claudeCode, ClaudeCodeActions(projects: [], open: { _, _ in }, chooseFolder: { _ in }))
                .frame(width: 980, height: 620)
        })
        cases.append(SnapshotCase("page-claude-usage", size: CGSize(width: 1080, height: 1500), tolerance: 0.01) {
            DashboardContent(profiles: Fixtures.all, cards: cards, scrolls: false, codex: codexModel, page: .claude)
                .environment(\.claudeCode, ClaudeCodeActions(projects: [], open: { _, _ in }, chooseFolder: { _ in },
                                                              isShared: { $0 != "business" }))
                .environment(\.claudeUsage, ["default": usage(41, 63), "research": usage(93, 88), "business": usage(8, 22)])
                .environment(\.claudeCLI, ["research": CLISession(usage: CLIUsage(sessions: 2, cpu: 6.4, memMB: 412),
                                                                 cpu: Fixtures.cpuSeries.map { $0 * 0.2 },
                                                                 mem: Fixtures.memSeries.map { $0 * 0.3 }),
                                            "clientx": CLISession(usage: CLIUsage(sessions: 1, cpu: 1.2, memMB: 188),
                                                                  cpu: Fixtures.cpuSeries.map { $0 * 0.05 },
                                                                  mem: Fixtures.memSeries.map { $0 * 0.15 })])
                .frame(width: 1080, height: 1500, alignment: .top)
        })
        cases.append(SnapshotCase("shell-codex", size: CGSize(width: 1200, height: 860), tolerance: 0.01) { shell(.codex) })
        // The cool palette.
        cases.append(SnapshotCase("shell-overview-cool-dark", size: CGSize(width: 1200, height: 1640), tolerance: 0.01,
                                  scheme: .dark, palette: .aurora) { shell(.overview) })
        cases.append(SnapshotCase("shell-overview-cool", size: CGSize(width: 1200, height: 1640), tolerance: 0.01,
                                  palette: .aurora) { shell(.overview) })
        cases.append(SnapshotCase("shell-claude-cool-dark", size: CGSize(width: 1200, height: 1240), tolerance: 0.01,
                                  scheme: .dark, palette: .aurora) { shell(.claude) })
        cases.append(SnapshotCase("window-full-codex", size: CGSize(width: 1180, height: 940), tolerance: 0.01) {
            DashboardContent(profiles: Fixtures.all, cards: cards, selection: nil, scrolls: false,
                             codex: codexModel, page: .codex)
                .frame(width: 1180, height: 940)
        })
        cases.append(SnapshotCase("window-full-codex-dark", size: CGSize(width: 1180, height: 940), tolerance: 0.01, scheme: .dark) {
            DashboardContent(profiles: Fixtures.all, cards: cards, selection: nil, scrolls: false,
                             codex: codexModel, page: .codex)
                .frame(width: 1180, height: 940)
        })
        // Responsive: a narrow window — KPI tiles wrap, cards go single-column.
        cases.append(SnapshotCase("window-narrow", size: CGSize(width: 640, height: 1900), tolerance: 0.01) {
            DashboardContent(profiles: Fixtures.all, cards: cards, selection: nil, scrolls: false,
                             codex: codexModel, page: .overview, totalMemoryMB: 16384)
                .frame(width: 640, height: 1900)
        })
        cases.append(SnapshotCase("list-view-codex", size: CGSize(width: 760, height: 420), tolerance: 0.01) {
            ProfileListView(profiles: Fixtures.all, selection: .constant("codex:stock"), codex: codexStats)
        })
        cases.append(SnapshotCase("window-full-dark", size: CGSize(width: 1080, height: 860), tolerance: 0.01, scheme: .dark) {
            DashboardContent(profiles: Fixtures.all, cards: cards, selection: "research", scrolls: false)
                .frame(width: 1080, height: 860)
        })

        // Reicon glyph gallery — every icon the app vendors, so a bad path parse or
        // a regenerated glyph table shows up as a diff.
        cases.append(SnapshotCase("icons-all", size: CGSize(width: 520, height: 260)) {
            let columns = Array(repeating: GridItem(.fixed(56), spacing: 8), count: 8)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(RIcon.allCases, id: \.self) { icon in
                    VStack(spacing: 3) {
                        Icon(icon, size: 20).foregroundStyle(Theme.text)
                        Text(icon.rawValue).font(.system(size: 8)).foregroundStyle(Theme.text2).lineLimit(1)
                    }
                }
            }
            .padding(Theme.Space.lg)
        })

        // ── Phase 3: Inspector drill-down ──────────────────────────────────────

        // Task 3 — inspector header (the identity row over the body's eyebrow).
        // Uses the default instance with no terminals so only the header + the
        // "No terminals open" line render — a clean, header-focused proof.
        cases.append(SnapshotCase("inspector-header", size: CGSize(width: 340, height: 130)) {
            InspectorView(stat: Fixtures.defaultInstance, terminals: [], state: .calm, onAction: { _ in })
        })

        // Task 4 — terminals table (3 rows, the middle one armed → "Confirm")
        cases.append(SnapshotCase("inspector-terminals", size: CGSize(width: 340, height: 180)) {
            TerminalsTable(terminals: Fixtures.terminals, snapshotArmedDev: "/dev/ttys007") { _ in }
                .padding(Theme.Space.lg)
        })

        // Task 5 — leak-restart block (amber, leaking) — resting + armed
        cases.append(SnapshotCase("inspector-leakblock-leaking", size: CGSize(width: 340, height: 180)) {
            LeakBlock(stat: Fixtures.research, state: .leaking) { }
                .padding(Theme.Space.lg)
        })
        cases.append(SnapshotCase("inspector-leakblock-armed", size: CGSize(width: 340, height: 220)) {
            LeakBlock(stat: Fixtures.research, state: .leaking, snapshotArmed: true) { }
                .padding(Theme.Space.lg)
        })

        // Task 6 — clean tiers (stopped fixture: 920 MB on disk)
        cases.append(SnapshotCase("inspector-cleantiers", size: CGSize(width: 340, height: 220)) {
            CleanTiers(disk: Fixtures.clientX.disk) { _ in }
                .padding(Theme.Space.lg)
        })

        // Task 7 — badge picker (clientX is pink → index 4 ringed) + armed remove
        cases.append(SnapshotCase("inspector-badgepicker", size: CGSize(width: 340, height: 90)) {
            BadgePicker(currentHex: Fixtures.clientX.color, slug: Fixtures.clientX.slug) { _ in }
                .padding(Theme.Space.lg)
        })
        cases.append(SnapshotCase("inspector-remove-armed", size: CGSize(width: 340, height: 200)) {
            RemoveProfile(name: Fixtures.clientX.name, snapshotExpanded: true) { }
                .padding(Theme.Space.lg)
        })

        // Task 8 — assembled inspector bodies by state (looser tolerance: tall composites)
        cases.append(SnapshotCase("inspector-running-full", size: CGSize(width: 360, height: 540), tolerance: 0.015) {
            // Leaking, so the terminals table + the amber leak-restart block both show
            // (the block only renders on an active leak now).
            InspectorView(stat: Fixtures.business, terminals: Fixtures.terminals,
                          state: .leaking) { _ in }
        })
        cases.append(SnapshotCase("inspector-stopped-full", size: CGSize(width: 360, height: 480), tolerance: 0.015) {
            InspectorView(stat: Fixtures.clientX, terminals: [], state: .calm) { _ in }
        })
        cases.append(SnapshotCase("inspector-default", size: CGSize(width: 360, height: 320), tolerance: 0.015) {
            // Restricted default: terminals ONLY — structurally no clean/badge/remove.
            InspectorView(stat: Fixtures.defaultInstance, terminals: Fixtures.terminals,
                          state: .calm) { _ in }
        })

        // Task 9 — maximized master-detail page (the `.inspector` replacement). An
        // actively-leaking running profile: header (badge + name + status) over the
        // consolidated action bar (Show Window · Remote · Throttle CPU · Restart · ⋯
        // overflow glyph) over the three hero trend charts (CPU coral / MEMORY teal /
        // HANDLE POOL amber with a dashed ceiling rule + a "▲ leaking — restart frees
        // them" verdict) and the stat strip (procs · terminals · disk · opened · last ·
        // remote) over the shared `InstanceSections` (terminals + amber leak block —
        // Throttle moved up to the action bar). Looser tolerance: tall composite.
        // snapshotMode renders the bare VStack (no ScrollView) and the overflow glyph.
        cases.append(SnapshotCase("profile-detail-claude-code", size: CGSize(width: 720, height: 1180), tolerance: 0.015) {
            ProfileDetailView(
                stat: Fixtures.business, cpu: Fixtures.cpuSeriesHot, mem: Fixtures.memSeriesHot,
                ptmx: Fixtures.ptmxSeriesHot, state: .calm, terminals: [],
                onAction: { _ in })
                .environment(\.claudeCode, ClaudeCodeActions(projects: [], open: { _, _ in }, chooseFolder: { _ in },
                                                              isShared: { _ in false }))
        })
        cases.append(SnapshotCase("profile-detail", size: CGSize(width: 720, height: 820), tolerance: 0.015) {
            ProfileDetailView(
                stat: Fixtures.research, cpu: Fixtures.cpuSeriesHot, mem: Fixtures.memSeriesHot,
                ptmx: Fixtures.ptmxSeriesHot,
                state: .leaking, terminals: Fixtures.terminals,
                onAction: { _ in })
        })
        cases.append(SnapshotCase("profile-detail-dark", size: CGSize(width: 720, height: 820), tolerance: 0.015, scheme: .dark) {
            ProfileDetailView(
                stat: Fixtures.research, cpu: Fixtures.cpuSeriesHot, mem: Fixtures.memSeriesHot,
                ptmx: Fixtures.ptmxSeriesHot,
                state: .leaking, terminals: Fixtures.terminals,
                onAction: { _ in })
        })

        // ── Phase 4: Sheets ────────────────────────────────────────────────────

        // Task 2 — New Profile sheet with a fixed typed name. "Marketing" → cksum
        // % 6 == 2 → amber badge with M (the live preview the user sees as they type).
        cases.append(SnapshotCase("sheet-newprofile", size: CGSize(width: 440, height: 520)) {
            NewProfileSheet(snapshotText: "Marketing", onCreate: { _, _ in }, onCancel: {})
        })

        // Task 3 — Settings sheet. A fixture config with each rule on a non-Off
        // option (1 GB / 1 hour / 250) so the stand-in pills read distinctly; the
        // two footgun rules show their amber ⚠ notes.
        cases.append(SnapshotCase("sheet-settings", size: CGSize(width: 480, height: 720)) {
            SettingsSheet(
                config: ProfileConfig(autoCleanThresholdMB: 1024, autoCloseIdleMin: 60, autoRestartLeakAt: 250),
                routing: true,
                sharedMemory: true,
                onChange: { _, _ in }, onClose: {})
        })
        cases.append(SnapshotCase("sheet-settings-dark", size: CGSize(width: 480, height: 720), scheme: .dark) {
            SettingsSheet(
                config: ProfileConfig(autoCleanThresholdMB: 1024, autoCloseIdleMin: 60, autoRestartLeakAt: 250),
                routing: true,
                sharedMemory: true,
                onChange: { _, _ in }, onClose: {})
        })

        // Task 4 — Cleanup sheet, resting + Emergency armed (the 2-step confirm state).
        cases.append(SnapshotCase("sheet-cleanup", size: CGSize(width: 460, height: 400)) {
            CleanupSheet(onAction: { _ in }, onClose: {})
        })
        cases.append(SnapshotCase("sheet-cleanup-armed", size: CGSize(width: 460, height: 400)) {
            CleanupSheet(snapshotEmergencyArmed: true, onAction: { _ in }, onClose: {})
        })

        // Task 6 — Remote sheet. Fixed RemoteInfo (live session + a fixed Tailscale
        // IP) so the QR of the local attach command renders deterministically; steps
        // expanded so the golden covers the setup list too.
        cases.append(SnapshotCase("sheet-remote", size: CGSize(width: 500, height: 560)) {
            RemoteSheet(
                name: "Business",
                info: RemoteInfo(slug: "business", session: "claude-business", user: "alex",
                                 host: "studio.local", tailscaleIp: "100.92.18.4", alreadyRunning: true),
                snapshotStepsExpanded: true,
                onCopy: { _ in }, onClose: {})
        })

        // ── Phase 5: Menu-bar switcher, List view, States ──────────────────────

        // Task 3 — menu-bar switcher content (stand-in: native menu items render
        // empty headless). Alive-first rows + New Profile / Quit footer.
        cases.append(SnapshotCase("menu-content", size: CGSize(width: 240, height: 220)) {
            MenuContentSnapshot(profiles: Fixtures.all)
        })

        // Task 4 — dense List view. The REAL hand-built `ProfileListView` (it renders
        // headlessly now — no native `Table`), so the golden verifies what ships.
        // "research" selected so the coral selection wash shows.
        cases.append(SnapshotCase("list-view", size: CGSize(width: 760, height: 300), tolerance: 0.01) {
            ProfileListView(profiles: Fixtures.all, selection: .constant("research"))
        })

        // Task 5 — empty + loading states (shimmer frozen in snapshotMode).
        cases.append(SnapshotCase("state-empty", size: CGSize(width: 560, height: 400)) {
            EmptyStateView()
        })
        cases.append(SnapshotCase("state-loading", size: CGSize(width: 760, height: 420), tolerance: 0.01) {
            LoadingSkeletonView()
        })

        return cases
    }
}
