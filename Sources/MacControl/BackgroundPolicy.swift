#if os(macOS)
import AppKit
import ApplicationServices

/// One driver can serve multiple independent sessions. The scope follows async child tasks.
public enum ControlScope {
    @TaskLocal public static var session = "local"
    @TaskLocal public static var approved: String?
    @TaskLocal public static var indicate: (@Sendable (CGPoint, Bool) -> Void)?
}

public struct ConfirmationRequired: Error, Sendable {
    public let action: String
    public let identity: String
}

enum BackgroundPolicy {
    /// Words on a button, link or menu item that send, delete or pay. Ordinary labels that only
    /// contain such a word ("Sort Order", "Post Office") do not count.
    static func sensitive(_ label: String) -> Bool {
        label.range(of: #"(?i)\b(send|submit|publish|delete|trash|erase|remove|purchase|buy|pay|transfer|checkout|subscribe|confirm payment)\b|\b(place|confirm|complete)( your| my| the)? order\b|\border now\b|\bpost( now| comment| reply)?$|发送|提交|发布|删除|废纸篓|清空|移除|支付|付款|购买|下单|转账|订阅"#,
                    options: .regularExpression) != nil
    }

    /// What counts as the user being busy.
    enum Input {
        /// Mouse or keyboard, moving and scrolling included: someone is using the app in front.
        case any
        /// Keys and clicks, which an open menu would swallow.
        case typing

        var types: [CGEventType] {
            switch self {
            case .any: return CGEventType(rawValue: ~0).map { [$0] } ?? []
            case .typing: return [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown]
            }
        }
    }

    /// Seconds since the user's last input. Events posted to one process are not hardware input
    /// and do not count.
    static func idle(_ input: Input = .any) -> TimeInterval {
        input.types.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? 0
    }

    /// Seconds without input after which the user counts as away from the app.
    static let quiet: TimeInterval = 1

    /// Waits for a pause in the user's input, for steps that would get in its way.
    static func waitForPause(_ limit: Duration, in input: Input = .any, refusal: String) async throws {
        let deadline = ContinuousClock.now + limit
        while idle(input) < quiet {
            guard ContinuousClock.now < deadline else { throw ComputerUseError.refused(refusal) }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    static let inUse = "Paused: the user is using this app right now. Wait for them to finish before retrying."

    /// Before an action: an app in front is only operated once the user pauses.
    static func ready(_ pid: pid_t) async throws {
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else {
            throw ComputerUseError.failed("The target application exited.")
        }
        if app.isActive { try await waitForPause(.seconds(4), refusal: inUse) }
    }

    static func requireApproval(_ label: String, pid: pid_t, context: String) throws {
        let id = "\(pid):\(context):\(label)"
        guard ControlScope.approved == id else { throw ConfirmationRequired(action: label, identity: id) }
    }

    static func check(_ pid: pid_t) throws {
        try Task.checkCancellation()
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else {
            throw ComputerUseError.failed("The target application exited.")
        }
        guard idle() >= quiet || !app.isActive else { throw ComputerUseError.refused(inUse) }
    }

    /// A single contiguous replacement. Linear space/time even for repeated identical lines.
    static func changes(from old: String?, to new: String) -> String {
        guard let old else { return new }
        let a = old.components(separatedBy: "\n"), b = new.components(separatedBy: "\n")
        guard a.first == b.first else { return new }
        if old == new { return "\(b[0])\nUnchanged." }
        var start = 1, end = 0
        let count = min(a.count,b.count)
        while start < count && a[start] == b[start] { start += 1 }
        while end < count - start && a[a.count-1-end] == b[b.count-1-end] { end += 1 }
        let edits = a[start..<(a.count-end)].map { "- " + $0 } + b[start..<(b.count-end)].map { "+ " + $0 }
        let patch = "\(b[0])\nChanges at line \(start+1) (- old, + current):\n" + edits.joined(separator: "\n")
        return patch.utf8.count < new.utf8.count ? patch : new
    }
}
#endif
