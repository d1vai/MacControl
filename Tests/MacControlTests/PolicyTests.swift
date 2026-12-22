#if os(macOS)
import XCTest
@testable import MacControl

final class PolicyTests: XCTestCase {
    func testDelta() {
        let current = "Inbox\n[e1] search\n[e2] new\n" + String(repeating: "a", count: 200)
        let previous = current.replacingOccurrences(of: "new", with: "old")
        let diff = BackgroundPolicy.changes(from: previous, to: current)
        XCTAssertTrue(diff.contains("- [e2] old\n+ [e2] new"))
        XCTAssertLessThan(diff.count, current.count)
        XCTAssertEqual(BackgroundPolicy.changes(from: current, to: current), "Inbox\nUnchanged.")
        XCTAssertEqual(BackgroundPolicy.changes(from: nil, to: current), current)
        XCTAssertEqual(BackgroundPolicy.changes(from: "Other", to: current), current)
    }

    func testConsequentialActions() throws {
        for label in ["Delete…", "Send Message", "清空废纸篓", "确认支付", "Transfer funds", "下单"] {
            XCTAssertTrue(BackgroundPolicy.sensitive(label))
        }
        for label in ["Place Order", "Order Now", "Post", "Post Comment", "Remove from list"] {
            XCTAssertTrue(BackgroundPolicy.sensitive(label), label)
        }
        for label in ["Sender", "Sort Order", "Order by date", "Post Office", "Compose", "Save"] {
            XCTAssertFalse(BackgroundPolicy.sensitive(label), label)
        }
        func check(_ label: String) throws { try BackgroundPolicy.requireApproval(label, pid: 42, context: "target") }
        do { try check("Send"); XCTFail() }
        catch let request as ConfirmationRequired {
            try ControlScope.$approved.withValue(request.identity) {
                try check("Send")
                XCTAssertThrowsError(try check("Pay"))
            }
        }
        XCTAssertThrowsError(try check("Send"))
    }

    func testWaitsForAPauseOnlyAsLongAsAllowed() async {
        XCTAssertGreaterThanOrEqual(BackgroundPolicy.idle(), 0)
        let start = ContinuousClock.now
        do { try await BackgroundPolicy.waitForPause(.milliseconds(300), refusal: "busy") }
        catch { XCTAssertEqual(error as? ComputerUseError, .refused("busy")) }
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
    }

    func testSessionScopes() async {
        async let a = ControlScope.$session.withValue("A") { await Task.yield(); return ControlScope.session }
        async let b = ControlScope.$session.withValue("B") { await Task.yield(); return ControlScope.session }
        let results = await [a, b]
        XCTAssertEqual(results, ["A", "B"])
        XCTAssertEqual(ControlScope.session, "local")
    }
}
#endif
