import Foundation

nonisolated struct Battery: Sendable, Equatable {
    enum Charging: UInt8, Sendable {
        case discharging = 0, charging, chargingSlowly, full, error
    }

    var percent: Int
    var charging: Charging

    init?(_ message: Message) {
        guard message[0] <= 100 else { return nil }
        percent = Int(message[0])
        charging = Charging(rawValue: message[2]) ?? .error
    }
}

nonisolated struct DPIRange: Sendable, Equatable {
    var values: [Int]

    var minimum: Int { values.first ?? 0 }
    var maximum: Int { values.last ?? 0 }

    static func parse(_ payload: some Collection<UInt8>) -> DPIRange {
        let bytes = Array(payload.dropFirst())
        var words: [UInt16] = []
        for i in stride(from: 0, to: bytes.count - 1, by: 2) {
            let word = UInt16(bytes[i]) << 8 | UInt16(bytes[i + 1])
            if word == 0 { break }
            words.append(word)
        }
        var values: [Int] = []
        var i = 0
        while i < words.count {
            let word = words[i]
            if word & 0xE000 == 0xE000, let last = values.last, i + 1 < words.count {
                let step = Int(word & 0x1FFF)
                let end = Int(words[i + 1])
                if step > 0 { values += stride(from: last + step, through: end, by: step) }
                i += 2
            } else {
                values.append(Int(word))
                i += 1
            }
        }
        return DPIRange(values: values)
    }

    func nearest(to dpi: Int) -> Int {
        values.min(by: { abs($0 - dpi) < abs($1 - dpi) }) ?? dpi
    }
}

nonisolated struct SmartShift: Sendable, Equatable {
    static let alwaysRatchet: UInt8 = 0xFF

    var freeSpin: Bool
    var threshold: UInt8

    var enabled: Bool { !freeSpin && threshold != Self.alwaysRatchet }
}

nonisolated struct WheelMode: Sendable, Equatable {
    var raw: UInt8

    var diverted: Bool { raw & 0x01 != 0 }
    var highResolution: Bool { raw & 0x02 != 0 }
    var inverted: Bool {
        get { raw & 0x04 != 0 }
        set { raw = newValue ? raw | 0x04 : raw & ~0x04 }
    }
}

nonisolated struct Control: Sendable, Equatable, Identifiable {
    var id: UInt16
    var divertable: Bool

    var name: String {
        switch id {
        case 0x0050: "Left button"
        case 0x0051: "Right button"
        case 0x0052: "Middle button"
        case 0x0053: "Back button"
        case 0x0056: "Forward button"
        case 0x00C3: "Gesture button"
        case 0x00C4: "Wheel mode button"
        case 0x00D7: "Virtual gesture button"
        default: String(format: "Control 0x%04X", id)
        }
    }

    var isCustomisable: Bool { divertable && ![0x0050, 0x0051, 0x00D7].contains(id) }
}

nonisolated extension Device {
    func battery() async throws -> Battery? {
        Battery(try await call(.unifiedBattery, 1))
    }

    func dpiRange() async throws -> DPIRange {
        DPIRange.parse(try await call(.adjustableDPI, 1, [0]).payload)
    }

    func dpi() async throws -> Int {
        Int(try await call(.adjustableDPI, 2, [0]).uint16(at: 1))
    }

    func setDPI(_ dpi: Int) async throws {
        try await call(.adjustableDPI, 3, [0] + UInt16(clamping: dpi).bytes)
    }

    func smartShift() async throws -> SmartShift {
        let reply = try await call(.smartShift, 0)
        return SmartShift(freeSpin: reply[0] == 1, threshold: reply[1])
    }

    func setSmartShift(_ value: SmartShift) async throws {
        try await call(.smartShift, 1, [value.freeSpin ? 1 : 2, value.threshold, 0])
    }

    func wheelCanInvert() async throws -> Bool {
        try await call(.hiResWheel, 0)[1] & 0x08 != 0
    }

    func wheelMode() async throws -> WheelMode {
        WheelMode(raw: try await call(.hiResWheel, 1)[0])
    }

    func setWheelMode(_ mode: WheelMode) async throws {
        try await call(.hiResWheel, 2, [mode.raw])
    }

    func thumbwheelInverted() async throws -> Bool {
        try await call(.thumbwheel, 1)[1] & 0x01 != 0
    }

    func setThumbwheelInverted(_ inverted: Bool) async throws {
        try await call(.thumbwheel, 2, [0, inverted ? 1 : 0])
    }

    func controls() async throws -> [Control] {
        let count = try await call(.reprogControls, 0)[0]
        var controls: [Control] = []
        for i in 0..<count {
            let info = try await call(.reprogControls, 1, [i])
            controls.append(Control(id: info.uint16(at: 0), divertable: info[4] & 0x20 != 0))
        }
        return controls
    }

    func setDiverted(_ control: UInt16, _ diverted: Bool) async throws {
        try await call(.reprogControls, 3, control.bytes + [diverted ? 0x03 : 0x02, 0, 0])
    }

    static func pressedControls(_ message: Message) -> Set<UInt16> {
        Set(stride(from: 0, to: 8, by: 2).map { message.uint16(at: $0) }.filter { $0 != 0 })
    }
}
