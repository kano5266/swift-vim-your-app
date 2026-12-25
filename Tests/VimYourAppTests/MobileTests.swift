#if os(iOS)
import PDFKit
import SwiftUI
import Testing
import UIKit
@testable import VimYourApp

/// A window with a `KeyboardHost`, in the app Tests/ios.sh makes, given keys as UIKit gives them: the command for the key, if the host takes it.
@MainActor final class Screen {
  let window: UIWindow
  let host: KeyboardHost
  var root: UIView { host.content.view }

  init(_ content: UIViewController = UIViewController()) {
    window = UIWindow(windowScene: UIApplication.shared.connectedScenes.first as! UIWindowScene)
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 800)
    host = KeyboardHost(content)
    window.rootViewController = host
    window.makeKeyAndVisible()
    window.layoutIfNeeded()
    host.becomeFirstResponder()
  }
  func end() {
    Hints.shared.close()
    Hints.shared.alphabet = Hints.defaultAlphabet
    Hints.shared.bareKey = { true }
    ScrollKeys.shared.shouldScroll = { _ in true }
    window.isHidden = true
    window.rootViewController = nil
  }
  /// Waits up to five seconds, as a simulator may be slow.
  func wait(_ done: () -> Bool) async throws {
    for _ in 0..<100 where !done() { try await Task.sleep(for: .milliseconds(50)) }
  }
  @discardableResult func key(_ input: String, _ flags: UIKeyModifierFlags = []) -> Bool {
    guard let command = host.keyCommands?.first(where: { $0.input == input && $0.modifierFlags == flags }),
          host.canPerformAction(command.action!, withSender: command) else { return false }
    _ = host.perform(command.action!, with: command)
    return true
  }
  func add<V: UIView>(_ view: V, _ frame: CGRect) -> V {
    view.frame = frame
    root.addSubview(view)
    window.layoutIfNeeded()
    return view
  }
  func scroll(_ frame: CGRect, _ content: CGSize) -> UIScrollView {
    let s = add(UIScrollView(), frame)
    s.contentInsetAdjustmentBehavior = .never
    s.contentSize = content
    return s
  }
  /// Opens the labels and types the one numbered `i`, in reading order.
  func press(_ i: Int = 0) async throws {
    #expect(key("f"))
    try #require(Hints.shared.shown.count > i, "labels: \(Hints.shared.shown.map(\.target.name))")
    for c in Hints.shared.shown[i].label { key(String(c)) }
    try await Task.sleep(for: .milliseconds(100))
  }
}

final class MenuButton: UIButton {
  var opened = 0
  override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration,
                                       animator: (any UIContextMenuInteractionAnimating)?) {
    opened += 1
    super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
  }
}

@MainActor @Suite(.serialized) struct MobileTests {
  let place = CGRect(x: 40, y: 80, width: 160, height: 44)

  /* ---------- the labels ---------- */

  @Test func aButtonIsPressedOnceAndNotWhenDisabled() async throws {
    let s = Screen(); defer { s.end() }
    var presses = 0
    let b = s.add(UIButton(primaryAction: UIAction(title: "Press") { _ in presses += 1 }), place)
    try await s.press()
    #expect(presses == 1)
    #expect(s.key("f"))
    b.isEnabled = false
    s.key("a")
    try await Task.sleep(for: .milliseconds(50))
    #expect(presses == 1)
  }

  /* a finger on a button sends both */
  @Test func eachHandlerIsCalledOnce() async throws {
    let s = Screen(); defer { s.end() }
    var told: [String] = []
    func press(_ c: UIControl, _ events: [String: UIControl.Event]) async throws -> [String] {
      told = []
      for (name, e) in events { c.addAction(UIAction { _ in told.append(name) }, for: e) }
      _ = s.add(c, CGRect(x: 40, y: 80, width: 60, height: 31))
      try await s.press()
      c.removeFromSuperview()
      return told.sorted()
    }
    #expect(try await press(UIButton(type: .system), ["touch": .touchUpInside, "primary": .primaryActionTriggered]) == ["primary", "touch"])
    #expect(try await press(UISwitch(), ["value": .valueChanged, "primary": .primaryActionTriggered]) == ["primary", "value"])
    #expect(try await press(UIControl(), ["touch": .touchUpInside]) == ["touch"])
    #expect(try await press(UIControl(), ["primary": .primaryActionTriggered]) == ["primary"])
  }

