import Foundation

// Signing in to an account from CSwapBar, through `cswap login` (CSwap 1.6+).
//
// CSwap runs `claude auth login` in a scratch profile, so the login Claude
// Code is using stays as it is. Claude Code prints a link and waits for the
// code that page shows. Standard input is a pipe, which CSwap accepts as a
// way in for the code: CSwapBar shows the link, the person pastes the code
// into CSwapBar, and CSwapBar writes it to the pipe. The browser is never
// opened for them: one already signed in to claude.ai would finish the
// sign-in as that account without asking. Everything runs on this Mac; the
// link and code live only in memory for the length of the sign-in.

/// What to sign in to.
public struct SignInRequest: Sendable, Equatable {
    /// Sign in again as the account in this slot; `nil` adds another account.
    public var slot: Int?
    /// Pre-fills the address on the sign-in page (new accounts only).
    public var email: String?
    public var sso: Bool
    /// Short name to give a new account.
    public var alias: String?

    public init(slot: Int? = nil, email: String? = nil, sso: Bool = false, alias: String? = nil) {
        self.slot = slot
        self.email = email
        self.sso = sso
        self.alias = alias
    }

    /// Arguments after `cswap`. CSwap refuses `--email` together with a slot
    /// (the stored address is used), so it's left out then.
    public var arguments: [String] {
        var args = ["login"]
        if let slot { args.append(String(slot)) }
        if slot == nil, let email { args += ["--email", email] }
        if sso { args.append("--sso") }
        if let alias { args += ["--alias", alias] }
        return args
    }
}

public enum SignInOutcome: Sendable, Equatable {
    /// CSwap's summary, e.g. "Added Account 5: name@example.com [Org]".
    case completed(String)
    case cancelled
    case failed(String)
}

/// Reading `cswap login` output.
public enum SignInOutput {
    /// Hosts a sign-in link may point to. Anything else is never offered.
    static let allowedHosts = ["claude.ai", "claude.com", "anthropic.com"]

    /// The first sign-in link in the output.
    public static func link(in text: String) -> URL? {
        for token in CSwapText.clean(text).split(whereSeparator: { $0.isWhitespace }) {
            guard token.hasPrefix("https://"), let url = URL(string: String(token)),
                  let host = url.host?.lowercased(),
                  allowedHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) })
            else { continue }
            return url
        }
        return nil
    }

    /// True once Claude Code is waiting for the pasted code.
    public static func isWaitingForCode(_ text: String) -> Bool {
        text.localizedCaseInsensitiveContains("paste code")
    }

    public static func outcome(exitCode: Int32, stdout: String, stderr: String) -> SignInOutcome {
        let out = CSwapText.clean(stdout)
        let lines = out.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        if lines.contains(where: { $0.hasPrefix("Sign-in cancelled") }) { return .cancelled }
        guard exitCode == 0 else {
            let message = CSwapText.errorMessage(CSwapText.clean(stderr).isEmpty ? out : CSwapText.clean(stderr))
            return .failed(message.isEmpty ? "The sign-in didn't finish (cswap exited with code \(exitCode))." : message)
        }
        // The lines CSwap prints once it has stored the login.
        let summary = lines.filter {
            $0.hasPrefix("Added") || $0.hasPrefix("Updated credentials") || $0.hasPrefix("Claude Code now uses")
                || $0.hasPrefix("To use this account")
        }
        return .completed(summary.isEmpty ? "Signed in." : summary.joined(separator: "\n"))
    }
}

/// The search path for CSwap's child processes. CSwap finds `claude` on
/// `PATH`, and an app opened from Finder has only the system folders on it.
public enum ToolSearchPath {
    public static func make(cswap: URL, home: String = NSHomeDirectory(),
                            inherited: String = ProcessInfo.processInfo.environment["PATH"] ?? "") -> String {
        var dirs = [cswap.deletingLastPathComponent().path,
                    "\(home)/.local/bin", "\(home)/.claude/local",
                    "/opt/homebrew/bin", "/usr/local/bin"]
        dirs += inherited.split(separator: ":").map(String.init)
        dirs += ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        var seen = Set<String>()
        return dirs.filter { !$0.isEmpty && seen.insert($0).inserted }.joined(separator: ":")
    }
}

