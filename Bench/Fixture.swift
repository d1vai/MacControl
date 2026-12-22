import AppKit

// No documents or real services. Even the destructive-looking controls only change a label.
final class Canvas: NSView {
    var count = 0
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { count += 1; window?.title = "Canvas-\(count)" }
}

final class Counter: NSObject {
    var count = 0
    let label = NSTextField(labelWithString: "count 0")
    @objc func hit() { count += 1; label.stringValue = "count \(count)" }
}

func field(_ name: String, _ value: String) -> NSTextField {
    let field = NSTextField(string: value)
    field.setAccessibilityLabel(name)
    return field
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let counter = Counter()
func button(_ title: String) -> NSButton { NSButton(title: title, target: counter, action: #selector(Counter.hit)) }

let window = NSWindow(contentRect: CGRect(x: 60, y: 90, width: 460, height: 420),
                      styleMask: [.titled], backing: .buffered, defer: false)
window.title = "Canvas-0"
let canvas = Canvas()
window.contentView = canvas
let popup = NSPopUpButton()
popup.addItems(withTitles: ["Green", "Blue", "Red"])
let combo = NSComboBox()
combo.setAccessibilityLabel("Combo")
let slider = NSSlider(value: 10, minValue: 0, maxValue: 100, target: nil, action: nil)
let scroll = NSTextView.scrollableTextView()
let text = scroll.documentView as! NSTextView
text.setAccessibilityLabel("Notes")
text.string = "one two"
text.setSelectedRange(NSRange(location: 3, length: 0))
scroll.heightAnchor.constraint(equalToConstant: 40).isActive = true
let buttons = NSStackView(views: [button("Plus"), button("Sort Order"), button("Delete"),
                                  NSButton(checkboxWithTitle: "Flag", target: nil, action: nil)])
let controls = NSStackView(views: [field("First", "alpha"), field("Second", "beta"), scroll, popup, combo, slider, buttons, counter.label])
controls.orientation = .vertical
controls.frame = CGRect(x: 10, y: 10, width: 440, height: 290)
canvas.addSubview(controls)
window.orderBack(nil)
if CommandLine.arguments.contains("sheet") {
    let sheet = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 110), styleMask: [.titled], backing: .buffered, defer: false)
    let inner = NSStackView(views: [field("Name", "draft"), button("Confirm")])
    inner.orientation = .vertical
    sheet.contentView = inner
    window.beginSheet(sheet)
}
app.run()
