import Foundation
import os

struct MouseSettings: Codable, Equatable {
    var dpi: Int?
    var smartShift: SmartShiftSetting?
    var wheelInverted: Bool?
    var thumbwheelInverted: Bool?
    var buttons: [UInt16: ButtonAction] = [:]
    var swipes: [SwipeDirection: ButtonAction]?
    var smoothScrolling: Bool?
    var scrollSpeed: Double?

    struct SmartShiftSetting: Codable, Equatable {
        var enabled: Bool
        var threshold: Int
    }

    struct Reporting: Equatable {
        var diverted: Bool
        var rawMotion: Bool
    }

    private static let log = Logger(subsystem: "com.maderastudios.pinion", category: "settings")

    func reporting(for control: UInt16) -> Reporting {
        let swipes = control == Control.gestureButton && !(self.swipes ?? [:]).isEmpty
        return Reporting(diverted: buttons[control] != nil || swipes, rawMotion: swipes)
    }

    static func load(for device: String) -> MouseSettings {
        guard let data = UserDefaults.standard.data(forKey: key(device)) else { return MouseSettings() }
        do {
            return try JSONDecoder().decode(MouseSettings.self, from: data)
        } catch {
            log.error(
                "settings for \(device, privacy: .public) could not be read, using defaults: \(String(describing: error), privacy: .public)"
            )
            return MouseSettings()
        }
    }

    func save(for device: String) {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(self), forKey: Self.key(device))
        } catch {
            Self.log.error(
                "settings for \(device, privacy: .public) could not be saved: \(String(describing: error), privacy: .public)"
            )
        }
    }

    private static func key(_ device: String) -> String { "settings.\(device)" }
}

extension SmartShift {
    init(_ setting: MouseSettings.SmartShiftSetting) {
        self.init(freeSpin: false, threshold: setting.enabled ? UInt8(clamping: setting.threshold) : Self.alwaysRatchet)
    }
}
