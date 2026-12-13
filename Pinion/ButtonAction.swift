import AppKit
import CoreGraphics

nonisolated struct MissingEventAccess: Error {}

enum ButtonAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case findPointer
    case missionControl
    case appWindows
    case showDesktop
    case desktopLeft
    case desktopRight
    case back
    case forward
    case previousTab
    case nextTab
    case spotlight
    case screenshot

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "Default"
        case .findPointer: "Find my pointer"
        case .missionControl: "Mission Control"
        case .appWindows: "App windows"
        case .showDesktop: "Show desktop"
        case .desktopLeft: "Desktop on the left"
        case .desktopRight: "Desktop on the right"
        case .back: "Back"
        case .forward: "Forward"
        case .previousTab: "Previous tab"
        case .nextTab: "Next tab"
        case .spotlight: "Spotlight"
        case .screenshot: "Screenshot"
        }
    }

    private var shortcut: (key: CGKeyCode, flags: CGEventFlags)? {
        switch self {
        case .back: (0x21, .maskCommand)
        case .forward: (0x1E, .maskCommand)
        case .previousTab: (0x30, [.maskControl, .maskShift])
        case .nextTab: (0x30, .maskControl)
        case .spotlight: (0x31, .maskCommand)
        case .screenshot: (0x17, [.maskCommand, .maskShift])
        case .desktopLeft: (0x7B, [.maskControl, .maskSecondaryFn])
        case .desktopRight: (0x7C, [.maskControl, .maskSecondaryFn])
        case .system, .findPointer, .missionControl, .appWindows, .showDesktop: nil
        }
    }

    var needsEventAccess: Bool { shortcut != nil }

    func perform() throws(MissingEventAccess) {
        switch self {
        case .system:
            return
        case .findPointer:
            PointerFinder.shared.show()
        case .missionControl:
            openMissionControl([])
        case .appWindows:
            openMissionControl(["2"])
        case .showDesktop:
            openMissionControl(["1"])
        case .back, .forward, .previousTab, .nextTab, .spotlight, .screenshot, .desktopLeft, .desktopRight:
            guard let shortcut else { return }
            guard CGPreflightPostEventAccess() else { throw MissingEventAccess() }
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: shortcut.key, keyDown: down)
                event?.flags = shortcut.flags
                event?.post(tap: .cghidEventTap)
            }
        }
    }

    private func openMissionControl(_ arguments: [String]) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = arguments
        configuration.activates = false
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(
            at: URL(filePath: "/System/Applications/Mission Control.app"), configuration: configuration)
    }
}
