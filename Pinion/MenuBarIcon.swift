import AppKit
import SwiftUI

enum MenuBarIcon {
    static func image(level: Double?, charging: Bool, label: String? = nil) -> NSImage {
        let glyph = Canvas { context, canvas in
            let rect = CGRect(origin: .zero, size: canvas)
            guard let level else {
                context.opacity = 0.5
                context.draw(context.resolve(Image(systemName: "computermouse")), in: rect)
                return
            }
            context.draw(context.resolve(Image(systemName: "computermouse")), in: rect)
            var fill = context
            let height = rect.height * min(max(level, 0), 1)
            fill.clip(to: Path(CGRect(x: 0, y: rect.height - height, width: rect.width, height: height)))
            fill.draw(context.resolve(Image(systemName: "computermouse.fill")), in: rect)
            if charging {
                var bolt = context
                bolt.blendMode = .destinationOut
                let mark = CGRect(x: rect.midX - 4, y: rect.midY - 2, width: 8, height: 9)
                bolt.draw(context.resolve(Image(systemName: "bolt.fill")), in: mark)
            }
        }
        .frame(width: 14, height: 18)

        let view = HStack(spacing: 3) {
            glyph
            if let label {
                Text(label).font(.system(size: 12, weight: .medium)).monospacedDigit()
            }
        }
        .fixedSize()
        let renderer = ImageRenderer(content: view)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage ?? NSImage(systemSymbolName: "computermouse", accessibilityDescription: nil) ?? NSImage()
        image.isTemplate = true
        return image
    }
}
