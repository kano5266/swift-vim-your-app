#if os(iOS)
import SwiftUI
import UIKit

extension CGRect {
  var centerPoint: CGPoint { CGPoint(x: midX, y: midY) }
}

@MainActor final class HintsView: UIView {
  let model = HintLabelsModel()
  private let host: UIHostingController<HintLabels>
  private let places: [(label: String, target: Hints.Target)]
  private var scrolling: [NSKeyValueObservation] = []
  private let touched = DismissOnTouch()
  var typed = "" { didSet { refresh() } }

  init(_ window: UIWindow, in parent: UIView, _ places: [(String, Hints.Target)], _ style: Hints.Style, _ tone: UIColor) {
    self.places = places
    host = UIHostingController(rootView: HintLabels(model: model))
    super.init(frame: window.bounds)
    isUserInteractionEnabled = false
    accessibilityElementsHidden = true
    model.style = style
    model.tone = Color(uiColor: tone)
    var white: CGFloat = 0
    tone.getWhite(&white, alpha: nil)
    model.ink = style.tint != nil ? .primary : white > 0.55 ? .black : .white
    host.safeAreaRegions = []
    host.view.backgroundColor = .clear
    host.view.frame = bounds
    addSubview(host.view)
    parent.addSubview(self)
    parent.addGestureRecognizer(touched)
    refresh()
    NotificationCenter.default.addObserver(self, selector: #selector(dismiss), name: UIWindow.didResignKeyNotification, object: window)
    watch(window)
  }

  required init?(coder: NSCoder) { nil }
  @objc private func dismiss() { Hints.shared.close() }
  override func removeFromSuperview() {
    superview?.removeGestureRecognizer(touched)
    super.removeFromSuperview()
  }
  /* a trackpad's scroll makes no touch */
  private func watch(_ view: UIView) {
    guard !view.isHidden, view.alpha >= 0.01 else { return }
    if let scroll = view as? UIScrollView {
      scrolling.append(scroll.observe(\.contentOffset, options: [.old, .new]) { _, change in
        guard change.oldValue != change.newValue else { return }
        MainActor.assumeIsolated { Hints.shared.close() }
      })
    }
    view.subviews.forEach(watch)
  }

  private func refresh() {
    let font = UIFont.preferredFont(forTextStyle: .callout)
    let height = ceil(font.lineHeight) + 6
    model.labels = places.filter { $0.label.hasPrefix(typed) }.map { label, target in
      let text = label.uppercased()
      let width = max(height, ceil((text as NSString).size(withAttributes: [.font: font]).width) + 16)
      let x = target.frame.minX - 6
      let y = target.frame.minY + (target.kind == .row ? 3 : -7)
      return HintLabel(id: label, typed: String(text.prefix(typed.count)), rest: String(text.dropFirst(typed.count)),
                       frame: CGRect(x: max(2, min(x, bounds.width - width - 2)),
                                     y: max(2, min(y, bounds.height - height - 2)), width: width, height: height))
    }
  }
}

@MainActor private final class Marker: UIView {
  var action: ((Bool) -> Void)?
  var name = ""
}

private struct HintMarker: UIViewRepresentable {
  let name: String
  let action: (Bool) -> Void
  @Environment(\.isEnabled) var enabled
  func makeUIView(context: Context) -> Marker {
    let marker = Marker()
    marker.isUserInteractionEnabled = false
    return marker
  }
  func updateUIView(_ marker: Marker, context: Context) {
    marker.name = name
    marker.action = enabled ? action : nil
  }
}

public extension View {
  /// Gives a SwiftUI control a label: `action` is what its label does, told whether ⇧ was held on the last letter.
  func hintTarget(_ name: String, perform action: @escaping (Bool) -> Void) -> some View {
    background(HintMarker(name: name, action: action))
  }
}

extension UIView {
  @MainActor fileprivate func visibleFrame(in window: UIWindow) -> CGRect? {
    guard self.window === window, bounds.width >= 2, bounds.height >= 2 else { return nil }
    let rect = convert(bounds, to: window)
    var ancestor: UIView? = self
    while let view = ancestor {
      if view.isHidden || view.alpha < 0.01 || (!view.isUserInteractionEnabled && !(view is Marker)) { return nil }
      if view.clipsToBounds && !view.convert(view.bounds, to: window).contains(rect.centerPoint) { return nil }
      ancestor = view.superview
    }
    guard window.bounds.contains(rect.centerPoint) else { return nil }
    return rect
  }
}

extension Hints {
  func find(in window: UIWindow) -> [Target] {
    var result: [Target] = []
    func walk(_ view: UIView) {
      guard !view.isHidden, view.alpha >= 0.01, result.count < 400 else { return }
      if view.clipsToBounds && !window.bounds.intersects(view.convert(view.bounds, to: window)) { return }
      for source in sources {
        if let custom = source(view) { result += custom; return }
      }
      if let frame = view.visibleFrame(in: window) {
        if let marker = view as? Marker, marker.action != nil {
          let name = marker.name
          result.append(Target(frame: frame, kind: .control, name: name) { [weak marker, weak window] shift in
            guard let marker, let window, window.isKeyWindow, marker.name == name,
                  marker.visibleFrame(in: window) == frame else { return }
            marker.action?(shift)
          })
          return
        }
        if let control = view as? UIControl, control.isEnabled, control.canPress || control is UISegmentedControl,
           control.isHit(at: frame.centerPoint, in: window) {
          let name = control.accessibilityLabel ?? ""
          func add(_ part: CGRect, _ press: @escaping (UIControl) -> Void) {
            result.append(Target(frame: part, kind: control is UITextField ? .field : .control, name: name) { [weak control, weak window] _ in
              guard let control, let window, window.isKeyWindow, control.isEnabled, control.visibleFrame(in: window) == frame,
                    control.isHit(at: part.centerPoint, in: window) else { return }
              press(control)
            })
          }
          if let segments = control as? UISegmentedControl {
            for (i, part) in segments.parts where segments.isEnabledForSegment(at: i) {
              add(segments.convert(part, to: window)) { ($0 as? UISegmentedControl)?.choose(i) }
            }
          } else {
            add(frame) { $0.press() }
          }
          return
        }
      }
      for child in view.subviews { walk(child) }
    }
    walk(window)
    /* a SwiftUI button may be a control as well as its marker, which comes first */
    var places = Set<[Int]>()
    return result.filter {
      places.insert([$0.frame.minX, $0.frame.minY, $0.frame.width, $0.frame.height].map { Int($0.rounded()) }).inserted
    }
  }

