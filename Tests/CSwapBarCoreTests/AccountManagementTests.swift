import Foundation
import Testing
@testable import CSwapBarCore

/// Records what would have been run.
final class RecordingRunner: ProcessRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [(arguments: [String], input: Data?)] = []
    var result = ProcessResult(exitCode: 0, stdout: Data(), stderr: Data())

    var calls: [(arguments: [String], input: Data?)] { lock.withLock { _calls } }

    func run(executable: URL, arguments: [String], input: Data?, timeout: Double) async throws -> ProcessResult {
        lock.withLock { _calls.append((arguments, input)) }
        return result
    }
}

@Suite("Account management")
struct AccountManagementTests {
    private func manager(_ runner: RecordingRunner) -> CSwapAccountManager {
        CSwapAccountManager(locator: CSwapBinaryLocator(configuredPath: "/fake/cswap", isExecutable: { _ in true }),
                            runner: runner)
    }

    @Test func commandArguments() {
        #expect(AccountCommand.setAlias(slot: 2, alias: "work").arguments == ["alias", "2", "work"])
        #expect(AccountCommand.clearAlias(slot: 2).arguments == ["alias", "2", "--unset"])
        #expect(AccountCommand.setDisabled(slot: 3, disabled: true).arguments == ["disable", "3"])
        #expect(AccountCommand.setDisabled(slot: 3, disabled: false).arguments == ["enable", "3"])
        #expect(AccountCommand.remove(slot: 4).arguments == ["remove", "4"])
        #expect(AccountCommand.addCurrentLogin(alias: nil).arguments == ["add"])
        #expect(AccountCommand.addCurrentLogin(alias: "home").arguments == ["add", "--alias", "home"])
        #expect(AccountCommand.addToken(token: "sk-ant-x", email: "a@b.co").arguments == ["add-token", "-", "--email", "a@b.co"])
    }

    @Test func tokenNeverOnTheCommandLine() {
        let command = AccountCommand.addToken(token: "sk-ant-oat-secret", email: nil)
        #expect(!command.arguments.joined(separator: " ").contains("secret"))
        #expect(command.input == Data("sk-ant-oat-secret\n".utf8))
    }

    @Test func removeAnswersCSwapsPrompt() async throws {
        let runner = RecordingRunner()
        try await manager(runner).perform(.remove(slot: 4))
        #expect(runner.calls.first?.arguments == ["remove", "4"])
        #expect(runner.calls.first?.input == Data("y\n".utf8))
    }

    @Test func otherCommandsSendNoInput() async throws {
        let runner = RecordingRunner()
        try await manager(runner).perform(.setDisabled(slot: 1, disabled: true))
        #expect(runner.calls.first?.input == nil)
    }

    @Test func failureReportsCSwapsMessage() async {
        let runner = RecordingRunner()
        runner.result = ProcessResult(exitCode: 1, stdout: Data(),
                                      stderr: Data("\u{1B}[31mError: Alias 'work' is already used by account 1\u{1B}[0m\n".utf8))
        await #expect(throws: CSwapError.commandFailed(exitCode: 1, message: "Alias 'work' is already used by account 1")) {
            try await manager(runner).perform(.setAlias(slot: 2, alias: "work"))
        }
    }

    @Test func cancelledPromptIsAFailure() async {
        let runner = RecordingRunner()
        runner.result = ProcessResult(exitCode: 0, stdout: Data("Are you sure? [y/N] Cancelled\n".utf8), stderr: Data())
        await #expect(throws: CSwapError.self) { try await manager(runner).perform(.remove(slot: 1)) }
    }

    @Test func missingCSwap() async {
        let manager = CSwapAccountManager(locator: CSwapBinaryLocator(configuredPath: "/nope", isExecutable: { _ in false }),
                                          runner: RecordingRunner())
        await #expect(throws: CSwapError.notInstalled) { try await manager.perform(.remove(slot: 1)) }
    }

    @Test func aliasRules() throws {
        #expect(try AccountInput.normalizedAlias("  Work ") == "work")
        #expect(try AccountInput.normalizedAlias("side_project.2") == "side_project.2")
        #expect(throws: AccountInputError.numericAlias) { try AccountInput.normalizedAlias("12") }
        #expect(throws: AccountInputError.aliasStartsWithDash) { try AccountInput.normalizedAlias("-x") }
        #expect(throws: AccountInputError.aliasCharacters) { try AccountInput.normalizedAlias("my work") }
        #expect(throws: AccountInputError.emptyAlias) { try AccountInput.normalizedAlias("  ") }
    }

    @Test func tokenAndEmailChecks() throws {
        #expect(try AccountInput.normalizedToken("  sk-ant-abc \n") == "sk-ant-abc")
        #expect(throws: AccountInputError.tokenHasLineBreak) { try AccountInput.normalizedToken("a\nb") }
        #expect(throws: AccountInputError.emptyToken) { try AccountInput.normalizedToken(" ") }
        #expect(try AccountInput.normalizedEmail("") == nil)
        #expect(try AccountInput.normalizedEmail(" me@example.com ") == "me@example.com")
        #expect(throws: AccountInputError.invalidEmail) { try AccountInput.normalizedEmail("me@example") }
    }

    @Test func capabilitiesFollowTheVersion() {
        #expect(!AccountManagementCapabilities(version: CSwapVersion(major: 1, minor: 1, patch: 0)).canSignIn)
        #expect(AccountManagementCapabilities(version: CSwapVersion(major: 1, minor: 6, patch: 0)).canSignIn)
        #expect(AccountManagementCapabilities(version: CSwapVersion(major: 1, minor: 7, patch: 0)).canSignIn)
    }

    @Test func errorMessageExtraction() {
        #expect(CSwapText.errorMessage("Warning: x\nError: No account found with identifier: 9") == "No account found with identifier: 9")
        #expect(CSwapText.errorMessage("something broke") == "something broke")
    }
}

