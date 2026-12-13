import AppKit
import SwiftUI
import Testing

@testable import Pinion

struct IconSnapshot {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PINION_ICON_DIR"] != nil))
    func `write menu bar icons`() throws {
        let dir = URL(filePath: ProcessInfo.processInfo.environment["PINION_ICON_DIR"]!)
        for (name, connected, charging, label) in [
            ("connected", true, false, nil), ("15", true, false, "15%"), ("charging", true, true, nil),
            ("none", false, false, nil),
        ] as [(String, Bool, Bool, String?)] {
            let image = MenuBarIcon.image(connected: connected, charging: charging, label: label)
            let tiff = try #require(image.tiffRepresentation)
            let rep = try #require(NSBitmapImageRep(data: tiff))
            let png = try #require(rep.representation(using: .png, properties: [:]))
            try png.write(to: dir.appending(path: "\(name).png"))
        }
    }
}

struct MurmurationSnapshot {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PINION_ICON_DIR"] != nil))
    func `write flock frames`() throws {
        let dir = URL(filePath: ProcessInfo.processInfo.environment["PINION_ICON_DIR"]!)
        let flock = Flock(seed: 42)
        for time in [0.06, 0.15, 0.24, 0.3, 0.38, 0.45] {
            for (name, color, reduceMotion) in [
                ("light", Color(white: 0.96), false), ("dark", Color(white: 0.12), false),
                ("reduced", Color(white: 0.96), true),
            ] {
                let view = MurmurationFrame(
                    time: time, center: CGPoint(x: 450, y: 300), flock: flock, reduceMotion: reduceMotion
                )
                .frame(width: 900, height: 600)
                .background(color)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1
                let tiff = try #require(renderer.nsImage?.tiffRepresentation)
                let png = try #require(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
                try png.write(to: dir.appending(path: "flock-\(name)-\(time).png"))
            }
        }
    }
}
