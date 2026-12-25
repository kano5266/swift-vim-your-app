# VimYourApp

[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fkano5266%2Fswift-vim-your-app%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/kano5266/swift-vim-your-app)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fkano5266%2Fswift-vim-your-app%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/kano5266/swift-vim-your-app)

Vimium's keys for your own Mac, iPad or iPhone app, in Swift: labels to press anything with the keyboard, j, k, gg and G to scroll, and Esc to leave a text field. Vimium does this for Chrome, Vimari for Safari and Vimac for the whole Mac; VimYourApp does it inside your app.

![f shows labels on the buttons, the contents rows and the links of a PDF; typing one presses it](Media/labels-in-proof.gif)

The labels in [Proof](https://github.com/kano5266/proof), a PDF reader built on them: f, then a contents row's letters, then f again and a link's. The paper is [*Chain-of-Thought Prompting Elicits Reasoning in Large Language Models*](https://arxiv.org/abs/2201.11903) by Jason Wei and others, under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

On Mac, press ⌥F and a short label appears on everything in the window that can be pressed: buttons, check boxes, pop-up menus, links, text fields and the rows of a list. Type a label's letters and that thing is pressed. Press j and k and the window scrolls. Your app's users can then reach any control and read anything without the mouse.

- **In your app, not system-wide.** Apps such as Vimac, Homerow and Shortcat work on other apps' windows from outside, and ask for the Accessibility permission to do it. VimYourApp runs entirely inside your app.
- **AppKit and SwiftUI on Mac.** What can be pressed is found in the accessibility tree, and what scrolls is any `NSScrollView`, SwiftUI's `ScrollView` and `List` included, with no code in each view.
- **Vimium's labels.** The same alphabet and the same way of making labels, none of which is the start of another, so a label is pressed the moment it is complete.
- **Your look.** Liquid Glass or solid, a capsule or a rounded rectangle, in your app's colour, with the letters your users reach most easily.

## Requirements

macOS 14 or iOS 17.4 or later, and Swift 6.2 (Xcode 26). The labels are glass from macOS 26 and iOS 26, and solid before them. Its tests pass on macOS 15, 26 and 27; GitHub has no macOS 14 machine to run them on. iPhone and iPad are new in 0.2: their tests run in the iOS 26 simulator, and they were tried on an iPad with a Magic Keyboard and iPadOS 27, not on an iPhone.

## Install

```swift
.package(url: "https://github.com/kano5266/swift-vim-your-app", from: "0.2.1"),
```

Then add `"VimYourApp"` to your target's dependencies.

## iPhone and iPad

Put your screen in a `KeyboardHost`. It takes the keys for the whole screen.

```swift
import UIKit
import VimYourApp

window.rootViewController = KeyboardHost(screen)
window.makeKeyAndVisible()
```

With SwiftUI, the screen is a `UIHostingController`. In a SwiftUI scene, return the host from a `UIViewControllerRepresentable`.

| Key | Does |
|---|---|
| f, ⌥F | opens the labels; f only when no text is being edited |
| a label's letters | press it; Backspace takes a letter back, and Esc, ⌥F, a touch or a scroll closes the labels |
| j k h l, d u, Space, gg G | scroll, as [on the Mac](#scrolling); a list scrolls and keeps its selection |
| Esc | leaves a one-line text field; a search field with text keeps it |

While the labels are open every key is theirs, but for the ⌘ shortcuts. With a menu open, f labels its items, a submenu's label opens it, and Esc closes the menu. While a sheet is up the keys are the sheet's.

**What gets a label by itself:** UIKit's buttons, menu buttons, switches, segmented controls and text fields, and any other `UIControl` with a touch-up-inside or primary action. SwiftUI's text fields, switches, segmented pickers and menus are UIKit's underneath, so they do too. A slider, a stepper or a page control has no label of its own, and neither has a list's row.

**SwiftUI's buttons and rows** are drawn without a control, so give each its label, and do in it what a touch does:

```swift
Button("Open", action: open)
    .hintTarget("Open") { shifted in
        if shifted { openInNewTab() } else { open() }
    }
```

A thing you draw yourself is labelled through `Hints.shared.sources`, asked of each view, or `windowSources`, asked once a window. Give its rectangle in the window's coordinates, and check in `press` that it is still there.

`ScrollKeys.shared.shouldScroll` chooses which scroll views the keys move, `Hints.shared.bareKey` turns f off and leaves ⌥F, and `isEnabled` on each of the three parts chooses the windows.

## Mac

```swift
import VimYourApp

Hints.shared.install()         // ⌥F, and f when no text has the keys, open the labels
ScrollKeys.shared.install()    // j, k, gg, G and the rest scroll
FieldEscape.shared.install()   // Esc leaves a text field, so the keys above work again
```

The three are separate, so an app can take any of them. The labels and the scrolling keys leave the keys alone while a text is being edited or a web page has them.

## Labels

Esc, ⌥F, a click or any ⌘ key closes the labels again.

To put them in a menu, call `Hints.shared.toggle()` from the item's action. To let users turn them off, or to keep them to some windows, give them your rule:

```swift
Hints.shared.isEnabled = { _ in UserDefaults.standard.bool(forKey: "keyboardHints") }
Hints.shared.bareKey = { false }                 // only ⌥F, if your app's own keys take f
```

### Look

```swift
Hints.shared.style = .init(material: .solid, shape: .roundedRectangle(cornerRadius: 4))
Hints.shared.tone = { .systemYellow }
Hints.shared.alphabet = "aoeuidhtns"             // Dvorak's home row
```

- `style.material`: `.glass` (the default) or `.solid`. Glass needs macOS 26; before it, `.glass` is drawn solid.
- `style.shape`: `.capsule` (the default) or `.roundedRectangle(cornerRadius:)`.
- `tone`: the labels' colour, the system accent colour by default. Glass is lightened until dark letters read on it. Solid is drawn in the colour as given, with white or dark letters, whichever contrasts more.
- `alphabet`: the letters labels are made of, those easiest to reach first, as the first are used for the shortest labels. Vimium's `sadfjklewcmpgh` by default; an alphabet of fewer than two different letters is ignored.

### What the tree does not hold

Some things can be pressed but are not in the accessibility tree, such as check boxes a text view draws itself, or the links on a PDF's pages. Give them to the labels as targets:

```swift
// asked of each view as the window is walked; nil when the view has none of its own
Hints.shared.sources.append { view in
  (view as? MyTextView)?.boxes.map { box in
    Hints.Target(frame: box.screenFrame, kind: .control) { _ in box.toggle() }
  }
}

// asked once a window, as the labels open
Hints.shared.windowSources.append { window in myLinks(in: window) }
```

A target's frame is in screen coordinates, as AppKit gives them.

### Rows

A row of an `NSTableView` or `NSOutlineView` is chosen as if clicked, and the list gets the keys. Two settings help where a list changes while the labels are shown:

- `follow`: asked as a row's label is drawn, it returns where that row's item will be at the press, for a list that reorders as you type.
- `shifted`: a second action for a row, run when ⇧ is held on the label's last letter, such as opening it in a new tab.

## Scrolling

| Key | Scrolls |
| --- | --- |
| j, k | a step down, up (60 points) |
| h, l | a step left, right |
| d, u | half the view down, up |
| space, ⇧space | nearly the whole view down, up |
| gg, G | to the top, to the end |

What scrolls is the scroll view around what has the keys. When that is nothing, or nothing that scrolls the key's way, it is the largest scroll view in the window that does and that the keys may move, as Vimium chooses.

In a list that has the keys, j and k move the selection instead, h and l collapse and expand an outline's rows, and gg and G choose the first and last row. Rows whose names start with those letters are then reached by f rather than by typing their first letter.

A step cuts straight to its place, as the arrow keys do in Preview, so what is drawn stays sharp. Longer moves glide in at most 0.2 s, so the eye keeps its line; gg and G jump.

Usually only one view of a window should move with the keys, its main one. Name it, and the others keep their own keys:

```swift
ScrollKeys.shared.shouldScroll = { $0 === reader.enclosingScrollView }   // the main view alone
ScrollKeys.shared.isEnabled = { $0 is ReaderWindow }                    // only in some windows
ScrollKeys.shared.step = 40
```

With a view left out, the key goes on as if the scrolling keys were not there, unless a view around it is allowed. A list is the one difference: with the keys, any list moves its selection by j, k, gg and G, so f, a row's label, then j and k work in every list. Its other letters stay its own: in a sidebar's list left out, d chooses the row whose name starts with d.

## Text fields

Once a text field has the keys, f and j type letters. Esc gives the keys back to the window, as it leaves an input in Vimium: the field is left, its text kept, and f and j work again.

Esc keeps its usual meaning where it has one: in a sheet or a panel it is still Cancel, and a search field with text is cleared first, as macOS does, and left on the next Esc. A text view, such as an editor, keeps its Esc too.

`FieldEscape` is a separate install because an app may give Esc a job in its own fields, such as closing a find bar. Install it where Esc has none, or keep it to some windows:

```swift
FieldEscape.shared.isEnabled = { $0 is ReaderWindow }
```

## Try it

```sh
swift run VimYourAppDemo
```

opens a window of buttons, a field, a SwiftUI toggle, a list and a long text to try the labels and the keys on, with pop-up menus for the look.

An open pop-up menu is run by macOS itself, which keeps the keys from the app: in one, ↑, ↓, an item's first letter, Return and Esc work as always, j and k do not.

## Test

```sh
swift test
```

builds real windows of AppKit controls, presses them through their labels, scrolls them with the keys, and leaves their fields by Esc.

The iPhone and iPad tests need an app around them, which this script makes. It runs them on the simulator whose UDID it is given, else on the Mac through Catalyst:

```sh
Tests/ios.sh "$UDID"
```

## Licence

MIT. See [LICENSE](LICENSE).

The labels' alphabet and how they are made, the scrolling keys, their step and how what scrolls is chosen come from Vimium (Phil Crosby, Ilya Sukhar and others), also MIT; its notice is in [THIRD-PARTY-NOTICES](THIRD-PARTY-NOTICES). Which roles count as pressable follows JUMP's list, and a row is labelled only when nothing inside it is, as Vimac does.
