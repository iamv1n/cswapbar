import Foundation

// Account management: the CSwap commands that change which accounts it keeps.
//
// None of these commands has `--json` (CSwap 1.7.0 offers it only for list,
// status and switch), so success is the exit status and the caller confirms
// the result by listing the accounts again. CSwap keeps every login; CSwapBar
// never reads or stores one. A token being added is handed to CSwap on
// standard input, never on the command line.

/// What this CSwap can do from the Accounts page.
public struct AccountManagementCapabilities: Sendable, Equatable {
    /// `cswap login`: sign in to an account without changing the active one.
    /// 1.6.0 is the first version that stops at once when nothing can paste
    /// the sign-in code, and that replaces a dead saved login on re-sign-in.
    public static let signInVersion = CSwapVersion(major: 1, minor: 6, patch: 0)

    public let canSignIn: Bool

    public init(version: CSwapVersion) {
        canSignIn = version >= Self.signInVersion
    }
}

/// An account action that CSwap carries out.
public enum AccountCommand: Sendable, Equatable {
    case setAlias(slot: Int, alias: String)
    case clearAlias(slot: Int)
    case setDisabled(slot: Int, disabled: Bool)
    case remove(slot: Int)
    /// Store the login Claude Code is using now.
    case addCurrentLogin(alias: String?)
    /// Store a setup-token or API key. The token goes on standard input.
    case addToken(token: String, email: String?)

    /// Arguments after `cswap`. Never contains a token.
    public var arguments: [String] {
        switch self {
        case .setAlias(let slot, let alias): ["alias", String(slot), alias]
        case .clearAlias(let slot): ["alias", String(slot), "--unset"]
        case .setDisabled(let slot, let disabled): [disabled ? "disable" : "enable", String(slot)]
        case .remove(let slot): ["remove", String(slot)]
        case .addCurrentLogin(let alias): ["add"] + (alias.map { ["--alias", $0] } ?? [])
        case .addToken(_, let email): ["add-token", "-"] + (email.map { ["--email", $0] } ?? [])
        }
    }

    /// Written to standard input.
    ///
    /// `remove` always asks "Are you sure…? [y/N]" (it has no `--yes` flag), so
    /// the answer is supplied here; CSwapBar asks the person first. Addressing
    /// the account by slot number avoids CSwap's other prompt, the one for an
    /// email shared by several accounts.
    public var input: Data? {
        switch self {
        case .remove: Data("y\n".utf8)
        case .addToken(let token, _): Data((token + "\n").utf8)
        default: nil
        }
    }
}

/// Checks done before a command reaches CSwap, mirroring CSwap's own rules
/// so the person gets the message without a round trip.
public enum AccountInput {
    /// CSwap's alias rules (`claude_swap.models.normalize_alias`): lowercase
    /// letters, digits, `-`, `_` and `.`; not only digits; not starting with `-`.
    public static func normalizedAlias(_ raw: String) throws -> String {
        let alias = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !alias.isEmpty else { throw AccountInputError.emptyAlias }
        guard !alias.allSatisfy(\.isNumber) else { throw AccountInputError.numericAlias }
        guard !alias.hasPrefix("-") else { throw AccountInputError.aliasStartsWithDash }
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-_.")
        guard alias.allSatisfy({ allowed.contains($0) }) else { throw AccountInputError.aliasCharacters }
        return alias
    }

    /// A pasted token, trimmed. Refuses anything with a line break inside, which
    /// would be read as the end of the token.
    public static func normalizedToken(_ raw: String) throws -> String {
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { throw AccountInputError.emptyToken }
        guard !token.contains(where: \.isNewline) else { throw AccountInputError.tokenHasLineBreak }
        return token
    }

    /// Loose shape check only; CSwap validates the address itself.
    public static func normalizedEmail(_ raw: String) throws -> String? {
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else { return nil }
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."),
              !email.contains(where: \.isWhitespace)
        else { throw AccountInputError.invalidEmail }
        return email
    }
}

public enum AccountInputError: Error, Equatable, Sendable, CustomStringConvertible {
    case emptyAlias, numericAlias, aliasStartsWithDash, aliasCharacters
    case emptyToken, tokenHasLineBreak, invalidEmail

    public var description: String {
        switch self {
        case .emptyAlias: "Enter a name, or remove the alias instead."
        case .numericAlias: "A name can't be only digits; those are slot numbers."
        case .aliasStartsWithDash: "A name can't start with a dash."
        case .aliasCharacters: "Use letters, digits, dashes, underscores and dots only."
        case .emptyToken: "Paste a setup-token or API key."
        case .tokenHasLineBreak: "The token has a line break in it. Paste it as one line."
        case .invalidEmail: "That doesn't look like an email address."
        }
    }
}

/// Runs account commands. Mockable for tests and screenshots.
public protocol AccountManaging: Sendable {
    /// Returns what CSwap printed, for the confirmation message.
    @discardableResult
    func perform(_ command: AccountCommand) async throws -> String
}

public struct CSwapAccountManager: AccountManaging {
    public static let timeout: Double = 60

    private let locator: CSwapBinaryLocator
    private let runner: any ProcessRunning

    public init(
        locator: CSwapBinaryLocator = CSwapBinaryLocator(),
        runner: any ProcessRunning = ProcessRunner(environment: ["NO_COLOR": "1"])
    ) {
        self.locator = locator
        self.runner = runner
    }

    public func perform(_ command: AccountCommand) async throws -> String {
        guard let executable = locator.locate() else { throw CSwapError.notInstalled }
        let result: ProcessResult
        do {
            result = try await runner.run(executable: executable, arguments: command.arguments,
                                          input: command.input, timeout: Self.timeout)
        } catch ProcessRunnerError.timedOut {
            throw CSwapError.timedOut
        } catch ProcessRunnerError.launchFailed(let reason) {
            throw CSwapError.commandFailed(exitCode: -1, message: reason)
        }
        let stdout = CSwapText.clean(String(decoding: result.stdout, as: UTF8.self))
        guard result.exitCode == 0 else {
            let stderr = CSwapText.clean(result.stderrText)
            let message = CSwapText.errorMessage(stderr.isEmpty ? stdout : stderr)
            throw CSwapError.commandFailed(
                exitCode: result.exitCode,
                message: message.isEmpty ? "cswap exited with code \(result.exitCode)" : message
            )
        }
        // A prompt CSwap answered with "no" (or found no input for) still exits 0.
        // The "[y/N]" prompt has no line break, so "Cancelled" ends the prompt's line.
        if stdout.split(whereSeparator: \.isNewline).last?.trimmingCharacters(in: .whitespaces).hasSuffix("Cancelled") == true {
            throw CSwapError.commandFailed(exitCode: 0, message: "CSwap cancelled the change. Nothing was changed.")
        }
        return stdout
    }
}

/// Human-readable CSwap output.
public enum CSwapText {
    /// Removes terminal color codes and surrounding whitespace.
    public static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The message from CSwap's "Error: …" line (or its last line), capped.
    public static func errorMessage(_ text: String) -> String {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        let line = lines.last(where: { $0.hasPrefix("Error:") }) ?? lines.last ?? ""
        let message = line.hasPrefix("Error:") ? String(line.dropFirst("Error:".count)).trimmingCharacters(in: .whitespaces) : line
        return String(message.prefix(400))
    }
}
