import AppKit
import CSwapBarCore
import SwiftUI

/// Settings → Accounts: add, sign in, rename, leave out of auto-switch, remove.
/// Every change is a `cswap` command run on this Mac; CSwap keeps the logins.
struct AccountsPage: View {
    @Bindable var model: AppModel
    @Environment(\.theme) private var theme
    @State private var sheet: AccountSheet?
    @State private var pendingRemoval: Account?

    private var controller: AccountsController { model.accountsController }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsPageHeader(title: "Accounts", subtitle: "Add, sign in, rename and remove the accounts CSwap keeps.")

            if let notice = controller.notice {
                NoticeBanner(notice: notice) { controller.dismissNotice() }
            }

            if controller.capabilities == nil {
                SettingsGroup {
                    SettingsRow("CSwap isn't connected", subtitle: "Connect CSwap in Settings → General to manage accounts here.",
                                symbol: "exclamationmark.triangle", symbolColor: theme.warning) {
                        Button("Open General") { model.settingsPane = .general }
                            .buttonStyle(AccentButtonStyle())
                    }
                }
            } else {
                accountsGroup
                addGroup
            }
        }
        .task(id: model.snapshot?.capturedAt) { await controller.checkLiveLogin() }
        .sheet(item: $sheet) { sheet in
            AccountSheetView(model: model, sheet: sheet) { self.sheet = nil }
                .themed(model.settings)
        }
        .alert(removalTitle, isPresented: removalBinding, presenting: pendingRemoval) { account in
            Button("Remove", role: .destructive) { Task { await controller.remove(account) } }
            Button("Cancel", role: .cancel) {}
        } message: { account in
            Text(removalMessage(account))
        }
    }

    // MARK: Accounts

    private var accountsGroup: some View {
        SettingsGroup("Your accounts", footer: "Changes run cswap on this Mac and are checked against CSwap's list afterwards. Logins stay in CSwap's local store; CSwapBar never keeps them.") {
            if model.accounts.isEmpty {
                SettingsRow("No accounts yet", subtitle: "Sign in to an account below to add it.", symbol: "person.crop.circle.badge.plus") { EmptyView() }
            }
            ForEach(Array(model.accounts.enumerated()), id: \.element.id) { offset, account in
                if offset > 0 { RowDivider() }
                ManagedAccountRow(
                    account: account,
                    presentation: model.presentation(for: account),
                    isBusy: controller.isBusy(account),
                    disabled: controller.isBusy || controller.isSigningIn,
                    canSignIn: controller.capabilities?.canSignIn == true && account.canSignInAgain,
                    onSignIn: { sheet = .signIn(account) },
                    onRename: { sheet = .rename(account) },
                    onToggleAutoSwitch: { Task { await controller.setIncludedInAutoSwitch(account, account.isDisabled) } },
                    onRemove: { pendingRemoval = account }
                )
            }
        }
    }

    private var removalBinding: Binding<Bool> {
        Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } })
    }

    private var removalTitle: String {
        pendingRemoval.map { "Remove \(controller.title($0))?" } ?? ""
    }

    private func removalMessage(_ account: Account) -> String {
        var text = "CSwap deletes this account's saved login from this Mac. The Claude account itself isn't changed, and you can add it again by signing in."
        if account.isActive {
            text += "\n\nClaude Code is using this account now. It stays signed in; CSwap just stops switching to it."
        }
        return text
    }

    // MARK: Adding

    private var addGroup: some View {
        let canSignIn = controller.capabilities?.canSignIn == true
        return SettingsGroup("Add an account", footer: addFooter(canSignIn: canSignIn)) {
            SettingsRow("Sign in to another account",
                        subtitle: canSignIn ? "Your current account stays active." : "Needs CSwap \(AccountManagementCapabilities.signInVersion) or newer. Run cswap upgrade in Terminal.",
                        symbol: "person.crop.circle.badge.plus") {
                Button("Sign In…") { sheet = .signIn(nil) }
                    .buttonStyle(AccentButtonStyle())
                    .disabled(!canSignIn || controller.isBusy || controller.isSigningIn)
            }
            if let live = controller.unmanagedLogin {
                RowDivider()
                SettingsRow("Add the account Claude Code is using",
                            subtitle: liveLoginSubtitle(live), symbol: "arrow.down.circle") {
                    if controller.busy == .adding {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Add") { Task { await controller.addCurrentLogin(alias: "") } }
                            .buttonStyle(AccentButtonStyle())
                            .disabled(controller.isBusy)
                    }
                }
            }
            RowDivider()
            SettingsRow("Add from a token", subtitle: "A setup-token from claude setup-token, or a Console API key.",
                        symbol: "key") {
                Button("Add Token…") { sheet = .addToken }
                    .buttonStyle(AccentButtonStyle())
                    .disabled(controller.isBusy)
            }
        }
    }

    private func liveLoginSubtitle(_ id: AccountID) -> String {
        model.privacy.shouldMask(.email) ? "CSwap doesn't keep this login yet." : "\(id.email) isn't saved in CSwap yet."
    }

    private func addFooter(canSignIn: Bool) -> String {
        "Signing in happens on claude.ai, in a browser window you choose. CSwap saves the new login on this Mac only."
    }
}

