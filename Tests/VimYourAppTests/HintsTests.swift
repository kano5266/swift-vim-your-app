import AppKit
import Testing
@testable import VimYourApp

/// A window never ordered in, its controls laid out by hand.
final class Bench: NSObject, NSTableViewDataSource, NSTableViewDelegate {
  let window: NSWindow
  var pressed: [String] = []
  let field = NSTextField(string: "")
  let table = NSTableView()

  init(rows: Int = 0) {
    window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 500, height: 400), styleMask: [.titled, .resizable],
                      backing: .buffered, defer: false)
    super.init()
    window.isReleasedWhenClosed = false
    let content = NSView(frame: window.contentLayoutRect)
    window.contentView = content
    for (i, title) in ["One", "Two", "Three"].enumerated() {
      let b = NSButton(title: title, target: self, action: #selector(press(_:)))
      b.frame = NSRect(x: 20 + i * 110, y: 340, width: 100, height: 30)
      content.addSubview(b)
    }
    field.frame = NSRect(x: 20, y: 290, width: 200, height: 24)
    content.addSubview(field)
    if rows > 0 {
      table.addTableColumn(NSTableColumn(identifier: .init("name")))
      table.headerView = nil
      table.dataSource = self; table.delegate = self
      let scroll = NSScrollView(frame: NSRect(x: 20, y: 20, width: 300, height: 200))
      scroll.documentView = table
      content.addSubview(scroll)
      self.rows = rows
      table.reloadData()
    }
    content.layoutSubtreeIfNeeded()
  }
  private var rows = 0
  @objc func press(_ b: NSButton) { pressed.append(b.title) }
  func numberOfRows(in tableView: NSTableView) -> Int { rows }
  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    NSTextField(labelWithString: "Row \(row)")
  }
}

/// Lets the main queue run what a press put on it: a test holds the main actor until it awaits.
func settle() async { try? await Task.sleep(for: .milliseconds(100)) }

/// One at a time, every suite: the tests share the app's one set of labels and keys, and a test waiting on the main
/// queue would let another's run in between.
@MainActor @Suite(.serialized) struct AllTests {}

extension AllTests {
  @MainActor @Suite struct HintsTests {
    init() { _ = NSApplication.shared; Hints.shared.close(); Hints.shared.isEnabled = { _ in true } }

    @Test func labelsAreVimiumsAndNoneIsAnotherPrefix() {
      #expect(Hints.labels(3) == ["a", "d", "s"])
      for n in [1, 14, 15, 60, 300] {
        let l = Hints.labels(n)
        #expect(l.count == n)
        #expect(Set(l).count == n)
        #expect(!l.contains { a in l.contains { b in a != b && b.hasPrefix(a) } })
        #expect(l.allSatisfy { $0.allSatisfy(Hints.defaultAlphabet.contains) })
      }
      #expect(Hints.labels(14).allSatisfy { $0.count == 1 })
      #expect(Hints.labels(15).contains { $0.count == 2 })
    }

    @Test func findsTheButtonsAndTheField() {
      let b = Bench()
      Hints.shared.open(over: b.window)
      defer { Hints.shared.close() }
      let kinds = Hints.shared.shown.map(\.target.kind)
      #expect(kinds.filter { $0 == .control }.count == 3)
      #expect(kinds.filter { $0 == .field }.count == 1)
      #expect(Hints.shared.isOpen)
    }

    @Test func typingALabelPressesItsButton() async {
      let b = Bench()
      Hints.shared.open(over: b.window)
      guard let two = Hints.shared.shown.first(where: { $0.target.name == "Two" }) else {
        Issue.record("no label on Two: \(Hints.shared.shown.map(\.target.name))"); return
      }
      for c in two.label { Hints.shared.type(c) }
      #expect(!Hints.shared.isOpen)
      await settle()
      #expect(b.pressed == ["Two"])
    }

    /* focus is taken only in a window on screen: this one is put far outside every display, never made key */
    @Test func aFieldIsFocused() async {
      let b = Bench()
      b.window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
      b.window.orderFrontRegardless()
      defer { b.window.orderOut(nil) }
      Hints.shared.open(over: b.window)
      guard let field = Hints.shared.shown.first(where: { $0.target.kind == .field }) else { Issue.record("no field"); return }
      for c in field.label { Hints.shared.type(c) }
      await settle()
      #expect(b.window.firstResponder === b.field.currentEditor(), "first responder: \(String(describing: b.window.firstResponder)), editor: \(String(describing: b.field.currentEditor()))")
    }

