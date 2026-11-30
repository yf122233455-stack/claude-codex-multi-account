import SwiftUI
import ProfilesUI

struct CodexAccountsSheet: View {
    let accounts: CodexAccounts
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            SheetHeader(L10n.text("Codex Accounts"), icon: .user,
                        subtitle: L10n.text("Sign in inside ChatGPT the first time you open an account. Switching reopens the desktop app. Your local chats and project folders stay available."),
                        tint: Color(nsColor: .systemIndigo))

            FormGroup(L10n.text("Accounts")) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        accountRow(accounts.existingAccountTitle, nil)
                        ForEach(accounts.accounts) { account in
                            FormDivider()
                            accountRow(account.name, account)
                        }
                    }
                }
                .frame(minHeight: 46, maxHeight: 230)
                .fixedSize(horizontal: false, vertical: true)
                FormDivider()
                HStack(spacing: Theme.Space.sm) {
                    Icon(.add, size: 16)
                        .foregroundStyle(Theme.text2)
                        .frame(width: 26)
                    TextField(L10n.text("Account name"), text: $name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .onSubmit(addAccount)
                        .accessibilityIdentifier("codex-account-name")
                    Button(L10n.text("Add Account"), action: addAccount)
                        .buttonStyle(PillButtonStyle(.neutral, compact: true))
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || accounts.switching)
                }
                .padding(.horizontal, Theme.Space.md)
                .padding(.vertical, 9)
            }

            if accounts.switching {
                ProgressView(L10n.text("Switching Codex account…"))
                    .controlSize(.small)
            }
            if let error = accounts.errorMessage {
                HStack(alignment: .top, spacing: 6) {
                    Icon(.warning, size: 14)
                    Text(error).fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.amber)
            }

            HStack {
                Menu {
                    ForEach(accounts.projectFolders) { project in
                        Button(project.name) {
                            Task { await accounts.openProjectFolder(project.directory) }
                        }
                    }
                    if !accounts.projectFolders.isEmpty { Divider() }
                    Button(L10n.text("Choose Another Folder…")) {
                        Task { await accounts.chooseProjectFolder() }
                    }
                } label: {
                    Text(L10n.text("Open Project Folder"))
                }
                .fixedSize()
                .disabled(accounts.switching)
                .accessibilityIdentifier("codex-open-project-folder")
                Spacer()
                Button(L10n.text("Done")) { dismiss() }
                    .buttonStyle(PillButtonStyle(.prominentCoral))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 480)
        .background(Theme.canvas)
        .onAppear { accounts.refreshProjects() }
    }

    private func accountRow(_ title: String, _ account: CodexAccount?) -> some View {
        HStack(spacing: Theme.Space.sm) {
            Icon(account == nil ? .desktop : .user, size: 15)
                .foregroundStyle(account == nil ? Theme.text2 : Color(nsColor: .systemIndigo))
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.surface2))
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
            Spacer(minLength: Theme.Space.md)
            Button {
                Task { await accounts.open(account) }
            } label: {
                HStack(spacing: 4) {
                    Icon(.play, size: 12)
                    Text(L10n.text("Open"))
                }
            }
            .buttonStyle(PillButtonStyle(.mint, compact: true))
            .disabled(accounts.switching)
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, 8)
    }

    private func addAccount() {
        guard accounts.add(name) else { return }
        name = ""
    }
}
