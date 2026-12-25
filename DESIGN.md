---
version: alpha
name: Pinion
description: "A menu bar panel for a mouse. System controls in one short column."
spacing:
  panel-margin: 16px
---

# Pinion design

Pinion is a menu bar icon and one panel. It should look like part of macOS, so it uses system controls and colors and defines none of its own.

Layout follows Apple's [Human Interface Guidelines: Layout](https://developer.apple.com/design/human-interface-guidelines/layout), as revised on 9 September 2026. Read this file before changing anything people see. If it and Apple's page disagree, Apple's page wins: fix this file in the same change.

## Structure

- `MenuBarIcon` is a template image: the mouse, a bolt while charging, and the percentage only when the battery is low.
- `MousePanel` is 340 pt wide and as tall as its content. The order is device name and battery, then Pointer, Scrolling and Buttons in a grouped `Form`, then the footer.
- A control appears only when the mouse supports it, and a dependent slider appears under the switch that turns it on.
- `PointerFinder` draws over the whole screen, never takes clicks, and shows a still ring with Reduce Motion on.

## Layout rules

### Hierarchy

- Put the most important thing near the top and the leading edge. Use leading and trailing, never left and right, so right-to-left languages work.
- Group related items with space first, then a shape or a separator. Align items to each other, and indent to show what belongs to what.
- Show the essentials and let people open the rest. Make it obvious when there is more to see.
- Controls float above content. Set them apart with Liquid Glass and a scroll edge effect, not with a solid or half-transparent bar behind them.
- Let backgrounds and full-screen art run to every edge, under bars and sidebars. Use `backgroundExtensionEffect()` where a sidebar would cover part of a picture.

### Adaptability

- Choose a layout from the size classes and the space available. Never choose it from the device model, the idiom, the screen size or the orientation.
- Handle all four combinations of regular and compact width and height.
- Keep every feature at every size. A smaller size may show less at once, but it can't remove something.
- Keep content and controls inside the safe areas and the system margins. Only backgrounds ignore them.
- Use text styles or `@ScaledMetric` so text follows Dynamic Type. As text grows, side-by-side items stack and rows get taller. Nothing is cut off.
- Scale art to fill without changing its proportions, and keep the important part in view.

### Mac

- Don't put controls or critical information at the bottom of a window. People often move windows so the bottom edge is off the screen.
- Don't draw anything important behind the camera housing.
- Windows resize freely. Give each one a sensible minimum and let its content use the extra space.
- A menu bar panel hangs from the top of the screen, so its footer stays visible and may hold Quit. This doesn't extend to ordinary windows.

## Before you finish

1. Preview the smallest and the largest window or device, in light and dark where both exist.
2. Preview the default, the largest standard and the largest accessibility text sizes.
3. Preview a right-to-left language and a long one, such as Arabic and German.
4. Check that nothing important sits outside the safe area and nothing is cut off.
5. Keep layout arithmetic (columns, minimum widths, breakpoints) in pure functions, so it can be proved for every size instead of sampled. A proof covers the sums. It doesn't replace looking at the screen.
6. When you fix a known gap, delete it from the list below. When you leave a new one, add it.

`PinionTests/SnapshotTests.swift` holds pictures of the icon and the pointer animation. Update them on purpose, never just to make a test pass.

## Known gaps

Found by reading the code on 25 December 2026. Not yet fixed. Line numbers will drift.

- The panel's scrolling is off (`Pinion/MousePanel.swift:19`) and its height follows its content. A mouse with many buttons on a short display could run past the bottom of the screen. This hasn't been tried.
- The panel's width is fixed (`Pinion/MousePanel.swift:25`), as are the value columns (`Pinion/MousePanel.swift:202`, `Pinion/MousePanel.swift:226`). Long translations and larger text haven't been checked.