  @Test func disabledHiddenAndCoveredControlsHaveNoLabel() {
    let s = Screen(); defer { s.end() }
    let buttons = (0..<4).map { s.add(UIButton(primaryAction: UIAction { _ in }), CGRect(x: 40, y: 80 + 60 * $0, width: 100, height: 44)) }
    buttons[1].isEnabled = false
    buttons[2].isHidden = true
    s.root.addSubview(UIView(frame: buttons[3].frame))
    s.key("f")
    #expect(Hints.shared.shown.count == 1)
  }

  @Test func aSwitchChanges() async throws {
    let s = Screen(); defer { s.end() }
    var told: [Bool] = []
    for (i, event) in [UIControl.Event.valueChanged, .primaryActionTriggered].enumerated() {
      let w = s.add(UISwitch(), CGRect(x: 40, y: 80 + 60 * i, width: 60, height: 31))
      w.addAction(UIAction { [weak w] _ in told.append(w!.isOn) }, for: event)
      try await s.press(i)
      #expect(w.isOn)
      #expect(told == Array(repeating: true, count: i + 1))
    }
  }

  @Test func aToggleButtonChanges() async throws {
    let s = Screen(); defer { s.end() }
    var told: [Bool] = []
    let b = s.add(UIButton(type: .system), place)
    b.changesSelectionAsPrimaryAction = true
    b.addAction(UIAction { [weak b] _ in told.append(b!.isSelected) }, for: .primaryActionTriggered)
    try await s.press()
    try await s.press()
    #expect(told == [true, false])
  }

  @Test func eachSegmentIsChosen() async throws {
    let s = Screen(); defer { s.end() }
    var told: [String] = []
    let c = UISegmentedControl(frame: .zero, actions: ["a", "b", "c"].map { n in UIAction(title: n) { _ in told.append(n) } })
    c.addAction(UIAction { _ in told.append("changed") }, for: .valueChanged)
    c.setEnabled(false, forSegmentAt: 1)
    _ = s.add(c, place)
    s.key("f")
    let x = Hints.shared.shown.map(\.target.frame.midX)
    #expect(x.count == 2 && x[0] < place.midX && x[1] > place.midX)
    Hints.shared.close()
    try await s.press(1)
    #expect(c.selectedSegmentIndex == 2)
    #expect(told == ["c", "changed"])
  }

  /* Catalyst opens no menu this way */
  #if !targetEnvironment(macCatalyst)
  @Test func aMenuOpens() async throws {
    let s = Screen(); defer { s.end() }
    let b = s.add(MenuButton(type: .system), place)
    b.menu = UIMenu(children: [UIAction(title: "One") { _ in }])
    b.showsMenuAsPrimaryAction = true
    try await s.press()
    try await Task.sleep(for: .milliseconds(500))
    #expect(b.opened == 1)
  }

