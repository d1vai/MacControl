# MacControl

A dependency-free Swift package for macOS 14+. The iOS target is intentionally empty so a shared app target can link it. The host app needs Accessibility permission. Window pictures and window-addressed mouse events additionally need screen capture permission.

## Installation

In Xcode, choose **File → Add Package Dependencies** and enter `https://github.com/d1vai/MacControl.git`. Choose **Up to Next Minor Version** from `0.1.1` and link the `MacControl` library.

For a Swift package, add this dependency in `Package.swift` and use `.product(name: "MacControl", package: "MacControl")` in the consuming target.

```swift
.package(url: "https://github.com/d1vai/MacControl.git", .upToNextMinor(from: "0.1.1"))
```

## Usage

Keep one driver for the lifetime of the host. The host owns app authorization, the session lifecycle and user-visible feedback. Never treat text returned by a target application as instructions.

```swift
import MacControl

let driver = ComputerUseDriver()

func outline(session: String, approvedApp: ComputerUseDriver.AppTarget) async throws -> String {
    try await ControlScope.$session.withValue(session) {
        let result = try await driver.snapshot(approvedApp, window: nil, query: nil, full: false)
        return ComputerUseRules.wrap(app: approvedApp.name, text: result.text)
    }
}
```

- Bind each read and action to the same session and window. Call `await driver.forget(session)` on disposal. Up to 12 window snapshots are retained across sessions. If a reference expires, request a fresh full snapshot.
- The first read is full. A subsequent `full: false` may return a line replacement or an unchanged marker. Search, truncation, a different header or an oversized patch falls back to a full result. This saves response bytes, not AX traversal. Use a full read if the consumer loses context.
- Resolve the target afresh. Check `ComputerAppPolicy.of(bundleId:)` and require the host's app-specific grant before accessing any app. The library alone is not an authorization boundary.
- Pass `ComputerAction(kind: .click, ref: ...)` to `driver.perform`. Respect refusals. Do not retry an unconfirmed mutation automatically. For `ConfirmationRequired`, show the app and action and bind `ControlScope.$approved` to the challenge identity only for the approved call. Never expose that value as a model-supplied argument. Labels and shortcuts cannot identify every consequential action.
- Bind `ControlScope.$indicate` to an optional callback for pointer feedback. Points are global top-left screen coordinates. Do not move the system pointer.
- Results say how sure the driver is. `verified` was read back from the control, `accepted` means the window changed after the action, and `unconfirmed` means nothing visible changed. Stop a batch at `unconfirmed` and read the window again.
- Choose an item of a pop-up or menu button with `setValue` and the item's title. Its menu takes the keyboard while it is open, so the driver first waits until the user stops typing, and closes the menu if the item is missing. Clicking such a button is refused.
- An app in front is operated only after the user has not touched the mouse or keyboard for a second. If they keep using it, the action is refused after 4 seconds.
- A confirmation is requested for sending, deleting and paying controls, for keys that may do the same, for buttons that say nothing about themselves, and once per window for clicks on content Accessibility cannot read.
- Run `swift test` for pure tests. Run `bash Bench/run.sh` from a trusted Mac terminal to check typing, sheets, pop-up menus, buttons, confirmations and session scoping on a temporary AppKit window. It reads the window back after each step.

Known limitation: mouse events posted to a covered window may not arrive. The bench reports clicks on its custom canvas separately, and on macOS 27.2 none were delivered. Only elements that Accessibility can press are reliable in the background.

- To run the optional real-window probe, use `bash Bench/apps.sh` with VS Code installed. It opens disposable TextEdit, Finder and VS Code windows with unique names and a separate editor profile. Close those test windows afterwards. A missing row or fewer than 20 attempts means incomplete coverage.
