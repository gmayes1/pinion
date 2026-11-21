import AppKit
import SwiftUI
import Testing
@testable import Pinion

struct IconSnapshot {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PINION_ICON_DIR"] != nil))
    func `write menu bar icons`() throws {
        let dir = URL(filePath: ProcessInfo.processInfo.environment["PINION_ICON_DIR"]!)
        for (name, level, charging, label) in [("90", 0.9, false, nil), ("50", 0.5, false, nil), ("15", 0.15, false, "15%"), ("charging", 0.6, true, nil), ("none", nil, false, nil)] as [(String, Double?, Bool, String?)] {
            let image = MenuBarIcon.image(level: level, charging: charging, label: label)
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
        for time in [0.2, 0.5, 0.8, 1.1, 1.3, 1.5, 1.7] {
            for (name, color) in [("light", Color(white: 0.96)), ("dark", Color(white: 0.12))] {
                let view = MurmurationFrame(time: time, center: CGPoint(x: 450, y: 300), flock: flock, reduceMotion: false)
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
