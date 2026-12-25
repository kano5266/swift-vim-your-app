#if os(macOS)
import AppKit
import SwiftUI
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

/// Counts a control's actions; a menu counts as it opens, and is let go at once.
final class Counter: NSObject, NSMenuDelegate {
  var n = 0
  @objc func act(_ sender: Any?) { n += 1 }
  func menuWillOpen(_ menu: NSMenu) {
    n += 1
    menu.perform(#selector(NSMenu.cancelTracking), with: nil, afterDelay: 0, inModes: [.eventTracking, .common])
  }
}

struct SwiftUISwitch: View {
  let count: Counter
  @State var on = false
  var body: some View { Toggle("Switch", isOn: $on).toggleStyle(.switch).onChange(of: on) { count.act(nil) } }
}

/// Has the window's keys, and keeps what reaches it.
final class KeyTaker: NSView {
  var got: [String] = []
  override var acceptsFirstResponder: Bool { true }
  override func keyDown(with e: NSEvent) { got.append(e.charactersIgnoringModifiers ?? "") }
}

/// Through the app, so the key monitors see it before the window does.
@MainActor func send(_ k: String, code: UInt16 = 0, to w: NSWindow) {
  NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: w.windowNumber, context: nil, characters: k, charactersIgnoringModifiers: k,
                                   isARepeat: false, keyCode: code)!)
}

/// Lets the main queue run what a press put on it: a test holds the main actor until it awaits.
func settle() async { try? await Task.sleep(for: .milliseconds(100)) }

/// Pressing a checkbox ends the main run loop (macOS 27.3), and a test's process with it, exit 0 and the rest not run; an
/// app's own loop goes on. Not started from the main queue, which would then wait for the app to end.
@MainActor func runAsAnApp() {
  guard !NSApplication.shared.isRunning else { return }
  CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) { MainActor.assumeIsolated { NSApp.run() } }
}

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

    /* in a window on screen, as only there does a click press too: put outside every display */
    @Test(arguments: ["push", "checkbox", "radio", "NSSwitch", "segment", "pop-up", "pull-down", "stepper", "SwiftUI switch"])
    func aControlIsPressedOnce(_ name: String) async {
      runAsAnApp()
      let count = Counter(), act = #selector(Counter.act(_:))
      func button(_ type: NSButton.ButtonType) -> NSButton {
        let b = NSButton(title: name, target: count, action: act)
        b.setButtonType(type)
        return b
      }
      let v: NSView
      switch name {
      case "push": v = button(.momentaryPushIn)
      case "checkbox": v = button(.switch)
      case "radio": v = button(.radio)
      case "NSSwitch": let s = NSSwitch(); s.target = count; s.action = act; v = s
      case "segment": v = NSSegmentedControl(labels: ["a", "b"], trackingMode: .selectOne, target: count, action: act)
      case "pop-up", "pull-down":
        let p = NSPopUpButton(frame: .zero, pullsDown: name == "pull-down")
        p.addItems(withTitles: ["a", "b"]); p.menu?.delegate = count; v = p
      case "stepper": let s = NSStepper(); s.target = count; s.action = act; v = s
      default: v = NSHostingView(rootView: SwiftUISwitch(count: count))
      }
      let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
      w.isReleasedWhenClosed = false
      v.frame = NSRect(origin: NSPoint(x: 20, y: 20), size: v.fittingSize)
      w.contentView?.addSubview(v)
      w.setFrameOrigin(NSPoint(x: -20000, y: -20000))
      w.orderFrontRegardless(); w.makeKey()
      defer { w.orderOut(nil) }
      await settle()
      Hints.shared.open(over: w)
      guard let label = Hints.shared.shown.last?.label else { Issue.record("no label on \(name)"); return }
      for c in label { Hints.shared.type(c) }
      /* a menu takes 200 ms to open on a busy Mac */
      for _ in 0..<50 where count.n == 0 { await settle() }
      await settle(); await settle()
      #expect(count.n == 1)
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

    /* the app hands a key only to a window on screen and asked to be key: put outside every display */
    @Test func keysTypedOnTheLabelsReachNothingElse() async {
      let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
      w.isReleasedWhenClosed = false
      let view = KeyTaker(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
      w.contentView = view
      w.setFrameOrigin(NSPoint(x: -20000, y: -20000))
      w.orderFrontRegardless(); w.makeKey(); w.makeFirstResponder(view)
      defer { w.orderOut(nil) }
      var pressed = 0
      Hints.shared.windowSources = [{ w in (0..<3).map { i in
        Hints.Target(frame: w.convertToScreen(NSRect(x: 20 + i * 80, y: 100, width: 40, height: 20)), kind: .control) { _ in pressed += 1 }
      } }]
      defer { Hints.shared.windowSources = [] }
      func got(_ k: String, code: UInt16 = 0) -> [String] { view.got = []; send(k, code: code, to: w); return view.got }
      #expect(got("d") == ["d"], "with no labels, a key is the view's")

      Hints.shared.open(over: w)
      #expect(Hints.shared.shown.map(\.label) == ["a", "d", "s"])
      for k in ["j", "k", "h", "l", "u", "g", "G", " ", "1"] { #expect(got(k) == [], "\(k), which begins no label") }
      #expect(got("\u{7f}", code: 51) == [], "Backspace")
      #expect(Hints.shared.isOpen)
      #expect(got("\u{1b}", code: 53) == [], "Esc")
      #expect(!Hints.shared.isOpen)

      Hints.shared.open(over: w)
      #expect(got("d") == [], "a label's last letter")
      #expect(!Hints.shared.isOpen)
      await settle()
      #expect(pressed == 1)
      #expect(got("d") == ["d"], "the labels gone, a key is the view's again")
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
#endif