    @Test func aRowIsChosen() async {
      let b = Bench(rows: 4)
      Hints.shared.open(over: b.window)
      let rows = Hints.shared.shown.filter { $0.target.kind == .row }
      #expect(rows.count == 4)
      guard let third = rows.first(where: { $0.target.name == "row 2" }) else { Issue.record("no row 2: \(rows.map(\.target.name))"); return }
      for c in third.label { Hints.shared.type(c) }
      await settle()
      #expect(b.table.selectedRow == 2)
    }

    @Test func aLetterNoLabelBeginsWithIsIgnored() {
      let b = Bench()
      Hints.shared.open(over: b.window)
      defer { Hints.shared.close() }
      let used = Set(Hints.shared.shown.map { $0.label.first! })
      guard let unused = Hints.defaultAlphabet.first(where: { !used.contains($0) }) else { return }
      Hints.shared.type(unused)
      #expect(Hints.shared.isOpen)
      #expect(b.pressed.isEmpty)
    }

    @Test func anAppsOwnTargetsAreLabelled() async {
      let b = Bench()
      var hit = false
      Hints.shared.windowSources = [{ w in [Hints.Target(frame: w.convertToScreen(NSRect(x: 400, y: 100, width: 40, height: 40)), kind: .control, name: "mine") { _ in hit = true }] }]
      defer { Hints.shared.windowSources = [] }
      Hints.shared.open(over: b.window)
      guard let mine = Hints.shared.shown.first(where: { $0.target.name == "mine" }) else { Issue.record("no label on the app's own target"); return }
      for c in mine.label { Hints.shared.type(c) }
      await settle()
      #expect(hit)
    }

    /* SwiftUI's elements, asked for as the labels open, are let go only once they close */
    @Test func openingAgainReplacesTheLabels() async {
      let b = Bench()
      Hints.shared.open(over: b.window)
      Hints.shared.open(over: b.window)
      defer { Hints.shared.close() }
      #expect(b.window.contentView!.superview!.subviews.filter { $0 is HintsView }.count == 1)
      await settle()
      #expect(NSApp.accessibilityAttributeValue(.init(rawValue: "AXEnhancedUserInterface")) as? Bool == true)
    }

    @Test func onlyAnEditedTextTakesLetters() {
      let t = NSTextView()
      #expect(Hints.takesLetters(t))
      t.isEditable = false
      #expect(!Hints.takesLetters(t))
      #expect(!Hints.takesLetters(NSButton()))
    }

    @Test func turnedOffItDoesNotOpen() {
      Hints.shared.isEnabled = { _ in false }
      Hints.shared.toggle()
      #expect(!Hints.shared.isOpen)
    }

    @Test func anAppsOwnLettersMakeTheLabels() async {
      let b = Bench()
      Hints.shared.alphabet = "aoeu"
      defer { Hints.shared.alphabet = Hints.defaultAlphabet }
      Hints.shared.open(over: b.window)
      #expect(Hints.shared.shown.allSatisfy { $0.label.allSatisfy("aoeu".contains) })
      guard let one = Hints.shared.shown.first(where: { $0.target.name == "One" }) else { Issue.record("no label on One"); return }
      for c in one.label { Hints.shared.type(c) }
      await settle()
      #expect(b.pressed == ["One"])
    }

    @Test func lettersAreLowercaseOnceEachAndTwoAtLeast() {
      #expect(Hints.letters("AbB c1") == ["a", "b", "c"])
      #expect(Hints.letters("aaa") == Array(Hints.defaultAlphabet))
      #expect(Hints.letters("") == Array(Hints.defaultAlphabet))
    }

    @Test func eachLookOpensAndPresses() async {
      defer { Hints.shared.style = .init() }
      for material in [Hints.Style.Material.glass, .solid] {
        for shape in [Hints.Style.Shape.capsule, .roundedRectangle(cornerRadius: 4)] {
          let b = Bench()
          Hints.shared.style = .init(material: material, shape: shape)
          Hints.shared.open(over: b.window)
          guard let three = Hints.shared.shown.first(where: { $0.target.name == "Three" }) else { Issue.record("no label on Three"); return }
          for c in three.label { Hints.shared.type(c) }
          await settle()
          #expect(b.pressed == ["Three"], "\(material), \(shape)")
        }
      }
    }

    @Test func lettersStandOutOnTheirGround() {
      #expect(HintsView.ink(on: NSColor(srgbRed: 0.1, green: 0.15, blue: 0.4, alpha: 1)) == .white)
      #expect(HintsView.ink(on: .black) == .white)
      #expect(HintsView.ink(on: NSColor(srgbRed: 1, green: 0.85, blue: 0.2, alpha: 1)) == HintsView.dark)
      #expect(HintsView.ink(on: .white) == HintsView.dark)
    }
  }
}
