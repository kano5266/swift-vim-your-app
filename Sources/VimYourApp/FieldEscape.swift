#if os(macOS)
/* Esc leaves a one-line text field, as it leaves an input in Vimium, so the keys are the window's again: the labels'
   f and the scrolling keys. Not in a sheet or a panel, where Esc is Cancel, nor in a search field with text, which Esc
   clears first */
import AppKit

@MainActor public final class FieldEscape {
  public static let shared = FieldEscape()

  /// Whether Esc leaves a text field in a window: an app's own setting, or its choice of windows. Sheets and panels never.
  public var isEnabled: (NSWindow) -> Bool = { _ in true }

  private var installed: Any?

  /// Taken before the field, as `Hints.install()` is.
  public func install() {
    guard installed == nil else { return }
    installed = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
      guard let self, e.keyCode == 53, e.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
            let w = e.window, w === NSApp.keyWindow, self.leave(in: w) else { return e }
      return nil
    }
  }

  /// Whether the field was left.
  func leave(in w: NSWindow) -> Bool {
    guard isEnabled(w), !(w is NSPanel), w.sheetParent == nil, w.attachedSheet == nil, !Hints.shared.isOpen,
          let editor = w.firstResponder as? NSTextView, editor.isFieldEditor,
          let field = editor.delegate as? NSTextField else { return false }
    if let search = field as? NSSearchField, !search.stringValue.isEmpty { return false }
    return w.makeFirstResponder(nil)
  }
}
#endif
#if os(iOS)
import UIKit

@MainActor public final class FieldEscape {
  public static let shared = FieldEscape()
  public var isEnabled: (UIWindow) -> Bool = { _ in true }

  func canLeave(_ responder: UIResponder?, in window: UIWindow) -> Bool {
    guard let field = responder as? UITextField, field.window === window,
          field.markedTextRange == nil, isEnabled(window) else { return false }
    return !(field is UISearchTextField) || !field.hasText
  }
}
#endif
