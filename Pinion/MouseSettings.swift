import Foundation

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

    func reporting(for control: UInt16) -> Reporting {
        let swipes = control == Control.gestureButton && !(self.swipes ?? [:]).isEmpty
        return Reporting(diverted: buttons[control] != nil || swipes, rawMotion: swipes)
    }

    static func load(for device: String) -> MouseSettings {
        guard let data = UserDefaults.standard.data(forKey: key(device)),
              let settings = try? JSONDecoder().decode(MouseSettings.self, from: data) else { return MouseSettings() }
        return settings
    }

    func save(for device: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.key(device))
    }

    private static func key(_ device: String) -> String { "settings.\(device)" }
}