  /// Whether letters typed are the responder's own: a text being edited, or a web page, whose scripts may take them.
  static func takesLetters(_ responder: UIResponder?) -> Bool {
    if let text = responder as? UITextView { return text.isEditable }
    if let web = NSClassFromString("WKWebView") {
      var view = responder as? UIView
      while let v = view { if v.isKind(of: web) { return true }; view = v.superview }
    }
    /* a PDF page with text selected is a text input, and not editable */
    if #available(iOS 18, *), let input = responder as? any UITextInput { return input.isEditable ?? true }
    return responder is UIKeyInput
  }
}

/// A menu open over a window. UIKit lets no one choose an item or open a submenu, so an item's action is run and the menu
/// closed, and a submenu takes the menu's place.
@MainActor struct OpenMenu {
  private let interaction: UIContextMenuInteraction
  private let menu: UIMenu
  private let list: UICollectionView
  /// The view the menu is in, over the window's others.
  let container: UIView

  init?(in window: UIWindow) {
    guard window.rootViewController?.presentedViewController != nil else { return nil }
    var found: (UIContextMenuInteraction, UIMenu)?
    func walk(_ view: UIView) {
      for case let interaction as UIContextMenuInteraction in view.interactions {
        interaction.updateVisibleMenu { found = (interaction, $0); return $0 }
      }
      view.subviews.forEach(walk)
    }
    walk(window)
    guard let found else { return nil }
    (interaction, menu) = found
    /* the list a submenu took the place of stays a moment, clear */
    func lists(_ view: UIView) -> [UICollectionView] {
      view.alpha < 0.01 ? [] : ((view as? UICollectionView).map { [$0] } ?? []) + view.subviews.flatMap(lists)
    }
    guard let container = window.subviews.last(where: { $0 !== window.rootViewController?.view && !($0 is HintsView) && !lists($0).isEmpty }),
          let list = lists(container).last else { return nil }
    self.container = container; self.list = list
  }

  func close() { interaction.dismissMenu() }

