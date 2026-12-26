---
version: alpha
name: Pinion
description: "A menu bar panel for a mouse. System controls in one short column."
spacing:
  panel-margin: 16px
---

# Pinion design

Pinion is a menu bar icon and one panel. It should look like part of macOS, so it uses system controls and colors and defines none of its own.

This file takes Apple's [Human Interface Guidelines: Layout](https://developer.apple.com/design/human-interface-guidelines/layout), as revised on 9 September 2026, and settles what it means for Pinion. Read it before changing anything people see. If it and Apple's page disagree, Apple's page wins: fix this file in the same change.

## Structure

- `MenuBarIcon` is a template image: the mouse, a bolt while charging, and the percentage only when the battery is low.
- `MousePanel` is 340 pt wide and as tall as its content. The order is device name and battery, then Pointer, Scrolling and Buttons in a grouped `Form`, then the footer.
- A control appears only when the mouse supports it, and a dependent slider appears under the switch that turns it on.
- `PointerFinder` draws over the whole screen, never takes clicks, and shows a still ring with Reduce Motion on.

## Part by part

| Part | What leads | Rule |
|---|---|---|
| Menu bar icon | The mouse | A number appears only when the battery is low, because a number that is always there stops being read |
| Header | The mouse's name, then its state in words | Battery at the trailing edge. It turns red at 10% and always shows the number |
| Pointer | Speed | First, because it is what people change most |
| Scrolling | SmartShift, then smooth scrolling, then direction | A slider sits under the switch that turns it on, and leaves with it |
| Buttons | One menu per button, in the order they sit on the mouse | The gesture button's four swipes come straight after its tap |
| Footer | A permission that's missing, then an error, then Show Clicks | Open at Login at leading, Quit at trailing |

- **Problems come before preferences.** If the receiver is missing or the mouse is asleep, the header says what to do and the sections leave. Don't show controls that can't work.
- **Hide what the mouse can't do.** Don't gray it out: the person can't add a thumb wheel.
- **One column, 340 pt wide.** A new control is a row in one of the three sections. A fourth section means the panel is doing too much.
- **The panel hangs from the menu bar**, so its footer is always on screen and may hold Quit. An ordinary window may not put controls at its bottom.
- **When it's taller than the display,** the header and footer stay and the form scrolls between them.
- **The system's own controls bring their own glass and colors.** Don't add a background, a tint or a border.
- **Long words:** a label wraps to a second line before its slider or menu shrinks.
- **Right to left:** everything mirrors, except speed and scrolling sliders' meaning: more is always toward the trailing end.
- **`PointerFinder`** draws over everything, so it never takes a click, never stays, and never covers the pointer itself.

**Adding a setting?** Ask whether it changes what the hand feels. If it does, it goes in the section for that part of the mouse. If not, it probably doesn't belong in Pinion.

## Before you finish

1. Open the panel with a full-featured mouse, a basic one, one asleep, and no receiver.
2. Open it on the smallest display with the gesture button's swipes showing.
3. Try German and Arabic.
4. `PinionTests/SnapshotTests.swift` holds pictures of the icon and the pointer animation. Update them on purpose, never just to make a test pass.
5. When you fix a known gap, delete it from the list below. When you leave a new one, add it.

## Known gaps

Found by reading the code on 25 December 2026. Not yet fixed. Line numbers will drift.

- The panel's scrolling is off (`Pinion/MousePanel.swift:19`) and its height follows its content. The scrolling form described above is not built yet, so a mouse with many buttons on a short display could run past the bottom of the screen. This hasn't been tried.
- The panel's width is fixed (`Pinion/MousePanel.swift:25`), as are the value columns (`Pinion/MousePanel.swift:202`, `Pinion/MousePanel.swift:226`). Long translations and larger text haven't been checked.
