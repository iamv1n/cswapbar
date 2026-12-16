import AppKit
import CSwapBarCore
import Foundation
import Observation

/// Settings → Accounts: adds, signs in, renames, includes/excludes and removes
/// accounts by running CSwap, then lists the accounts again to confirm the
/// change. CSwap keeps the logins; nothing here is stored or sent anywhere.
@MainActor
@Observable
final class AccountsController {
    struct Notice: Equatable {
        let isError: Bool
        let text: String
    }

    enum SignInState: Equatable {
        case idle
        case starting
        /// The page to open, and whether Claude Code is waiting for the code.
        case waitingForCode(URL)
        case finishing
        case done(String)
        case failed(String)
    }

    /// The account a change is running for, or `adding` for a new account.
    enum Busy: Equatable {
        case none
        case account(AccountID)
        case adding
    }

    private(set) var busy: Busy = .none
    private(set) var notice: Notice?
    /// The login Claude Code is using, when CSwap doesn't keep it yet.
    private(set) var unmanagedLogin: AccountID?
    private(set) var signIn: SignInState = .idle

    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private let manager: any AccountManaging
    @ObservationIgnored private let locate: @Sendable () -> URL?
    @ObservationIgnored private var signInProcess: SignInProcess?
    @ObservationIgnored private var signInSlot: Int?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    init(manager: any AccountManaging, locate: @escaping @Sendable () -> URL?) {
        self.manager = manager
        self.locate = locate
    }

    var capabilities: AccountManagementCapabilities? {
        guard case .connected(let install) = model?.connection else { return nil }
        return AccountManagementCapabilities(version: install.version)
    }

    var isBusy: Bool { busy != .none }

    func isBusy(_ account: Account) -> Bool { busy == .account(account.id) }

    // MARK: - Changes to one account