  @Test func anOpenMenusItemsAreLabelled() async throws {
    let s = Screen(); defer { s.end() }
    var chosen: [String] = []
    func item(_ name: String, _ attributes: UIMenuElement.Attributes = []) -> UIAction {
      UIAction(title: name, attributes: attributes) { _ in chosen.append(name) }
    }
    let b = s.add(MenuButton(type: .system), place)
    b.menu = UIMenu(children: [item("One"), item("Off", .disabled), UIMenu(options: .displayInline, children: [item("Two")]),
                               UIMenu(title: "More", children: [item("Three")])])
    b.showsMenuAsPrimaryAction = true
    func labels(_ due: [String]) async throws {
      try await s.wait { Hints.shared.close(); return s.key("f") && Hints.shared.shown.map(\.target.name) == due }
      #expect(Hints.shared.shown.map(\.target.name) == due)
    }
    func press(_ i: Int) { for c in Hints.shared.shown[i].label { s.key(String(c)) } }
    b.performPrimaryAction()
    try await labels(["One", "Two", "More"])
    press(1)
    try await s.wait { chosen == ["Two"] && s.host.presentedViewController == nil }
    #expect(chosen == ["Two"])

    b.performPrimaryAction()
    try await labels(["One", "Two", "More"])
    press(2)
    try await labels(["Three"])
    press(0)
    try await s.wait { chosen == ["Two", "Three"] && s.host.presentedViewController == nil }
    #expect(chosen == ["Two", "Three"])

    b.performPrimaryAction()
    try await labels(["One", "Two", "More"])
    #expect(s.key(UIKeyCommand.inputEscape))
    #expect(!Hints.shared.isOpen && s.host.presentedViewController != nil, "the first Esc closes the labels")
    #expect(s.key(UIKeyCommand.inputEscape))
    try await s.wait { s.host.presentedViewController == nil }
    #expect(s.host.presentedViewController == nil, "the second, the menu")
  }
  #endif

