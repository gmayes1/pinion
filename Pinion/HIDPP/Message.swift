import Foundation

nonisolated enum ReportID: UInt8, Sendable {
    case short = 0x10
    case long = 0x11

    var length: Int {
        switch self {
        case .short: 7
        case .long: 20
        }
    }
}

nonisolated struct Message: Sendable, Equatable, CustomStringConvertible {
    static let softwareID: UInt8 = 0x0B

    var device: UInt8
    var subID: UInt8
    var address: UInt8
    var payload: [UInt8]

    init(device: UInt8, subID: UInt8, address: UInt8, payload: [UInt8] = []) {
        self.device = device
        self.subID = subID
        self.address = address
        self.payload = payload
    }

    init(device: UInt8, feature: UInt8, function: UInt8, parameters: [UInt8] = []) {
        self.init(device: device, subID: feature, address: (function << 4) | Self.softwareID, payload: parameters)
    }

    init?(report: some Collection<UInt8>) {
        let bytes = Array(report)
        guard let kind = bytes.first.flatMap(ReportID.init(rawValue:)), bytes.count >= kind.length else { return nil }
        device = bytes[1]
        subID = bytes[2]
        address = bytes[3]
        payload = Array(bytes[4..<kind.length])
    }

    var function: UInt8 { address >> 4 }
    var softwareIDBits: UInt8 { address & 0x0F }
    var isNotification: Bool {
        guard error == nil else { return false }
        return (0x40...0x4F).contains(subID) || softwareIDBits != Self.softwareID
    }

    var error: DeviceError? {
        guard subID == 0xFF || subID == 0x8F, payload.count >= 2 else { return nil }
        return DeviceError(protocol20: subID == 0xFF, feature: address, address: payload[0], code: payload[1])
    }

    func encoded(as kind: ReportID = .long) -> Data {
        var bytes = [kind.rawValue, device, subID, address] + payload.prefix(kind.length - 4)
        bytes += repeatElement(0, count: kind.length - bytes.count)
        return Data(bytes)
    }

    func answers(_ request: Message) -> Bool {
        guard device == request.device else { return false }
        if let error { return error.feature == request.subID && error.address == request.address }
        return subID == request.subID && address == request.address
    }

    subscript(_ index: Int) -> UInt8 { index < payload.count ? payload[index] : 0 }

    func uint16(at index: Int) -> UInt16 { UInt16(self[index]) << 8 | UInt16(self[index + 1]) }

    var description: String {
        ([device, subID, address] + payload).map { String(format: "%02x", $0) }.joined(separator: " ")
    }
}

nonisolated struct DeviceError: Error, Sendable, Equatable, CustomStringConvertible {
    var protocol20: Bool
    var feature: UInt8
    var address: UInt8
    var code: UInt8

    var isOffline: Bool { !protocol20 && (code == 0x04 || code == 0x09) }

    var description: String {
        let names: [UInt8: String] =
            protocol20
            ? [
                1: "unknown", 2: "invalid argument", 3: "out of range", 4: "hardware error", 5: "logitech internal",
                6: "invalid feature index", 7: "invalid function", 8: "busy", 9: "unsupported",
            ]
            : [
                1: "invalid sub ID", 2: "invalid address", 3: "invalid value", 4: "connect failed",
                5: "too many devices", 6: "already exists", 7: "busy", 8: "unknown device", 9: "resource error",
                0x0A: "request unavailable", 0x0B: "invalid parameter value", 0x0C: "wrong PIN",
            ]
        return "HID++ error \(names[code] ?? String(format: "0x%02x", code))"
    }
}

nonisolated extension UInt16 {
    var bytes: [UInt8] { [UInt8(self >> 8), UInt8(self & 0xFF)] }
}
