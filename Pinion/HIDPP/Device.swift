import Foundation

nonisolated enum Feature: UInt16, Sendable, CaseIterable {
    case root = 0x0000
    case featureSet = 0x0001
    case nameAndType = 0x0005
    case wirelessStatus = 0x1D4B
    case unifiedBattery = 0x1004
    case reprogControls = 0x1B04
    case adjustableDPI = 0x2201
    case smartShift = 0x2110
    case hiResWheel = 0x2121
    case thumbwheel = 0x2150
}

nonisolated enum DeviceKind: UInt8, Sendable {
    case keyboard = 0
    case remoteControl, numpad, mouse, trackpad, trackball, presenter, receiver
}

nonisolated struct Device: Sendable {
    let link: Link
    let index: UInt8
    let name: String
    let kind: DeviceKind?
    let features: [Feature: UInt8]

    static func connect(link: Link, index: UInt8) async throws -> Device {
        var features: [Feature: UInt8] = [.root: 0]
        for feature in Feature.allCases where feature != .root {
            let reply = try await link.send(
                Message(device: index, feature: 0, function: 0, parameters: feature.rawValue.bytes))
            if reply[0] != 0 { features[feature] = reply[0] }
        }
        var name = "Logitech device"
        var kind: DeviceKind?
        if let nameIndex = features[.nameAndType] {
            let length = Int(try await link.send(Message(device: index, feature: nameIndex, function: 0))[0])
            var bytes: [UInt8] = []
            while bytes.count < length {
                let chunk = try await link.send(
                    Message(device: index, feature: nameIndex, function: 1, parameters: [UInt8(bytes.count)]))
                let piece = chunk.payload.prefix(length - bytes.count)
                if piece.isEmpty { break }
                bytes += piece
            }
            name = String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
            kind = DeviceKind(rawValue: try await link.send(Message(device: index, feature: nameIndex, function: 2))[0])
        }
        return Device(link: link, index: index, name: name, kind: kind, features: features)
    }

    func supports(_ feature: Feature) -> Bool { features[feature] != nil }

    @discardableResult
    func call(_ feature: Feature, _ function: UInt8, _ parameters: [UInt8] = []) async throws -> Message {
        guard let featureIndex = features[feature] else {
            throw DeviceError(protocol20: true, feature: 0, address: 0, code: 9)
        }
        return try await link.send(
            Message(device: index, feature: featureIndex, function: function, parameters: parameters))
    }

    func feature(of message: Message) -> Feature? {
        guard message.device == index else { return nil }
        return features.first(where: { $0.value == message.subID })?.key
    }
}
