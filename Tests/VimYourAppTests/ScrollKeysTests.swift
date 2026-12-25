#if os(macOS)
import AppKit
import Testing
@testable import VimYourApp

final class Tall: NSView {
  let flip: Bool
  init(_ size: NSSize, flipped: Bool = true) { flip = flipped; super.init(frame: NSRect(origin: .zero, size: size)) }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { flip }
  override var acceptsFirstResponder: Bool { true }
}

/// A window never ordered in, so the keys move at once: a narrow scroll view at the left, a wide one at the right.
final class Scrolls: NSObject, NSTableViewDataSource, NSTableViewDelegate {
  let window: NSWindow
  let narrow = NSScrollView(frame: NSRect(x: 10, y: 10, width: 120, height: 380))
  let wide = NSScrollView(frame: NSRect(x: 140, y: 10, width: 350, height: 380))
  let narrowDoc = Tall(NSSize(width: 120, height: 2000))
  let table = NSTableView()

  private let rows: Int

  init(flipped: Bool = true, list: Bool = false, rows: Int = 40) {
    self.rows = rows
    window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 500, height: 400), styleMask: [.titled, .resizable],
                      backing: .buffered, defer: false)
    super.init()
    window.isReleasedWhenClosed = false
    let content = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 400))
    window.contentView = content
    if list {
      table.addTableColumn(NSTableColumn(identifier: .init("name")))
      table.headerView = nil
      table.dataSource = self; table.delegate = self
      narrow.documentView = table
      table.reloadData()
    } else {
      narrow.documentView = narrowDoc
    }
    wide.documentView = Tall(NSSize(width: 350, height: 3000), flipped: flipped)
    content.addSubview(narrow); content.addSubview(wide)
  }
  var y: CGFloat { wide.contentView.bounds.origin.y }
  var end: CGFloat { wide.documentView!.frame.height - wide.contentView.bounds.height }

  func numberOfRows(in tableView: NSTableView) -> Int { rows }
  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    NSTextField(labelWithString: "Row \(row)")
  }
}

@discardableResult func press(_ k: String, in w: NSWindow, shift: Bool = false) -> Bool {
  let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? .shift : [], timestamp: 0,
                           windowNumber: w.windowNumber, context: nil, characters: k, charactersIgnoringModifiers: k,
                           isARepeat: false, keyCode: 0)!
  return ScrollKeys.shared.key(e, in: w)
}

extension AllTests {
  @MainActor @Suite struct ScrollKeysTests {
    init() { _ = NSApplication.shared; Hints.shared.close(); ScrollKeys.shared.isEnabled = { _ in true }; ScrollKeys.shared.shouldScroll = { _ in true }
      ScrollKeys.shared.pendingG = false
    }

    @Test func jAndKStepTheLargestScrollView() {
      let s = Scrolls()
      #expect(press("j", in: s.window))
      #expect(s.y == 60)
      #expect(s.narrow.contentView.bounds.origin.y == 0)
      press("j", in: s.window); press("k", in: s.window)
      #expect(s.y == 60)
      press("k", in: s.window); press("k", in: s.window)
      #expect(s.y == 0)
    }

    @Test func ggAndGGoToTheTopAndTheEnd() {
      let s = Scrolls()
      press("G", in: s.window, shift: true)
      #expect(s.y == s.end)
      #expect(press("g", in: s.window))
      #expect(s.y == s.end, "a lone g waits for the second")
      press("g", in: s.window)
      #expect(s.y == 0)
      press("g", in: s.window); press("j", in: s.window); press("g", in: s.window)
      #expect(s.y == 60, "g, then another key, then g is no gg")
    }

    /* a document not flipped has its top at the largest y */
    @Test func anUnflippedDocumentScrollsTheSameWay() {
      let s = Scrolls(flipped: false)
      press("g", in: s.window); press("g", in: s.window)
      #expect(s.y == s.end)
      press("j", in: s.window)
      #expect(s.y == s.end - 60)
      press("G", in: s.window, shift: true)
      #expect(s.y == 0)
    }

    @Test func aKeyMovesAViewThatScrollsItsWay() {
      let s = Scrolls()
      s.wide.documentView = Tall(NSSize(width: 3000, height: s.wide.contentView.bounds.height))
      press("j", in: s.window)
      #expect(s.narrow.contentView.bounds.origin.y == 60)
      press("l", in: s.window)
      #expect(s.wide.contentView.bounds.origin == NSPoint(x: 60, y: 0))
    }