private extension Account {
    /// Accounts added from an API key or a bare token have no sign-in.
    var canSignInAgain: Bool {
        usageStatus != .apiKey && !email.hasSuffix("@token.local")
    }

    var needsSignIn: Bool {
        usageStatus == .reloginRequired || usageStatus == .noCredentials
    }
}

// MARK: - Row

private struct ManagedAccountRow: View {
    let account: Account
    let presentation: AccountPresentation
    let isBusy: Bool
    let disabled: Bool
    let canSignIn: Bool
    let onSignIn: () -> Void
    let onRename: () -> Void
    let onToggleAutoSwitch: () -> Void
    let onRemove: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.isSnapshot) private var isSnapshot

    private var menuIcon: some View {
        Image(systemName: "ellipsis.circle")
            .font(theme.type.icon(15))
            .foregroundStyle(theme.muted)
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(account.slot)")
                .font(theme.type.font(12, .bold).monospacedDigit())
                .foregroundStyle(account.isActive ? theme.onAccent : theme.text)
                .frame(width: 26, height: 26)
                .background(Circle().fill(account.isActive ? theme.accent : Color.primary.opacity(0.08)))
                .accessibilityLabel("Slot \(account.slot)")

            VStack(alignment: .leading, spacing: 3) {
                Text(presentation.title)
                    .font(theme.type.body)
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if account.isActive { Badge(text: "Active", color: theme.healthy) }
                    if account.needsSignIn { Badge(text: "Needs sign-in", color: theme.warning) }
                    if account.isDisabled { Badge(text: "Not in auto-switch", color: theme.muted) }
                    if let subtitle = presentation.subtitle {
                        Text(subtitle)
                            .font(theme.type.footnote)
                            .foregroundStyle(theme.muted)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 12)

            if isBusy {
                ProgressView().controlSize(.small)
            } else {
                if account.needsSignIn, canSignIn {
                    Button("Sign In…", action: onSignIn)
                        .buttonStyle(AccentButtonStyle())
                        .disabled(disabled)
                }
                if isSnapshot {
                    menuIcon   // AppKit menus don't draw in offscreen renders
                } else {
                Menu {
                    Button("Rename…", action: onRename)
                    Button(account.isDisabled ? "Include in Auto-Switch" : "Leave Out of Auto-Switch", action: onToggleAutoSwitch)
                    if canSignIn { Button("Sign In Again…", action: onSignIn) }
                    Divider()
                    Button("Remove…", role: .destructive, action: onRemove)
                } label: {
                    menuIcon
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .disabled(disabled)
                .help("Manage this account")
                .accessibilityLabel("Manage \(presentation.title)")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .accessibilityElement(children: .contain)
    }
}

private struct NoticeBanner: View {
    let notice: AccountsController.Notice
    let dismiss: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        let color = notice.isError ? theme.critical : theme.healthy
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: notice.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(color)
            Text(notice.text)
                .font(theme.type.caption)
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Spacer(minLength: 8)
            Button(action: dismiss) {
                Image(systemName: "xmark").font(theme.type.icon(11, .semibold)).foregroundStyle(theme.muted)
            }
            .buttonStyle(.quiet)
            .accessibilityLabel("Dismiss")
        }
        .padding(12)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .transition(.opacity)
    }
}

// MARK: - Sheets

enum AccountSheet: Identifiable {
    case signIn(Account?)
    case rename(Account)
    case addToken

    var id: String {
        switch self {
        case .signIn(let account): "sign-in-\(account?.id.description ?? "new")"
        case .rename(let account): "rename-\(account.id)"
        case .addToken: "token"
        }
    }
}

private struct AccountSheetView: View {
    let model: AppModel
    let sheet: AccountSheet
    let close: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            switch sheet {
            case .signIn(let account): SignInSheet(model: model, account: account, close: close)
            case .rename(let account): RenameSheet(model: model, account: account, close: close)
            case .addToken: TokenSheet(model: model, close: close)
            }
        }
        .padding(24)
        .frame(width: 460, alignment: .topLeading)
        .background(theme.windowBackground)
    }
}

