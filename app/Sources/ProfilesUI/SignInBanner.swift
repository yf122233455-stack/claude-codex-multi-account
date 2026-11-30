// Copyright 2026 jyito — Licensed under the Apache License, Version 2.0.
// See LICENSE and NOTICE in the repository root.
import SwiftUI
import ProfilesCore

/// The strip above the grid while a sign-in has closed other instances: names the
/// target, says how many were closed, and offers Restore / Dismiss. Pure view; the
/// scene wires the buttons to `StatsStore.restoreSignIn` / `dismissSignIn`.
public struct SignInBanner: View {
    let targetName: String?
    let closedCount: Int
    let onRestore: () -> Void
    let onDismiss: () -> Void

    public init(targetName: String?, closedCount: Int,
                onRestore: @escaping () -> Void = {},
                onDismiss: @escaping () -> Void = {}) {
        self.targetName = targetName
        self.closedCount = closedCount
        self.onRestore = onRestore
        self.onDismiss = onDismiss
    }

    private var headline: String {
        if let targetName { return L10n.format("Signing in to %@", targetName) }
        return L10n.text("A sign-in is in progress")
    }

    private var detail: String {
        if closedCount == 1 {
            return L10n.text("One other Claude is closed so the login lands here. Restore reopens it, still signed in.")
        }
        return L10n.format("%lld other Claudes are closed so the login lands here. Restore reopens them, still signed in.", closedCount)
    }

    public var body: some View {
        HStack(spacing: Theme.Space.md) {
            Icon(.signIn, size: 17)
                .foregroundStyle(Theme.amber)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.amber.opacity(0.15)))
            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.text2)
            }
            Spacer(minLength: Theme.Space.md)
            Button(L10n.text("Dismiss"), action: onDismiss)
                .buttonStyle(PillButtonStyle(.neutral))
                .accessibilityIdentifier("signin-banner-dismiss")
            Button(L10n.text("Restore"), action: onRestore)
                .buttonStyle(PillButtonStyle(.prominentCoral))
                .accessibilityIdentifier("signin-banner-restore")
        }
        .padding(Theme.Space.md)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.amber.opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(Theme.amber.opacity(0.3), lineWidth: 1)
        )
        .accessibilityIdentifier("signin-banner")
    }
}