  func targets(in window: UIWindow) -> [Hints.Target] {
    func items(_ menu: UIMenu) -> [UIMenuElement] {
      menu.children.flatMap { ($0 as? UIMenu).flatMap { $0.options.contains(.displayInline) ? items($0) : nil } ?? [$0] }
    }
    func texts(_ view: UIView) -> [String] { ((view as? UILabel)?.text.map { [$0] } ?? []) + view.subviews.flatMap(texts) }
    var left = items(menu)
    let cells = list.indexPathsForVisibleItems.sorted().compactMap(list.cellForItem(at:))
    return cells.compactMap { cell in
      let shown = texts(cell)
      guard let i = left.firstIndex(where: { shown.contains($0.title) }) else { return nil }
      let item = left.remove(at: i)
      guard let frame = cell.visibleFrame(in: window) else { return nil }
      if let action = item as? UIAction, !action.attributes.contains(.disabled) {
        return Hints.Target(frame: frame, kind: .row, name: action.title) { [interaction, weak view = interaction.view] _ in
          if !action.attributes.contains(.keepsMenuPresented) { interaction.dismissMenu() }
          action.performWithSender(view, target: nil)
        }
      }
      if let submenu = item as? UIMenu {
        return Hints.Target(frame: frame, kind: .row, name: submenu.title) { [interaction] _ in interaction.updateVisibleMenu { _ in submenu } }
      }
      return nil
    }
  }
}

/* a press sends the one event a finger's does: UIKit sends the primary action with it, and flips a toggle button, but
   leaves a switch and a segmented control as they were (27.3) */
private extension UIControl {
  var canPress: Bool {
    switch self {
    case is UITextField, is UISwitch: return true
    case is UISlider, is UIStepper, is UIPageControl: return false
    case let button as UIButton where button.changesSelectionAsPrimaryAction || (button.showsMenuAsPrimaryAction && button.menu != nil): return true
    default: return !allControlEvents.intersection([.touchUpInside, .primaryActionTriggered]).isEmpty
    }
  }
  func isHit(at point: CGPoint, in window: UIWindow) -> Bool {
    window.hitTest(point, with: nil)?.isDescendant(of: self) == true
  }
  func press() {
    switch self {
    case is UITextField:
      becomeFirstResponder()
    case let toggle as UISwitch:
      toggle.setOn(!toggle.isOn, animated: true)
      sendActions(for: .valueChanged)
    case let button as UIButton where button.showsMenuAsPrimaryAction:
      button.performPrimaryAction()
    default:
      sendActions(for: self is UIButton || allControlEvents.contains(.touchUpInside) ? .touchUpInside : .primaryActionTriggered)
    }
  }
}

private extension UISegmentedControl {
  /* those with no width of their own share what is left */
  var parts: [(Int, CGRect)] {
    let widths = (0..<numberOfSegments).map(widthForSegment(at:))
    let share = max(0, bounds.width - widths.reduce(0, +)) / CGFloat(max(1, widths.filter { $0 == 0 }.count))
    var x = bounds.minX
    let mirrored = effectiveUserInterfaceLayoutDirection == .rightToLeft
    return widths.enumerated().map { i, own in
      let width = own == 0 ? share : own
      defer { x += width }
      return (i, CGRect(x: mirrored ? bounds.maxX - (x - bounds.minX) - width : x, y: bounds.minY, width: width, height: bounds.height))
    }
  }
  func choose(_ i: Int) {
    guard i < numberOfSegments, isEnabledForSegment(at: i), isMomentary || i != selectedSegmentIndex else { return }
    selectedSegmentIndex = i
    if let action = actionForSegment(at: i) { sendAction(action) }
    sendActions(for: .valueChanged)
    if isMomentary { selectedSegmentIndex = Self.noSegment }
  }
}

private final class DismissOnTouch: UIGestureRecognizer {
  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    state = .failed
    Hints.shared.close()
  }
}

/// Holds an app's screen and takes the keys for it: `Hints`, `ScrollKeys` and `FieldEscape`.
@MainActor public final class KeyboardHost: UIViewController {
  private weak var focus: UIView?
  public let content: UIViewController
  public init(_ content: UIViewController) {
    self.content = content
    super.init(nibName: nil, bundle: nil)
  }
  required init?(coder: NSCoder) { nil }

  public override func viewDidLoad() {
    super.viewDidLoad()
    addChild(content)
    content.view.frame = view.bounds
    content.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(content.view)
    content.didMove(toParent: self)
  }

  public override var childForStatusBarStyle: UIViewController? { content }
  public override var childForStatusBarHidden: UIViewController? { content }
  public override var childForHomeIndicatorAutoHidden: UIViewController? { content }
  public override var childForScreenEdgesDeferringSystemGestures: UIViewController? { content }
  public override var childViewControllerForPointerLock: UIViewController? { content }
  public override var supportedInterfaceOrientations: UIInterfaceOrientationMask { content.supportedInterfaceOrientations }

