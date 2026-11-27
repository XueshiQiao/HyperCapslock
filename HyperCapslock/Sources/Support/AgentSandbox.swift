import Foundation

/// Whether the CLI runs inside a sandbox, as an AI agent's command tool often
/// runs it: Codex runs every command in a macOS sandbox unless the user
/// approves running it outside, and Cursor and Claude Code can do the same.
///
/// Such a sandbox lets the CLI read files (the skill, the YAML, backups) but
/// not write the data directory, and it silently misleads the system services
/// the CLI asks — the answers look valid but are wrong:
///
///     posting a distributed notification (ping / reload) → dropped
///                                     → "not running", "applies on next launch"
///     Launch Services ("is this app installed?")        → always "no"
///     Text Input Sources (installed input methods)     → some missing, wrong current
///
/// So inside a sandbox the CLI skips those questions, says the answer is
/// unknown, and the commands that write or reload stop with a message telling
/// the agent to run them again outside the sandbox.
enum AgentSandbox {

  /// `sandbox_check(getpid(), NULL, 0)` from libsystem_sandbox: non-zero when
  /// this process runs under any sandbox profile. Looked up at run time, as the
  /// function has no public header. The app itself is not sandboxed (it needs
  /// a global event tap), so this is false outside an agent's sandbox.
  static let isActive: Bool = {
    typealias Check = @convention(c) (pid_t, UnsafePointer<CChar>?, Int32) -> Int32
    guard let handle = dlopen(nil, RTLD_NOW), let symbol = dlsym(handle, "sandbox_check") else { return false }
    return unsafeBitCast(symbol, to: Check.self)(getpid(), nil, 0) != 0
  }()

  /// The subcommands that write files, reload the running app, or read a list
  /// the sandbox falsifies.
  static let refusedSubcommands: Set<String> = ["apply", "reload", "rollback", "install-skill", "list-input-sources"]

  /// Agents act on this text, so it says what to do: run the same command
  /// again, outside the sandbox. Codex calls that "escalated permissions".
  static func refusal(for subcommand: String) -> String {
    let what: String
    switch subcommand {
    case "list-input-sources":
      what = "inside it macOS hides some input methods and reports the wrong current one"
    case "install-skill":
      what = "it writes into the agents' skills folders in your home folder, which the sandbox does not allow"
    default:
      what = "it writes the config files and reloads the running HyperCapslock, which the sandbox does not allow"
    }
    return "'cli \(subcommand)' has to run outside the sandbox: \(what). Nothing was changed. "
      + "Run the same command again with the sandbox turned off for it "
      + "(in Codex: request escalated permissions; in other agents: ask the user to approve running it outside the sandbox)."
  }
}