/// Title and explanation at the top of a sheet.
private struct SheetHeader: View {
    let symbol: String
    let title: String
    let text: String
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(theme.type.icon(20))
                .foregroundStyle(theme.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(theme.type.font(17, .bold)).foregroundStyle(theme.text)
                Text(text).font(theme.type.caption).foregroundStyle(theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A labelled text field drawn in the theme.
private struct SheetField: View {
    let label: String
    var prompt = ""
    var secure = false
    var hint: String?
    @Binding var text: String
    var onSubmit: () -> Void = {}
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(theme.type.label).foregroundStyle(theme.muted)
            Group {
                if secure {
                    SecureField(label, text: $text, prompt: Text(prompt))
                } else {
                    TextField(label, text: $text, prompt: Text(prompt))
                }
            }
            .textFieldStyle(.plain)
            .font(theme.type.body)
            .foregroundStyle(theme.text)
            .autocorrectionDisabled()
            .onSubmit(onSubmit)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.border))
            if let hint {
                Text(hint).font(theme.type.footnote).foregroundStyle(theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct SheetButtons<Primary: View>: View {
    let cancelTitle: String
    let cancel: () -> Void
    @ViewBuilder let primary: Primary

    var body: some View {
        HStack {
            Spacer()
            Button(cancelTitle, action: cancel)
                .keyboardShortcut(.cancelAction)
            primary
        }
    }
}

// MARK: Sign in

private struct SignInSheet: View {
    let model: AppModel
    let account: Account?
    let close: () -> Void
    @Environment(\.theme) private var theme
    @State private var email = ""
    @State private var alias = ""
    @State private var sso = false
    @State private var code = ""
    @State private var copied = false

    private var controller: AccountsController { model.accountsController }
    private var who: String { account.map { controller.title($0) } ?? "the account you want to add" }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SheetHeader(symbol: "person.crop.circle.badge.plus",
                        title: account == nil ? "Sign in to another account" : "Sign in again",
                        text: account == nil
                            ? "The account Claude Code is using stays active. CSwap signs in on a temporary profile and saves the new login on this Mac."
                            : "CSwap replaces \(who)'s saved login with the new one.")
            content
        }
        .onDisappear {
            // Closing the sheet mid-way stops the sign-in, like Ctrl-C.
            controller.cancelSignIn()
            controller.resetSignIn()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch controller.signIn {
        case .idle:
            if account == nil {
                SheetField(label: "EMAIL (OPTIONAL)", prompt: "name@example.com",
                           hint: "Filled in on the sign-in page for you.", text: $email)
                SheetField(label: "NAME (OPTIONAL)", prompt: "work",
                           hint: "A short name for this account, shown instead of the email.", text: $alias)
            }
            Toggle("Sign in with SSO", isOn: $sso)
                .toggleStyle(.checkbox)
                .font(theme.type.caption)
            SheetButtons(cancelTitle: "Cancel", cancel: close) {
                Button("Get Sign-In Link") {
                    controller.startSignIn(account: account, email: email, sso: sso, alias: alias)
                }
                .keyboardShortcut(.defaultAction)
            }

        case .starting:
            progress("Starting Claude Code's sign-in…")
            SheetButtons(cancelTitle: "Cancel", cancel: { controller.cancelSignIn() }) { EmptyView() }

        case .waitingForCode(let url):
            step(1, "Open the sign-in page in a browser window where you can sign in as \(who).",
                 detail: "A window already signed in to claude.ai uses that account without asking. For a different account, use a private window.")
            HStack(spacing: 8) {
                Button(copied ? "Copied" : "Copy Link") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url.absoluteString, forType: .string)
                    copied = true
                }
                Button("Open in Default Browser") { NSWorkspace.shared.open(url) }
            }
            .padding(.leading, 34)
            step(2, "Paste the code the page shows.", detail: nil)
            SheetField(label: "CODE", prompt: "Paste the code here", text: $code) { submit() }
                .padding(.leading, 34)
            SheetButtons(cancelTitle: "Cancel", cancel: { controller.cancelSignIn() }) {
                Button("Finish Sign-In", action: submit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

        case .finishing:
            progress("Saving the login…")
            SheetButtons(cancelTitle: "Cancel", cancel: { controller.cancelSignIn() }) { EmptyView() }

        case .done(let summary):
            result(symbol: "checkmark.circle.fill", color: theme.healthy, text: summary)
            SheetButtons(cancelTitle: "Done", cancel: close) { EmptyView() }

        case .failed(let message):
            result(symbol: "exclamationmark.triangle.fill", color: theme.critical, text: message)
            SheetButtons(cancelTitle: "Close", cancel: close) {
                Button("Try Again") { code = ""; controller.resetSignIn() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func submit() {
        controller.submitSignInCode(code)
        code = ""
    }

    private func step(_ number: Int, _ text: String, detail: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(theme.type.font(12, .bold))
                .foregroundStyle(theme.onAccent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(theme.accent))
            VStack(alignment: .leading, spacing: 3) {
                Text(text).font(theme.type.body).foregroundStyle(theme.text)
                if let detail {
                    Text(detail).font(theme.type.footnote).foregroundStyle(theme.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func progress(_ text: String) -> some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(text).font(theme.type.body).foregroundStyle(theme.text)
        }
        .padding(.vertical, 6)
    }

    private func result(symbol: String, color: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(text).font(theme.type.body).foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }
}

// MARK: Rename

private struct RenameSheet: View {
    let model: AppModel
    let account: Account
    let close: () -> Void
    @State private var alias: String

    init(model: AppModel, account: Account, close: @escaping () -> Void) {
        self.model = model
        self.account = account
        self.close = close
        _alias = State(initialValue: account.alias ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SheetHeader(symbol: "character.cursor.ibeam", title: "Rename \(model.accountsController.title(account))",
                        text: "A short name CSwap shows instead of the email. CSwap also accepts it in commands, like cswap switch work.")
            SheetField(label: "NAME", prompt: "work",
                       hint: "Lowercase letters, digits, dashes, underscores and dots. Leave empty to remove the name.",
                       text: $alias) { save() }
            SheetButtons(cancelTitle: "Cancel", cancel: close) {
                Button("Save", action: save).keyboardShortcut(.defaultAction)
            }
        }
    }

    private func save() {
        close()
        Task { await model.accountsController.rename(account, to: alias) }
    }
}

// MARK: Token

private struct TokenSheet: View {
    let model: AppModel
    let close: () -> Void
    @State private var token = ""
    @State private var email = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SheetHeader(symbol: "key", title: "Add from a token",
                        text: "Paste a setup-token (run claude setup-token in Terminal) or a Console API key. CSwapBar hands it straight to CSwap, which saves it on this Mac; CSwapBar doesn't keep it.")
            SheetField(label: "TOKEN OR API KEY", prompt: "sk-ant-…", secure: true, text: $token) { add() }
            SheetField(label: "EMAIL (OPTIONAL)", prompt: "name@example.com",
                       hint: "A setup-token doesn't say which account it belongs to. The email labels it in lists.",
                       text: $email) { add() }
            SheetButtons(cancelTitle: "Cancel", cancel: close) {
                Button("Add Token", action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func add() {
        let token = self.token, email = self.email
        self.token = ""
        close()
        Task { _ = await model.accountsController.addToken(token, email: email) }
    }
}