/// One running `cswap login`.
public final class SignInProcess: @unchecked Sendable {
    public enum Event: Sendable, Equatable {
        /// The page to open. Arrives once.
        case link(URL)
        case finished(SignInOutcome)
    }

    /// Long enough to find the right browser window and sign in.
    public static let timeout: Double = 15 * 60

    private let process = Process()
    private let stdinPipe = Pipe()
    private let stdoutPipe = Pipe()
    private let stderrPipe = Pipe()
    private let lock = NSLock()
    private var stdout = Data()
    private var stderr = Data()
    private var sentLink = false
    private var finished = false
    private var continuation: AsyncStream<Event>.Continuation?

    public init(executable: URL, request: SignInRequest) {
        process.executableURL = executable
        process.arguments = request.arguments
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.environment = ProcessInfo.processInfo.environment.merging([
            "NO_COLOR": "1",
            "PYTHONUNBUFFERED": "1",
            "PATH": ToolSearchPath.make(cswap: executable),
        ]) { _, new in new }
    }

    /// Starts `cswap login`. The stream ends after `.finished`.
    public func start() -> AsyncStream<Event> {
        let (stream, continuation) = AsyncStream<Event>.makeStream()
        lock.withLock { self.continuation = continuation }

        for (pipe, isStdout) in [(stdoutPipe, true), (stderrPipe, false)] {
            pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                // Empty means end of file; stop, or the handler fires forever.
                if data.isEmpty { handle.readabilityHandler = nil; return }
                self?.received(data, isStdout: isStdout)
            }
        }
        process.terminationHandler = { [weak self] process in
            self?.terminated(exitCode: process.terminationStatus)
        }
        do {
            try process.run()
        } catch {
            finish(.failed("Couldn't start cswap: \(error.localizedDescription)"))
            return stream
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.timeout) { [weak self] in
            guard let self, self.process.isRunning else { return }
            self.cancel()
        }
        return stream
    }

    /// Sends the code the sign-in page showed.
    public func submit(code: String) {
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty, process.isRunning else { return }
        let handle = stdinPipe.fileHandleForWriting
        DispatchQueue.global().async {
            try? handle.write(contentsOf: Data((code + "\n").utf8))
        }
    }

    /// Stops the sign-in the way Ctrl-C would, so CSwap removes its scratch
    /// profile; forced after a few seconds if it doesn't stop.
    public func cancel() {
        guard process.isRunning else { return }
        process.interrupt()
        DispatchQueue.global().asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self, self.process.isRunning else { return }
            self.process.terminate()
        }
    }

    private func received(_ data: Data, isStdout: Bool) {
        guard !data.isEmpty else { return }
        lock.lock()
        if isStdout { stdout.append(data) } else { stderr.append(data) }
        var link: URL?
        if !sentLink, let found = SignInOutput.link(in: String(decoding: stdout, as: UTF8.self)) {
            sentLink = true
            link = found
        }
        let continuation = self.continuation
        lock.unlock()
        if let link { continuation?.yield(.link(link)) }
    }

    private func terminated(exitCode: Int32) {
        // Collect anything still in the pipes before reading the result.
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self else { return }
            for (pipe, isStdout) in [(self.stdoutPipe, true), (self.stderrPipe, false)] {
                pipe.fileHandleForReading.readabilityHandler = nil
                self.received(pipe.fileHandleForReading.availableData, isStdout: isStdout)
            }
            try? self.stdinPipe.fileHandleForWriting.close()
            self.lock.lock()
            let out = String(decoding: self.stdout, as: UTF8.self)
            let err = String(decoding: self.stderr, as: UTF8.self)
            self.lock.unlock()
            self.finish(SignInOutput.outcome(exitCode: exitCode, stdout: out, stderr: err))
        }
    }

    private func finish(_ outcome: SignInOutcome) {
        lock.lock()
        guard !finished else { lock.unlock(); return }
        finished = true
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.yield(.finished(outcome))
        continuation?.finish()
    }
}