  public override var canBecomeFirstResponder: Bool { true }
  public override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    if responder == nil { becomeFirstResponder() }
  }

  private var responder: UIView? {
    if let focus, focus.isFirstResponder, focus.window === view.window { return focus }
    func find(_ view: UIView) -> UIView? {
      if view.isFirstResponder { return view }
      for child in view.subviews {
        if let found = find(child) { return found }
      }
      return nil
    }
    focus = view.window.flatMap(find)
    return focus
  }

  public override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
    Hints.shared.close()
    super.viewWillTransition(to: size, with: coordinator)
  }
  public override func viewWillDisappear(_ animated: Bool) {
    Hints.shared.close()
    super.viewWillDisappear(animated)
  }

  private static func command(_ input: String, _ flags: UIKeyModifierFlags = []) -> UIKeyCommand {
    let command = UIKeyCommand(input: input, modifierFlags: flags, action: #selector(handle(_:)))
    command.wantsPriorityOverSystemBehavior = true
    return command
  }
  private static let closed = [command(UIKeyCommand.inputEscape), command("f", .alternate), command("g", .shift), command(" ", .shift)]
    + "fjkhldug ".map { command(String($0)) }
  /* the labels take every key: one with no command here would go on to the app's views */
  private static let named = [UIKeyCommand.inputEscape, UIKeyCommand.inputDelete, UIKeyCommand.inputUpArrow, UIKeyCommand.inputDownArrow,
                              UIKeyCommand.inputLeftArrow, UIKeyCommand.inputRightArrow, UIKeyCommand.inputPageUp,
                              UIKeyCommand.inputPageDown, UIKeyCommand.inputHome, UIKeyCommand.inputEnd, "\r", "\t"]
  private static let typed = (0x20...0x7e).map { String(UnicodeScalar(UInt8($0))) }.filter { $0 == $0.lowercased() }
  private static let open = [command("f", .alternate)] + (named + typed).flatMap { [command($0), command($0, .shift)] }

  public override var keyCommands: [UIKeyCommand]? {
    guard Hints.shared.isOpen else { return Self.closed }
    let others = Hints.letters(Hints.shared.alphabet).map(String.init).filter { !Self.typed.contains($0) }
    return Self.open + others.flatMap { [Self.command($0), Self.command($0, .shift)] }
  }

  public override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
    guard action == #selector(handle(_:)), let command = sender as? UIKeyCommand else {
      return super.canPerformAction(action, withSender: sender)
    }
    return accepts(command)
  }

  private func accepts(_ command: UIKeyCommand) -> Bool {
    guard let window = viewIfLoaded?.window, window.isKeyWindow else { return false }
    if window.rootViewController?.presentedViewController != nil {
      return (Hints.shared.isOpen || command.input == "f" || command.input == UIKeyCommand.inputEscape) && OpenMenu(in: window) != nil
    }
    if Hints.shared.isOpen { return true }
    if command.modifierFlags.contains(.alternate) { return Hints.shared.isEnabled(window) }
    let current = isFirstResponder ? nil : responder
    if command.input == UIKeyCommand.inputEscape { return FieldEscape.shared.canLeave(current, in: window) }
    if Hints.takesLetters(current) || (command.input == " " && current is UIControl) { return false }
    if command.input == "f" { return Hints.shared.isEnabled(window) && Hints.shared.bareKey() }
    return ScrollKeys.shared.takes(command.input ?? "", in: window, focus: current)
  }

  @objc func handle(_ command: UIKeyCommand) {
    guard let window = view.window, let input = command.input, accepts(command) else { return }
    let hints = Hints.shared
    let shifted = command.modifierFlags.contains(.shift)
    if input != "g" || hints.isOpen { ScrollKeys.shared.cancelPrefix() }
    if input == UIKeyCommand.inputEscape {
      if hints.isOpen { hints.close() }
      else if let menu = OpenMenu(in: window) { menu.close() }
      else if responder?.resignFirstResponder() == true { becomeFirstResponder() }
    } else if hints.isOpen {
      if command.modifierFlags.contains(.alternate) { hints.close() }
      else if input == UIKeyCommand.inputDelete { hints.backspace() }
      else if input.count == 1, let c = input.lowercased().first { hints.type(c, shift: shifted) }
    } else if input == "f" {
      hints.open(over: window)
    } else {
      ScrollKeys.shared.move(input, shifted: shifted, in: window, focus: responder)
    }
  }
}
#endif
