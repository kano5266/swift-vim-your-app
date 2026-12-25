#if os(macOS)
import AppKit
import Testing
@testable import VimYourApp

/* a field takes the keys only in a window on screen: these are put far outside every display, never made key */
@MainActor func shown<W: NSWindow>(_ w: W) -> W {
  w.isReleasedWhenClosed = false
  w.setFrameOrigin(NSPoint(x: -20000, y: -20000))
  w.orderFrontRegardless()
  return w
}

@MainActor func editing(_ field: NSTextField, in w: NSWindow) -> Bool {
  w.makeFirstResponder(field) && w.firstResponder === field.currentEditor()
}

extension AllTests {
  @MainActor @Suite struct FieldEscapeTests {
    init() { _ = NSApplication.shared; Hints.shared.close(); FieldEscape.shared.isEnabled = { _ in true } }

    @Test func escLeavesAField() {
      let b = Bench()
      _ = shown(b.window)
      defer { b.window.orderOut(nil) }
      #expect(editing(b.field, in: b.window))
      #expect(FieldEscape.shared.leave(in: b.window))
      #expect(b.window.firstResponder === b.window)
    }

    @Test func aSearchFieldIsClearedFirst() {
      let w = shown(NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: [.titled], backing: .buffered, defer: false))
      defer { w.orderOut(nil) }
      let search = NSSearchField(frame: NSRect(x: 20, y: 40, width: 200, height: 24))
      w.contentView!.addSubview(search)
      search.stringValue = "inbox"
      #expect(editing(search, in: w))
      #expect(!FieldEscape.shared.leave(in: w))
      search.stringValue = ""
      #expect(FieldEscape.shared.leave(in: w))
    }

    @Test func aPanelKeepsEscForCancel() {
      let p = shown(NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: [.titled], backing: .buffered, defer: false))
      defer { p.orderOut(nil) }
      let field = NSTextField(frame: NSRect(x: 20, y: 40, width: 200, height: 24))
      p.contentView!.addSubview(field)
      #expect(editing(field, in: p))
      #expect(!FieldEscape.shared.leave(in: p))
    }

    @Test func aTextViewAndATurnedOffWindowKeepEsc() {
      let b = Bench()
      _ = shown(b.window)
      defer { b.window.orderOut(nil) }
      let text = NSTextView(frame: NSRect(x: 300, y: 20, width: 150, height: 100))
      b.window.contentView!.addSubview(text)
      #expect(b.window.makeFirstResponder(text))
      #expect(!FieldEscape.shared.leave(in: b.window), "an editor's Esc is its own")
      #expect(editing(b.field, in: b.window))
      FieldEscape.shared.isEnabled = { _ in false }
      #expect(!FieldEscape.shared.leave(in: b.window))
    }
  }
}
#endif
