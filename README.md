# Pinion

A menu bar app for macOS 27 that configures Logitech mice over HID++ 2.0 through CoreHID, without Logi Options+.

- DPI, SmartShift and its threshold, and battery level in the menu bar (the percentage shows once it falls to 20%).
- Smooth scrolling, and reversing the scroll wheel and thumb wheel separately.
- Button remapping: Mission Control, app windows, Show Desktop, switching desktops, back and forward, tabs, Spotlight, screenshots and a pointer finder. The gesture button supports hold-and-swipe.
- Show clicks: an animation at the pointer on every click, for presenting.
- Open at login.

Scrolling and shortcuts are sent as synthetic events, so Pinion asks for Accessibility permission.

## Build

Requires Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

    xcodegen generate
    open Pinion.xcodeproj

Set your own team in `project.yml` (`DEVELOPMENT_TEAM`) before signing.

## License

MIT
