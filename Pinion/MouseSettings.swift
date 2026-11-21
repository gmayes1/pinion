import Foundation

struct MouseSettings: Codable, Equatable {
    var dpi: Int?
    var smartShift: SmartShiftSetting?
    var wheelInverted: Bool?
    var thumbwheelInverted: Bool?
    var buttons: [UInt16: ButtonAction] = [:]

    struct SmartShiftSetting: Codable, Equatable {
        var enabled: Bool
        var threshold: Int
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