@Suite("Sign-in")
struct SignInTests {
    @Test func requestArguments() {
        #expect(SignInRequest().arguments == ["login"])
        #expect(SignInRequest(email: "me@example.com", sso: true, alias: "work").arguments
                == ["login", "--email", "me@example.com", "--sso", "--alias", "work"])
        // CSwap refuses --email with a slot; the stored address is used.
        #expect(SignInRequest(slot: 4, email: "me@example.com").arguments == ["login", "4"])
    }

    /// What `cswap login` 1.7.0 printed with pipes for standard input and output.
    static let promptOutput = """
    Open the link below in a browser window where you can sign in as the account to add, then paste the code it shows here.
    A window already signed in to claude.ai uses that account without asking. Use a private window for a different one.
    Opening browser to sign in…
    If the browser didn't open, visit:
    https://claude.ai/oauth/authorize?code=true&client_id=abc&state=xyz
    Paste code here if prompted >
    """

    @Test func findsTheLink() {
        let url = SignInOutput.link(in: Self.promptOutput)
        #expect(url?.host == "claude.ai")
        #expect(url?.path == "/oauth/authorize")
        #expect(SignInOutput.isWaitingForCode(Self.promptOutput))
    }

    @Test func ignoresLinksToOtherSites() {
        #expect(SignInOutput.link(in: "visit https://evil.example/claude.ai and https://claude.ai.evil.example/x") == nil)
        #expect(SignInOutput.link(in: "http://claude.ai/oauth") == nil)
        #expect(SignInOutput.link(in: "https://console.anthropic.com/oauth/authorize?x=1")?.host == "console.anthropic.com")
    }

    @Test func outcomes() {
        #expect(SignInOutput.outcome(exitCode: 0, stdout: "Sign-in cancelled. Nothing was changed.\n", stderr: "") == .cancelled)
        #expect(SignInOutput.outcome(exitCode: 1, stdout: "", stderr: "Error: Another cswap login is in progress. Finish or cancel it first.\n")
                == .failed("Another cswap login is in progress. Finish or cancel it first."))
        let added = SignInOutput.outcome(exitCode: 0, stdout: Self.promptOutput + "\nAdded Account 5: me@example.com [Personal]\nTo use this account: cswap switch 5\n", stderr: "")
        #expect(added == .completed("Added Account 5: me@example.com [Personal]\nTo use this account: cswap switch 5"))
        #expect(SignInOutput.outcome(exitCode: 0, stdout: "", stderr: "") == .completed("Signed in."))
    }

    @Test func searchPathFindsClaudeFromAFinderLaunch() {
        let path = ToolSearchPath.make(cswap: URL(fileURLWithPath: "/Users/me/.local/bin/cswap"), home: "/Users/me", inherited: "/usr/bin:/bin")
        let dirs = path.split(separator: ":").map(String.init)
        #expect(dirs.first == "/Users/me/.local/bin")
        #expect(dirs.contains("/opt/homebrew/bin"))
        #expect(dirs.contains("/Users/me/.claude/local"))
        #expect(Set(dirs).count == dirs.count)
    }
}

@Suite("Process runner input")
struct ProcessRunnerInputTests {
    @Test func writesInputToStandardInput() async throws {
        let result = try await ProcessRunner().run(executable: URL(fileURLWithPath: "/bin/cat"), arguments: [],
                                                   input: Data("hello\n".utf8), timeout: 5)
        #expect(String(decoding: result.stdout, as: UTF8.self) == "hello\n")
    }

    @Test func noInputMeansEndOfFile() async throws {
        let result = try await ProcessRunner().run(executable: URL(fileURLWithPath: "/bin/cat"), arguments: [], timeout: 5)
        #expect(result.stdout.isEmpty)
        #expect(result.exitCode == 0)
    }
}