    @Test func dAndUMoveHalfTheViewAndSpaceNearlyAll() {
      let s = Scrolls()
      let h = s.wide.contentView.frame.height
      press("d", in: s.window)
      #expect(s.y == h / 2)
      press("u", in: s.window)
      #expect(s.y == 0)
      press(" ", in: s.window)
      #expect(abs(s.y - h * 0.9) < 0.5)
      press(" ", in: s.window, shift: true)
      #expect(s.y == 0)
    }

    @Test func theScrollViewAroundWhatHasTheKeysScrolls() {
      let s = Scrolls()
      #expect(s.window.makeFirstResponder(s.narrowDoc))
      press("j", in: s.window)
      #expect(s.narrow.contentView.bounds.origin.y == 60)
      #expect(s.y == 0)
    }

    @Test func aListMovesItsSelection() {
      let s = Scrolls(list: true)
      #expect(s.window.makeFirstResponder(s.table))
      press("j", in: s.window)
      press("j", in: s.window)
      #expect(s.table.selectedRow == 1)
      press("k", in: s.window)
      #expect(s.table.selectedRow == 0)
      press("G", in: s.window, shift: true)
      #expect(s.table.selectedRow == 39)
      press("g", in: s.window); press("g", in: s.window)
      #expect(s.table.selectedRow == 0)
      #expect(s.y == 0, "the list's keys stay in the list")
    }

    @Test func anEmptyListTakesGAndGG() {
      let s = Scrolls(list: true, rows: 0)
      #expect(s.window.makeFirstResponder(s.table))
      #expect(press("G", in: s.window, shift: true))
      #expect(press("g", in: s.window) && press("g", in: s.window))
      #expect(s.table.selectedRow == -1)
    }

    @Test func anEditedTextIsLeftAlone() {
      let s = Scrolls()
      let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
      s.window.contentView!.addSubview(text)
      #expect(s.window.makeFirstResponder(text))
      #expect(!press("j", in: s.window))
      text.isEditable = false
      #expect(press("j", in: s.window), "a text only read scrolls")
    }

    @Test func turnedOffOrWithNothingToScrollNothingIsTaken() {
      let s = Scrolls()
      ScrollKeys.shared.isEnabled = { _ in false }
      #expect(!press("j", in: s.window))
      ScrollKeys.shared.isEnabled = { _ in true }
      let bare = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
      bare.isReleasedWhenClosed = false
      bare.contentView = NSView()
      #expect(!press("j", in: bare))
      #expect(!press("g", in: bare))
    }

    @Test func anAppChoosesItsWindows() {
      let on = Scrolls(), off = Scrolls()
      ScrollKeys.shared.isEnabled = { $0 === on.window }
      defer { ScrollKeys.shared.isEnabled = { _ in true } }
      #expect(press("j", in: on.window))
      #expect(!press("j", in: off.window))
      #expect(on.y == 60 && off.y == 0)
    }

    @Test func onlyTheViewsAllowedMove() {
      let s = Scrolls()
      ScrollKeys.shared.shouldScroll = { $0 === s.narrow }
      defer { ScrollKeys.shared.shouldScroll = { _ in true } }
      press("j", in: s.window)
      #expect(s.narrow.contentView.bounds.origin.y == 60, "the allowed one, though the other is larger")
      #expect(s.y == 0)
    }

    @Test func aListLeftOutMovesItsSelectionAndKeepsItsOtherKeys() {
      let s = Scrolls(list: true)
      ScrollKeys.shared.shouldScroll = { $0 !== s.narrow }
      defer { ScrollKeys.shared.shouldScroll = { _ in true } }
      #expect(s.window.makeFirstResponder(s.table))
      #expect(press("j", in: s.window) && press("j", in: s.window))
      #expect(s.table.selectedRow == 1)
      #expect(press("G", in: s.window, shift: true))
      #expect(s.table.selectedRow == 39)
      #expect(!press("d", in: s.window), "a letter of its own: the row it begins")
      #expect(!press(" ", in: s.window))
      s.window.makeFirstResponder(nil)
      #expect(press("j", in: s.window), "the other scroll view still moves")
      #expect(s.y == 60)
    }

    @Test func whileTheLabelsAreOpenTheirLettersWin() {
      let b = Bench()
      let s = Scrolls()
      Hints.shared.open(over: b.window)
      defer { Hints.shared.close() }
      #expect(!press("j", in: s.window))
    }
  }
}
#endif
