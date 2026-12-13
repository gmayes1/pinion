import AppKit
import SnapshotTesting
import SwiftUI
import Testing

@testable import Pinion

@MainActor
@Suite(.snapshots(record: .missing))
struct MenuBarIconSnapshots {
    @Test(
        arguments: [
            ("connected", true, false, nil),
            ("low-battery", true, false, "15%"),
            ("charging", true, true, nil),
            ("disconnected", false, false, nil),
        ] as [(String, Bool, Bool, String?)])
    func icon(name: String, connected: Bool, charging: Bool, label: String?) {
        assertSnapshot(
            of: MenuBarIcon.image(connected: connected, charging: charging, label: label), as: .image, named: name)
    }
}

@MainActor
@Suite(.snapshots(record: .missing))
struct MurmurationSnapshots {
    enum Look: String, CaseIterable {
        case light
        case dark
        case reduced

        var background: Color { self == .dark ? Color(white: 0.12) : Color(white: 0.96) }
    }

    @Test(arguments: Look.allCases, [0.15, 0.3, 0.45])
    func frame(look: Look, time: Double) throws {
        let view = MurmurationFrame(
            time: time, center: CGPoint(x: 450, y: 300), flock: Flock(seed: 42), reduceMotion: look == .reduced
        )
        .frame(width: 900, height: 600)
        .background(look.background)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.nsImage)
        assertSnapshot(of: image, as: .image, named: "\(look.rawValue)-\(time)")
    }
}
