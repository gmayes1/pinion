import AppKit
import SwiftUI

enum MenuBarIcon {
    static func image(connected: Bool, charging: Bool, label: String? = nil) -> NSImage {
        let view = HStack(spacing: 2) {
            Image(systemName: connected ? "computermouse.fill" : "computermouse")
                .font(.system(size: 15, weight: .semibold))
                .opacity(connected ? 1 : 0.5)
            if charging {
                Image(systemName: "bolt.fill").font(.system(size: 9, weight: .bold))
            }
            if let label {
                Text(label).font(.system(size: 12, weight: .semibold)).monospacedDigit()
            }
        }
        .foregroundStyle(.black)
        .fixedSize()
        let renderer = ImageRenderer(content: view)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image =
            renderer.nsImage ?? NSImage(systemSymbolName: "computermouse.fill", accessibilityDescription: nil)
            ?? NSImage()
        image.isTemplate = true
        return image
    }
}
