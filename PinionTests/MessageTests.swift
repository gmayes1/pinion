import Testing
@testable import Pinion

struct MessageTests {
    @Test func `long request encodes to twenty bytes with the software ID`() {
        let bytes = Array(Message(device: 3, feature: 0, function: 1, parameters: [0, 0, 0x5A]).encoded())
        #expect(bytes.count == 20)
        #expect(Array(bytes.prefix(7)) == [0x11, 3, 0, 0x1B, 0, 0, 0x5A])
    }

    @Test func `reply matches its request`() throws {
        let request = Message(device: 3, feature: 0, function: 1)
        let reply = try #require(Message(report: [0x11, 3, 0, 0x1B, 4, 5, 0x5A] + Array(repeating: 0, count: 13)))
        #expect(reply.answers(request))
        #expect(!reply.isNotification)
        #expect(reply[0] == 4)
    }

    @Test func `offline error from the receiver matches and reports offline`() throws {
        let request = Message(device: 1, feature: 0, function: 0)
        let reply = try #require(Message(report: [0x10, 1, 0x8F, 0, 0x0B, 4, 0]))
        #expect(reply.answers(request))
        #expect(reply.error?.isOffline == true)
    }

    @Test func `connection and feature events are notifications`() throws {
        #expect(try #require(Message(report: [0x10, 3, 0x41, 0x0C, 0x02, 0x34, 0xB0])).isNotification)
        #expect(try #require(Message(report: [0x11, 3, 0x09, 0x00, 0, 0xC3] + Array(repeating: 0, count: 14))).isNotification)
    }

    @Test func `DPI list expands step ranges`() {
        let range = DPIRange.parse([0, 0x00, 0xC8, 0xE0, 0x32, 0x1F, 0x40, 0, 0])
        #expect(range.minimum == 200)
        #expect(range.maximum == 8000)
        #expect(range.values.count == 157)
        #expect(range.nearest(to: 1012) == 1000)
    }

    @Test func `DPI list with plain values`() {
        #expect(DPIRange.parse([0, 0x01, 0x90, 0x03, 0x20, 0x06, 0x40, 0, 0]).values == [400, 800, 1600])
    }

    @Test func `pressed diverted buttons are decoded`() throws {
        let event = try #require(Message(report: [0x11, 3, 0x09, 0x00, 0x00, 0xC3, 0x00, 0x53] + Array(repeating: 0, count: 12)))
        #expect(Device.pressedControls(event) == [0xC3, 0x53])
    }

    @Test func `wheel invert bit preserves other bits`() {
        var mode = WheelMode(raw: 0x02)
        mode.inverted = true
        #expect(mode.raw == 0x06)
        mode.inverted = false
        #expect(mode.raw == 0x02)
    }
}
