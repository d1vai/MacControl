import AppKit

/// Runs the driver against the fixture and reads the fixture back after each step: a line says
/// what the window really shows, not what the driver reported.
@main struct Probe {
    static func main() async throws {
        let driver = ComputerUseDriver()
        let app = ComputerUseDriver.AppTarget(pid: Int32(CommandLine.arguments[1])!, name: "Fixture", bundleId: nil)
        let clipboard = NSPasteboard.general.changeCount
        var failures = 0
        var text = ""
        var activations = 0
        let observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil
        ) { note in
            if (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier == app.pid { activations += 1 }
        }
        defer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }

        func read(full: Bool = true) async throws -> String {
            try await driver.snapshot(app, window: nil, query: nil, full: full).text
        }
        func ref(_ label: String) throws -> String {
            guard let line = text.split(separator: "\n").first(where: { $0.contains(label) && $0.contains("[e") }),
                  let range = line.range(of: #"e\d+"#, options: .regularExpression) else { throw ComputerUseError.failed("No \(label) in\n\(text)") }
            return String(line[range])
        }
        /// What one step came to: its state, "asks" or "refused".
        func run(_ action: ComputerAction, approve: Bool = false) async -> String {
            do { return "\(try await driver.perform(action, on: app, window: nil).state)" }
            catch let request as ConfirmationRequired {
                guard approve else { return "asks" }
                return await ControlScope.$approved.withValue(request.identity) { await run(action) }
            } catch let error as ComputerUseError { return "refused: \(error.message)" }
            catch { return "failed: \(error)" }
        }
        func expect(_ name: String, _ outcome: String, _ wanted: String, shows: String? = nil) async throws {
            text = try await read()
            let ok = outcome == wanted && shows.map { text.contains($0) } != false
            if !ok { failures += 1 }
            print(ok ? "ok  " : "FAIL", name, "-", outcome.prefix(200), ok ? "" : "(wanted \(wanted)\(shows.map { ", showing \($0)" } ?? ""))\n\(text)")
        }

        text = try await read()
        if CommandLine.arguments.contains("sheet") {
            // The sheet opens with its first field selected, so typing replaces the text there.
            try await expect("type in a sheet", run(.init(kind: .type, ref: ref("“Name”"), text: "final")), "verified", shows: "“final”")
            let press = await run(.init(kind: .click, ref: try ref("button “Confirm”")))
            let behind = try await driver.snapshot(app, window: "Canvas-0", query: "count").text
            try await expect("press a button in a sheet", behind.contains("count 1") ? "pressed" : press, "pressed")
        } else {
            let old = try ref("“First”")
            try await expect("type into a field without focus", run(.init(kind: .type, ref: ref("“Second”"), text: " 中文")), "verified", shows: "“beta 中文”")
            try await expect("type at the caret of a text area", run(.init(kind: .type, ref: ref("“Notes”"), text: "!")), "verified", shows: "“one! two”")
            try await expect("click a field", run(.init(kind: .click, ref: old)), "verified")
            try await expect("choose a pop-up item", run(.init(kind: .setValue, ref: ref("pop up button"), text: "Blue")), "verified", shows: "“Blue”")
            let missing = await run(.init(kind: .setValue, ref: try ref("pop up button"), text: "Purple"))
            try await expect("report a missing pop-up item", String(missing.prefix(7)), "refused", shows: "“Blue”")
            let click = await run(.init(kind: .click, ref: try ref("pop up button")))
            try await expect("refuse to click a pop-up", String(click.prefix(7)), "refused")
            try await expect("set a number in a combo box", run(.init(kind: .setValue, ref: ref("combo box"), text: "123")), "verified", shows: "“123”")
            try await expect("set a slider", run(.init(kind: .setValue, ref: ref("slider"), text: "50")), "verified", shows: "“50”")
            for index in 1...3 {
                try await expect("press a button \(index)", run(.init(kind: .click, ref: ref("“Plus”"))), "accepted", shows: "count \(index)")
            }
            try await expect("no question for an ordinary label", run(.init(kind: .click, ref: ref("“Sort Order”"))), "accepted", shows: "count 4")
            try await expect("ask before deleting", run(.init(kind: .click, ref: ref("“Delete”"))), "asks", shows: "count 4")
            try await expect("delete once allowed", run(.init(kind: .click, ref: ref("“Delete”")), approve: true), "accepted", shows: "count 5")
            try await expect("focus the first field", run(.init(kind: .click, ref: old)), "verified")
            let deleted = await run(.init(kind: .press, keys: try KeyChord("delete")))
            try await expect("delete text without a question", deleted, "accepted")

            let toggle = try ref("“Flag”")
            var verified = 0
            for _ in 0..<20 where await run(.init(kind: .click, ref: toggle)) == "verified" { verified += 1 }
            try await expect("toggle a checkbox 20 times", "\(verified)", "20")
            print("     full / incremental bytes:", text.utf8.count, try await read(full: false).utf8.count)
            let foreign = await ControlScope.$session.withValue("other") { await run(.init(kind: .click, ref: toggle)) }
            try await expect("keep refs in their session", String(foreign.prefix(7)), "refused")

            // The canvas has no Accessibility content: one question per window, then none.
            let point = ComputerAction(kind: .click, point: CGPoint(x: 120, y: 70))
            try await expect("ask before clicking unreadable content", run(point), "asks")
            var accepted = await run(point, approve: true) == "accepted" ? 1 : 0
            for _ in 0..<9 where await run(point) == "accepted" { accepted += 1 }
            let title = try await driver.windowInfo(app, window: nil).title
            print("     canvas clicks accepted:", accepted, "of 10, window:", title, "(delivery depends on the macOS version)")
        }
        let quiet = activations == 0 && clipboard == NSPasteboard.general.changeCount
        if !quiet { failures += 1 }
        print(quiet ? "ok  " : "FAIL", "never came to the front, clipboard untouched")
        print(failures == 0 ? "All checks passed." : "\(failures) check(s) failed.")
        exit(failures == 0 ? 0 : 1)
    }
}