    func rename(_ account: Account, to rawAlias: String) async {
        let trimmed = rawAlias.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            await change(account, success: "Name removed.") { .clearAlias(slot: $0) } verify: { $0?.alias == nil }
            return
        }
        do {
            let alias = try AccountInput.normalizedAlias(trimmed)
            await change(account, success: "Renamed.") { .setAlias(slot: $0, alias: alias) } verify: { $0?.alias == alias }
        } catch {
            show(error: "\(error)")
        }
    }

    func setIncludedInAutoSwitch(_ account: Account, _ included: Bool) async {
        await change(account, success: included ? "Back in auto-switch." : "Left out of auto-switch.") {
            .setDisabled(slot: $0, disabled: !included)
        } verify: { $0?.isDisabled == !included }
    }

    func remove(_ account: Account) async {
        await change(account, success: "\(title(account)) removed from CSwap.") { .remove(slot: $0) } verify: { $0 == nil }
    }

    /// Runs a command against the account's current slot (slots can change
    /// under CSwapBar, for example after `cswap move`), then checks the result.
    private func change(_ account: Account, success: String,
                        command: (Int) -> AccountCommand,
                        verify: (Account?) -> Bool) async {
        guard !isBusy, let model else { return }
        busy = .account(account.id)
        defer { busy = .none }
        do {
            guard let current = try await model.client.listAccounts().accounts.first(where: { $0.id == account.id }) else {
                show(error: "That account is no longer in CSwap.")
                await model.refreshAfterChange()
                return
            }
            try await manager.perform(command(current.slot))
            await model.refreshAfterChange()
            let after = model.accounts.first(where: { $0.id == account.id })
            if verify(after) { show(success) } else { show(error: "CSwap didn't confirm the change. Check the list below.") }
        } catch {
            show(error: AppModel.describe(error))
            await model.refreshAfterChange()
        }
    }

    // MARK: - Adding

    /// Looks for a login Claude Code is using that CSwap doesn't keep yet.
    func checkLiveLogin() async {
        guard let model, case .connected = model.connection else { unmanagedLogin = nil; return }
        let status = try? await model.client.status()
        unmanagedLogin = (status?.isManaged == false) ? status?.id : nil
    }

    func addCurrentLogin(alias rawAlias: String) async -> Bool {
        do {
            let alias = try normalizedOptionalAlias(rawAlias)
            return await add(.addCurrentLogin(alias: alias), success: "Added the account Claude Code is using.")
        } catch {
            show(error: "\(error)")
            return false
        }
    }

    func addToken(_ rawToken: String, email rawEmail: String) async -> Bool {
        do {
            let token = try AccountInput.normalizedToken(rawToken)
            let email = try AccountInput.normalizedEmail(rawEmail)
            return await add(.addToken(token: token, email: email), success: "Token added.")
        } catch {
            show(error: "\(error)")
            return false
        }
    }

    private func add(_ command: AccountCommand, success: String) async -> Bool {
        guard !isBusy, let model else { return false }
        busy = .adding
        defer { busy = .none }
        let before = Set(model.accounts.map(\.id))
        do {
            try await manager.perform(command)
            await model.refreshAfterChange()
            await checkLiveLogin()
            // Re-adding an account CSwap already has refreshes its login instead.
            let added = Set(model.accounts.map(\.id)).subtracting(before)
            show(added.isEmpty ? "Login updated." : success)
            return true
        } catch {
            show(error: AppModel.describe(error))
            return false
        }
    }

    private func normalizedOptionalAlias(_ raw: String) throws -> String? {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : try AccountInput.normalizedAlias(raw)
    }

    // MARK: - Sign in

    /// Starts `cswap login`. `account` signs in again as that stored account.
    func startSignIn(account: Account? = nil, email rawEmail: String = "", sso: Bool = false, alias rawAlias: String = "") {
        guard signInProcess == nil, let model else { return }
        guard let executable = locate() else {
            signIn = .failed(AppModel.describe(CSwapError.notInstalled))
            return
        }
        let request: SignInRequest
        do {
            request = SignInRequest(
                slot: account?.slot,
                email: account == nil ? try AccountInput.normalizedEmail(rawEmail) : nil,
                sso: sso,
                alias: account == nil ? try normalizedOptionalAlias(rawAlias) : nil
            )
        } catch {
            signIn = .failed("\(error)")
            return
        }
        signInSlot = account?.slot
        let process = SignInProcess(executable: executable, request: request)
        signInProcess = process
        signIn = .starting
        let events = process.start()
        Task { [weak self] in
            for await event in events {
                guard let self else { return }
                switch event {
                case .link(let url):
                    if self.signIn == .starting { self.signIn = .waitingForCode(url) }
                case .finished(let outcome):
                    await self.signInFinished(outcome, model: model)
                }
            }
        }
    }

    func submitSignInCode(_ code: String) {
        guard case .waitingForCode = signIn, !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        signIn = .finishing
        signInProcess?.submit(code: code)
    }

    func cancelSignIn() {
        signInProcess?.cancel()
        if signInProcess == nil { signIn = .idle }
    }

    /// Closes the sheet once the sign-in is over.
    func resetSignIn() {
        guard signInProcess == nil else { return }
        signIn = .idle
    }

    var isSigningIn: Bool { signInProcess != nil }

    private func signInFinished(_ outcome: SignInOutcome, model: AppModel) async {
        signInProcess = nil
        switch outcome {
        case .cancelled:
            signIn = .idle
        case .failed(let message):
            signIn = .failed(message)
        case .completed(let summary):
            await model.refreshAfterChange()
            await checkLiveLogin()
            // CSwap's summary names the account; keep it out of sight in Privacy Mode.
            let masked = model.privacy.shouldMask(.email) || model.privacy.shouldMask(.organization)
            signIn = .done(masked ? (signInSlot == nil ? "Account added." : "Signed in again.") : summary)
        }
    }

    // MARK: - Messages

    func title(_ account: Account) -> String {
        model?.presentation(for: account).title ?? "Account"
    }

    func dismissNotice() { notice = nil }

    private func show(_ text: String) { post(Notice(isError: false, text: text)) }
    private func show(error text: String) { post(Notice(isError: true, text: text)) }

    private func post(_ notice: Notice) {
        self.notice = notice
        noticeTask?.cancel()
        guard !notice.isError else { return }   // errors stay until dismissed
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            if self?.notice == notice { self?.notice = nil }
        }
    }
}

/// Stands in for CSwap in screenshots: every change succeeds and changes nothing.
struct SampleAccountManager: AccountManaging {
    func perform(_ command: AccountCommand) async throws -> String { "" }
}
