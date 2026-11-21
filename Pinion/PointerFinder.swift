import AppKit
import SwiftUI

final class PointerFinder {
    static let shared = PointerFinder()

    private var panels: [NSPanel] = []
    private var dismissal: Task<Void, Never>?

    func show() {
        dismissal?.cancel()
        panels.forEach { $0.orderOut(nil) }
        let start = Date.now
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let flock = Flock(seed: UInt64(start.timeIntervalSinceReferenceDate * 1000))
        panels = NSScreen.screens.map { screen in
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = .screenSaver
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.contentView = NSHostingView(rootView: MurmurationView(start: start, screenFrame: screen.frame, flock: flock, reduceMotion: reduceMotion))
            panel.setFrame(screen.frame, display: false)
            panel.orderFrontRegardless()
            return panel
        }
        dismissal = Task {
            try? await Task.sleep(for: .seconds(Flock.duration + 0.1))
            guard !Task.isCancelled else { return }
            panels.forEach { $0.orderOut(nil) }
            panels = []
        }
    }
}

nonisolated struct Flock: Sendable {
    static let duration: Double = 1.9

    struct Bird: Sendable {
        var angle: Double
        var distance: Double
        var swirl: Double
        var delay: Double
        var size: Double
        var flapRate: Double
        var flapPhase: Double
        var ringSlot: Double
        var scatter: Double
    }

    var birds: [Bird]

    init(seed: UInt64, count: Int = 44) {
        var generator = SplitMix(state: seed)
        birds = (0..<count).map { i in
            Bird(
                angle: .random(in: 0..<(2 * .pi), using: &generator),
                distance: .random(in: 380...900, using: &generator),
                swirl: .random(in: 1.4...2.4, using: &generator),
                delay: .random(in: 0...0.18, using: &generator),
                size: .random(in: 9...13, using: &generator),
                flapRate: .random(in: 16...24, using: &generator),
                flapPhase: .random(in: 0..<(2 * .pi), using: &generator),
                ringSlot: Double(i) / Double(count) * 2 * .pi,
                scatter: .random(in: 0.7...1.4, using: &generator)
            )
        }
    }

    func position(of bird: Bird, at time: Double) -> (offset: CGPoint, opacity: Double) {
        let converge = 1.05, hold = 1.35
        let t = max(time - bird.delay, 0)
        let ring = 46.0
        var radius: Double
        var angle: Double
        var opacity = min(t / 0.25, 1)
        if t < converge {
            let p = easeInOut(t / converge)
            radius = ring + (bird.distance - ring) * pow(1 - p, 1.6)
            let target = bird.ringSlot + 2 * .pi
            angle = bird.angle + (target - bird.angle) * p + bird.swirl * sin(p * .pi) * (1 - p)
        } else if t < hold {
            let p = (t - converge) / (hold - converge)
            radius = ring * (1 - 0.18 * sin(p * .pi))
            angle = bird.ringSlot + 2 * .pi + p * 0.9
        } else {
            let p = min((t - hold) / (Self.duration - hold - 0.1), 1)
            radius = ring + 260 * bird.scatter * easeOut(p)
            angle = bird.ringSlot + 2 * .pi + 0.9 + p * 0.6 * bird.scatter
            opacity *= 1 - p
        }
        return (CGPoint(x: cos(angle) * radius, y: sin(angle) * radius), opacity)
    }

    private func easeInOut(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
    private func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
}

private struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

private struct MurmurationView: View {
    let start: Date
    let screenFrame: CGRect
    let flock: Flock
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation) { timeline in
            let mouse = NSEvent.mouseLocation
            MurmurationFrame(
                time: timeline.date.timeIntervalSince(start),
                center: CGPoint(x: mouse.x - screenFrame.minX, y: screenFrame.maxY - mouse.y),
                flock: flock,
                reduceMotion: reduceMotion
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct MurmurationFrame: View {
    let time: Double
    let center: CGPoint
    let flock: Flock
    let reduceMotion: Bool

    var body: some View {
        Canvas { context, _ in
            guard time < Flock.duration else { return }
            if reduceMotion {
                drawHalo(in: &context, at: center, time: time + 0.95)
                return
            }
            drawHalo(in: &context, at: center, time: time)
            for bird in flock.birds {
                let now = flock.position(of: bird, at: time)
                let ahead = flock.position(of: bird, at: time + 0.016)
                guard now.opacity > 0.01 else { continue }
                let point = CGPoint(x: center.x + now.offset.x, y: center.y + now.offset.y)
                let heading = atan2(ahead.offset.y - now.offset.y, ahead.offset.x - now.offset.x)
                let flap = sin(time * bird.flapRate + bird.flapPhase)
                drawBird(in: &context, at: point, heading: heading, size: bird.size, flap: flap, opacity: now.opacity)
            }
        }
    }

    private func drawBird(in context: inout GraphicsContext, at point: CGPoint, heading: Double, size: Double, flap: Double, opacity: Double) {
        let span = size * (0.6 + 0.4 * flap)
        var bird = Path()
        bird.move(to: CGPoint(x: -0.45 * size, y: -span))
        bird.addQuadCurve(to: CGPoint(x: 0.3 * size, y: 0), control: CGPoint(x: 0.1 * size, y: -0.45 * span))
        bird.addQuadCurve(to: CGPoint(x: -0.45 * size, y: span), control: CGPoint(x: 0.1 * size, y: 0.45 * span))
        bird.addQuadCurve(to: CGPoint(x: -0.25 * size, y: 0), control: CGPoint(x: -0.12 * size, y: 0.3 * span))
        bird.addQuadCurve(to: CGPoint(x: -0.45 * size, y: -span), control: CGPoint(x: -0.12 * size, y: -0.3 * span))
        bird.closeSubpath()
        let shape = bird.applying(CGAffineTransform(translationX: point.x, y: point.y).rotated(by: heading))
        var ink = context
        ink.opacity = opacity
        ink.stroke(shape, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
        ink.fill(shape, with: .color(.black.opacity(0.85)))
    }

    private func drawHalo(in context: inout GraphicsContext, at center: CGPoint, time: Double) {
        let p = min(max((time - 0.95) / 0.7, 0), 1)
        guard p > 0, p < 1 else { return }
        let radius = 18 + 90 * (1 - pow(1 - p, 3))
        let ring = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        var halo = context
        halo.opacity = (1 - p) * 0.9
        halo.stroke(ring, with: .color(.black.opacity(0.4)), lineWidth: 4)
        halo.stroke(ring, with: .color(.white), lineWidth: 2)
    }
}
