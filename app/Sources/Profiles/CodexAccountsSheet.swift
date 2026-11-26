import SwiftUI
import ProfilesUI

struct CodexAccountsSheet: View {
    let accounts: CodexAccounts
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            Text(L10n.text("Codex Accounts"))
                .font(.title3.weight(.semibold))

            Text(L10n.text("Sign in inside ChatGPT the first time you open an account. Switching reopens the desktop app. Your local chats and project folders stay available."))
                .font(.callout)
                .foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.sm) {
                    accountRow(accounts.existingAccountTitle, nil)
                    ForEach(accounts.accounts) { account in
                        accountRow(account.name, account)
                    }
                }
                .padding(.trailing, Theme.Space.xs)
            }
            .frame(minHeight: 65, maxHeight: 210)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                TextField(L10n.text("Account name"), text: $name)
                    .onSubmit(addAccount)
                    .accessibilityIdentifier("codex-account-name")
                Button(L10n.text("Add Account"), action: addAccount)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || accounts.switching)
            }

            if accounts.switching {
                ProgressView(L10n.text("Switching Codex account…"))
                    .controlSize(.small)
            }
            if let error = accounts.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(Theme.amber)
            }

            Divider()

            HStack {
                Menu(L10n.text("Open Project Folder")) {
                    ForEach(accounts.projectFolders) { project in
                        Button(project.name) {
                            Task { await accounts.openProjectFolder(project.directory) }
                        }
                    }
                    if !accounts.projectFolders.isEmpty { Divider() }
                    Button(L10n.text("Choose Another Folder…")) {
                        Task { await accounts.chooseProjectFolder() }
                    }
                }
                .disabled(accounts.switching)
                .accessibilityIdentifier("codex-open-project-folder")
                Spacer()
                Button(L10n.text("Done")) { dismiss() }
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 470)
        .background(Theme.surface1)
        .onAppear { accounts.refreshProjects() }
    }

    private func accountRow(_ title: String, _ account: CodexAccount?) -> some View {
        HStack {
            Label(title, systemImage: account == nil ? "desktopcomputer" : "person.crop.circle")
            Spacer(minLength: Theme.Space.md)
            Button(L10n.text("Open")) {
                Task { await accounts.open(account) }
            }
            .disabled(accounts.switching)
        }
        .padding(Theme.Space.md)
        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: Theme.Radius.button))
    }

    private func addAccount() {
        guard accounts.add(name) else { return }
        name = ""
    }
}
