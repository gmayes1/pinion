import AppKit
import SwiftUI

@Observable
final class PointerFinder {
    static let shared = PointerFinder()

    private static let showsOnClickKey = "showsAnimationOnClick"

    var showsOnClick: Bool = UserDefaults.standard.bool(forKey: PointerFinder.showsOnClickKey) {
        didSet {
            UserDefaults.standard.set(showsOnClick, forKey: Self.showsOnClickKey)
            updateClickMonitor()
        }
    }

    @ObservationIgnored private let burst = Burst()
    @ObservationIgnored private var panels: [NSPanel] = []
    @ObservationIgnored private var dismissal: Task<Void, Never>?
    @ObservationIgnored private var clickMonitor: Any?

    private init() {}

    func start() {
        updateClickMonitor()
    }

    private func updateClickMonitor() {
        if showsOnClick, clickMonitor == nil {
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
                MainActor.assumeIsolated { PointerFinder.shared.show() }
            }
        } else if !showsOnClick, let monitor = clickMonitor {
            NSEvent.removeMonitor(monitor)
            clickMonitor = nil
        }
    }

    func show() {
        let now = Date.now
        if let running = burst.start, now.timeIntervalSince(running) < Flock.hold { return }
        dismissal?.cancel()
        burst.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        burst.flock = Flock(seed: UInt64(now.timeIntervalSinceReferenceDate * 1000))
        burst.start = now
        let screens = NSScreen.screens
        if panels.count != screens.count || zip(panels, screens).contains(where: { $0.frame != $1.frame }) {
            for panel in panels { panel.orderOut(nil) }
            panels = screens.map(makePanel)
        }
        for panel in panels { panel.orderFrontRegardless() }
        dismissal = Task {
            try? await Task.sleep(for: .seconds(Flock.duration + 0.1))
            guard !Task.isCancelled else { return }
            burst.start = nil
            for panel in panels { panel.orderOut(nil) }
        }
    }

    private func makePanel(on screen: NSScreen) -> NSPanel {
        let panel = NSPanel(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.setFrame(screen.frame, display: false)
        panel.contentView = NSHostingView(rootView: MurmurationView(burst: burst, screenFrame: screen.frame))
        return panel
    }
}

@Observable
private final class Burst {
    var start: Date?
    var flock = Flock(seed: 0)
    var reduceMotion = false
}

nonisolated struct Flock: Sendable {
    static let duration: Double = 0.5
    static let converge: Double = 0.24
    static let hold: Double = 0.33
    static let ring: Double = 34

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

    init(seed: UInt64, count: Int = 10) {
        var generator = SplitMix(state: seed)
        let base = Double.random(in: 0..<(2 * .pi), using: &generator)
        birds = (0..<count).map { i in
            let slot = Double(i) / Double(count) * 2 * .pi
            return Bird(
                angle: base + slot + .random(in: -0.25...0.25, using: &generator),
                distance: .random(in: 150...230, using: &generator),
                swirl: .random(in: 0.5...0.8, using: &generator),
                delay: .random(in: 0...0.03, using: &generator),
                size: .random(in: 8...10, using: &generator),
                flapRate: .random(in: 11...14, using: &generator),
                flapPhase: .random(in: 0..<(2 * .pi), using: &generator),
                ringSlot: base + slot,
                scatter: .random(in: 0.85...1.15, using: &generator)
            )
        }
    }

    func position(of bird: Bird, at time: Double) -> (offset: CGPoint, opacity: Double) {
        let t = max(time - bird.delay, 0)
        let ring = Self.ring
        var radius: Double
        var angle: Double
        var opacity = min(t / 0.07, 1)
        if t < Self.converge {
            let p = easeInOut(t / Self.converge)
            radius = ring + (bird.distance - ring) * pow(1 - p, 1.4)
            let target = bird.ringSlot + .pi
            angle = bird.angle + (target - bird.angle) * p + bird.swirl * sin(p * .pi) * (1 - p)
        } else if t < Self.hold {
            let p = (t - Self.converge) / (Self.hold - Self.converge)
            radius = ring * (1 - 0.1 * sin(p * .pi))
            angle = bird.ringSlot + .pi + p * 0.5
        } else {
            let p = min((t - Self.hold) / (Self.duration - Self.hold - 0.02), 1)
            radius = ring + 110 * bird.scatter * easeOut(p)
            angle = bird.ringSlot + .pi + 0.5 + p * 0.3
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
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

private struct MurmurationView: View {
    let burst: Burst
    let screenFrame: CGRect

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: burst.start == nil)) { timeline in
            if let start = burst.start {
                let mouse = NSEvent.mouseLocation
                MurmurationFrame(
                    time: timeline.date.timeIntervalSince(start),
                    center: CGPoint(x: mouse.x - screenFrame.minX, y: screenFrame.maxY - mouse.y),
                    flock: burst.flock,
                    reduceMotion: burst.reduceMotion
                )
            }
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
                drawStillRing(in: &context, at: center, time: time)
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

    private func drawBird(
        in context: inout GraphicsContext, at point: CGPoint, heading: Double, size: Double, flap: Double,
        opacity: Double
    ) {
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

    private func drawStillRing(in context: inout GraphicsContext, at center: CGPoint, time: Double) {
        let opacity = min(time / 0.08, 1) * min((Flock.duration - time) / 0.2, 1)
        guard opacity > 0 else { return }
        let radius = Flock.ring
        let ring = Path(
            ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        var still = context
        still.opacity = opacity * 0.9
        still.stroke(ring, with: .color(.black.opacity(0.4)), lineWidth: 4)
        still.stroke(ring, with: .color(.white), lineWidth: 2)
    }

    private func drawHalo(in context: inout GraphicsContext, at center: CGPoint, time: Double) {
        let p = min(max((time - Flock.converge) / 0.24, 0), 1)
        guard p > 0, p < 1 else { return }
        let radius = 14 + 56 * (1 - pow(1 - p, 3))
        let ring = Path(
            ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        var halo = context
        halo.opacity = (1 - p) * 0.9
        halo.stroke(ring, with: .color(.black.opacity(0.4)), lineWidth: 4)
        halo.stroke(ring, with: .color(.white), lineWidth: 2)
    }
}
