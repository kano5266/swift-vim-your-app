#if os(macOS)
import AppKit
import SwiftUI
import VimYourApp

/// A window of controls to try the labels on (⌥F, or f when no text has the keys), its pop-up menus setting their look, and
/// a long text to scroll with j, k, d, u, gg and G. The text is the one view the scrolling keys move; in the list of
/// mailboxes j and k move the selection, and another letter chooses the mailbox it begins.
final class Demo: NSObject, NSApplicationDelegate, NSTableViewDataSource, NSTableViewDelegate {
  var window: NSWindow!
  let said = NSTextField(labelWithString: "Press ⌥F, or f, then a label's letters. j, k, d, u, gg and G scroll. Esc leaves the field.")
  let rows = ["Inbox", "Drafts", "Sent", "Archive", "Trash"]

  func applicationDidFinishLaunching(_ n: Notification) {
    Hints.shared.install()
    FieldEscape.shared.install()

    window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 480), styleMask: [.titled, .closable, .resizable],
                      backing: .buffered, defer: false)
    window.title = "VimYourApp"

    let buttons = NSStackView(views: ["New", "Reply", "Forward"].map { NSButton(title: $0, target: self, action: #selector(pressed(_:))) })
    let check = NSButton(checkboxWithTitle: "Flagged", target: self, action: #selector(pressed(_:)))
    let field = NSTextField(string: "")
    field.placeholderString = "Search"
    let swiftUI = NSHostingView(rootView: Toggle("A SwiftUI toggle", isOn: .constant(true)).padding(4))

    let table = NSTableView()
    table.addTableColumn(NSTableColumn(identifier: .init("name")))
    table.headerView = nil
    table.dataSource = self; table.delegate = self
    let mailboxes = NSScrollView()
    mailboxes.documentView = table; mailboxes.hasVerticalScroller = true
    mailboxes.heightAnchor.constraint(equalToConstant: 150).isActive = true

    let materials: [Hints.Style.Material] = [.glass, .solid]
    let shapes: [Hints.Style.Shape] = [.capsule, .roundedRectangle(cornerRadius: 5), .roundedRectangle(cornerRadius: 0)]
    let colours: [NSColor] = [.controlAccentColor, .systemYellow, .systemPink, .darkGray,
                              NSColor(srgbRed: 0.1, green: 0.15, blue: 0.4, alpha: 1)]
    let alphabets = [Hints.defaultAlphabet, "aoeuidhtns"]
    let look = NSStackView(views: [
      menu(["Glass", "Solid"]) { Hints.shared.style.material = materials[$0] },
      menu(["Capsule", "Rounded", "Square"]) { Hints.shared.style.shape = shapes[$0] },
      menu(["Accent colour", "Yellow", "Pink", "Graphite", "Navy"]) { i in Hints.shared.tone = { colours[i] } },
      menu(alphabets) { Hints.shared.alphabet = alphabets[$0] },
    ])

    let stack = NSStackView(views: [look, buttons, check, field, swiftUI, mailboxes, said])
    stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 14
    stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
    let text = NSTextView.scrollableTextView()
    if let t = text.documentView as? NSTextView {
      t.isEditable = false
      t.font = .systemFont(ofSize: 14)
      t.textContainerInset = NSSize(width: 12, height: 12)
      t.string = (1...300).map { "Line \($0). j and k move a step, d and u half the view, the space bar nearly all of it, gg and G to the ends." }
        .joined(separator: "\n")
    }
    text.widthAnchor.constraint(equalToConstant: 380).isActive = true
    ScrollKeys.shared.shouldScroll = { $0 === text }
    ScrollKeys.shared.install()

    let both = NSStackView(views: [stack, text])
    both.alignment = .top
    window.contentView = both
    window.center()
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(nil)
    NSApp.activate()
  }

  private var chosen: [NSPopUpButton: (Int) -> Void] = [:]
  private func menu(_ items: [String], _ set: @escaping (Int) -> Void) -> NSPopUpButton {
    let p = NSPopUpButton(frame: .zero, pullsDown: false)
    p.addItems(withTitles: items)
    p.target = self; p.action = #selector(chose(menu:))
    chosen[p] = set
    return p
  }
  @objc func chose(menu p: NSPopUpButton) { chosen[p]?(p.indexOfSelectedItem) }

  @objc func pressed(_ sender: NSButton) { said.stringValue = "Pressed \(sender.title)." }

  func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    NSTextField(labelWithString: rows[row])
  }
  func tableViewSelectionDidChange(_ n: Notification) {
    if let t = n.object as? NSTableView, t.selectedRow >= 0 { said.stringValue = "Chose \(rows[t.selectedRow])." }
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let demo = Demo()
app.delegate = demo
app.setActivationPolicy(.regular)
app.run()
#endif
