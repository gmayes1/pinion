import AppKit
import SwiftUI

enum MenuBarIcon {
    static func image(level: Double?, charging: Bool, label: String? = nil) -> NSImage {
        let view = HStack(spacing: 2) {
            Image(systemName: level == nil ? "computermouse" : "computermouse.fill")
                .font(.system(size: 15, weight: .semibold))
                .opacity(level == nil ? 0.5 : 1)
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
        let image = renderer.nsImage ?? NSImage(systemSymbolName: "computermouse.fill", accessibilityDescription: nil) ?? NSImage()
        image.isTemplate = true
        return image
    }
}