  @Test func aSheetKeepsItsKeys() async throws {
    let s = Screen(); defer { s.end() }
    _ = s.add(UIButton(primaryAction: UIAction { _ in }), place)
    s.host.present(UIViewController(), animated: false)
    try await s.wait { s.host.presentedViewController != nil }
    for k in ["f", "j", UIKeyCommand.inputEscape] { #expect(!s.key(k)) }
  }

  @Test func aControlSetByPositionHasNoLabel() {
    let s = Screen(); defer { s.end() }
    _ = s.add(UISlider(frame: .zero, primaryAction: UIAction { _ in }), place)
    s.key("f")
    #expect(Hints.shared.shown.isEmpty)
  }

  @Test func everyKeyIsTheLabels() {
    let s = Screen(); defer { s.end() }
    let scroll = s.scroll(CGRect(x: 0, y: 200, width: 390, height: 400), CGSize(width: 390, height: 4000))
    _ = s.add(UIButton(primaryAction: UIAction { _ in }), place)
    s.key("f")
    for k in ["u", "d", "j", "x", " ", "1", "/", "\r", "\t", UIKeyCommand.inputDownArrow, UIKeyCommand.inputPageDown, UIKeyCommand.inputDelete] {
      #expect(s.key(k), "\(k.debugDescription)")
      #expect(s.key(k, .shift), "⇧ \(k.debugDescription)")
    }
    #expect(Hints.shared.isOpen)
    #expect(scroll.contentOffset.y == 0)
    #expect(s.key(UIKeyCommand.inputEscape))
    #expect(!Hints.shared.isOpen)
  }

  @Test func scrollingClosesTheLabels() {
    let s = Screen(); defer { s.end() }
    let scroll = s.scroll(CGRect(x: 0, y: 200, width: 390, height: 400), CGSize(width: 390, height: 4000))
    _ = s.add(UIButton(primaryAction: UIAction { _ in }), place)
    s.key("f")
    #expect(Hints.shared.isOpen)
    scroll.contentOffset.y = 30
    #expect(!Hints.shared.isOpen)
  }

  @Test func optionFOpensAnywhereAndCloses() {
    let s = Screen(); defer { s.end() }
    let field = s.add(UITextField(), place)
    field.becomeFirstResponder()
    #expect(!s.key("f"))
    #expect(s.key("f", .alternate))
    #expect(Hints.shared.isOpen)
    #expect(s.key("f", .alternate))
    #expect(!Hints.shared.isOpen)
    field.resignFirstResponder()
    Hints.shared.bareKey = { false }
    #expect(!s.key("f"))
    #expect(s.key("f", .alternate))
    #expect(Hints.shared.isOpen)
  }

  /* ---------- texts ---------- */

  @Test func aFieldKeepsItsLettersAndEscLeavesIt() async throws {
    let s = Screen(); defer { s.end() }
    _ = s.scroll(CGRect(x: 0, y: 200, width: 390, height: 400), CGSize(width: 390, height: 4000))
    let field = s.add(UITextField(), place)
    try await s.press()
    #expect(field.isFirstResponder)
    for k in ["f", "j", "g", " "] { #expect(!s.key(k)) }
    #expect(s.key(UIKeyCommand.inputEscape))
    #expect(!field.isFirstResponder)
    #expect(s.key("f"))
  }

  @Test func onlyAnEditedTextKeepsItsLetters() {
    let s = Screen(); defer { s.end() }
    let text = s.add(UITextView(), CGRect(x: 0, y: 200, width: 390, height: 400))
    text.contentInsetAdjustmentBehavior = .never
    text.text = String(repeating: "A line to read.\n", count: 200)
    text.layoutIfNeeded()
    text.becomeFirstResponder()
    #expect(text.isFirstResponder)
    for k in ["f", "j"] { #expect(!s.key(k)) }
    text.isEditable = false
    text.becomeFirstResponder()
    let y = text.contentOffset.y
    #expect(s.key("j"))
    #expect(text.contentOffset.y == y + 60)
    #expect(Hints.takesLetters(UITextField()))
    #expect(!Hints.takesLetters(UIButton()))
  }

  @Test func aPDFsSelectionLeavesTheKeys() async throws {
    guard #available(iOS 18, *) else { return }
    let s = Screen(); defer { s.end() }
    let pdf = s.add(PDFView(), CGRect(x: 0, y: 200, width: 390, height: 400)), document = PDFDocument()
    let page = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200)).image { _ in }
    document.insert(try #require(PDFPage(image: page)), at: 0)
    pdf.document = document
    try await Task.sleep(for: .milliseconds(300))
    func inputs(_ v: UIView) -> [UIView] { (v is UIKeyInput ? [v] : []) + v.subviews.flatMap(inputs) }
    #expect(inputs(pdf).allSatisfy { !Hints.takesLetters($0) })
  }

  /* ---------- scrolling ---------- */

  @Test func theScrollKeysMove() async throws {
    let s = Screen(); defer { s.end() }
    let scroll = s.scroll(CGRect(x: 0, y: 200, width: 390, height: 400), CGSize(width: 390, height: 4000))
    s.key("j"); s.key("j"); s.key("k")
    #expect(scroll.contentOffset.y == 60)
    s.key("g"); s.key("f"); s.key("g")
    #expect(scroll.contentOffset.y == 60, "a key between ends gg")
    s.key("g")
    try await s.wait { scroll.contentOffset.y == 0 }
    #expect(scroll.contentOffset.y == 0)
    s.key("g", .shift)
    try await s.wait { scroll.contentOffset.y == 3600 }
    #expect(scroll.contentOffset.y == 3600)
  }

  @Test func pressedQuicklyNoDistanceIsLost() async throws {
    let s = Screen(); defer { s.end() }
    let scroll = s.scroll(CGRect(x: 0, y: 200, width: 390, height: 400), CGSize(width: 390, height: 4000))
    for _ in 0..<3 { s.key("d"); try await Task.sleep(for: .milliseconds(60)) }
    try await s.wait { scroll.contentOffset.y == 600 }
    #expect(scroll.contentOffset.y == 600)
    s.key("u"); s.key("d"); s.key("u")
    try await s.wait { scroll.contentOffset.y == 400 }
    #expect(scroll.contentOffset.y == 400)
  }

  @Test func aKeyMovesAViewThatScrollsItsWay() async throws {
    let s = Screen(); defer { s.end() }
    let across = s.scroll(CGRect(x: 0, y: 0, width: 390, height: 300), CGSize(width: 3000, height: 300))
    let down = s.scroll(CGRect(x: 0, y: 300, width: 390, height: 200), CGSize(width: 390, height: 3000))
    s.key("j"); s.key("l")
    try await s.wait { down.contentOffset.y == 60 && across.contentOffset.x == 60 }
    #expect(down.contentOffset == CGPoint(x: 0, y: 60))
    #expect(across.contentOffset == CGPoint(x: 60, y: 0))
  }

  @Test func withNothingToScrollTheKeysAreTheApps() {
    let s = Screen(); defer { s.end() }
    for k in ["j", "d", "g", " "] { #expect(!s.key(k)) }
    _ = s.scroll(CGRect(x: 0, y: 200, width: 390, height: 400), CGSize(width: 390, height: 4000))
    #expect(s.key("j"))
    ScrollKeys.shared.shouldScroll = { _ in false }
    #expect(!s.key("j"))
  }

  /* ---------- SwiftUI and the host ---------- */

  @Test func swiftUIsControls() async throws {
    struct Controls: View {
      @Binding var on: Bool
      @Binding var pick: Int
      @Binding var pressed: Int
      var body: some View {
        VStack {
          TextField("Type", text: .constant(""))
          Toggle("On", isOn: $on).toggleStyle(.switch)
          Picker("Pick", selection: $pick) { Text("a").tag(0); Text("b").tag(1) }.pickerStyle(.segmented)
          ScrollView {
            LazyVStack {
              ForEach(1...80, id: \.self) { i in
                Button("Row \(i)") { pressed = i }.frame(height: 50).hintTarget("Row \(i)") { _ in pressed = i }
              }
            }
          }.frame(height: 240)
        }
      }
    }
    var on = false, pick = 0, pressed = 0
    let s = Screen(UIHostingController(rootView: Controls(on: Binding(get: { on }, set: { on = $0 }), pick: Binding(get: { pick }, set: { pick = $0 }),
                                                          pressed: Binding(get: { pressed }, set: { pressed = $0 }))))
    defer { s.end() }
    try await Task.sleep(for: .milliseconds(300))
    s.key("f")
    let shown = Hints.shared.shown.map(\.target)
    #expect(shown.filter { $0.kind == .field }.count == 1)
    #expect(shown.filter { $0.name == "Row 2" }.count == 1)
    #expect(!shown.contains { $0.name == "Row 7" })
    let row = try #require(shown.firstIndex { $0.name == "Row 2" })
    Hints.shared.close()
    try await s.press(1); try await s.wait { on }; #expect(on)
    try await s.press(3); try await s.wait { pick == 1 }; #expect(pick == 1)
    try await s.press(row); #expect(pressed == 2)
  }

  @Test func backspaceTakesALetterBack() {
    let s = Screen(); defer { s.end() }
    Hints.shared.alphabet = "as"
    for i in 0..<4 { _ = s.add(UIButton(primaryAction: UIAction { _ in }), CGRect(x: 40, y: 80 + 60 * i, width: 100, height: 44)) }
    s.key("f")
    #expect(Hints.shared.shown.allSatisfy { $0.label.count == 2 })
    s.key("a"); s.key(UIKeyCommand.inputDelete); s.key("s")
    #expect(Hints.shared.isOpen)
    s.key("s")
    #expect(!Hints.shared.isOpen)
  }

  @Test func theHostLeavesTheScreensWishes() {
    final class Wishes: UIViewController {
      override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    }
    let content = Wishes(), host = KeyboardHost(content)
    #expect(host.childForStatusBarStyle === content)
    #expect(host.childForStatusBarHidden === content)
    #expect(host.childForHomeIndicatorAutoHidden === content)
    #expect(host.childForScreenEdgesDeferringSystemGestures === content)
    #expect(host.supportedInterfaceOrientations == .portrait)
  }
}
#endif
