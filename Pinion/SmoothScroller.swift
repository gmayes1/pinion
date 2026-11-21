import AppKit
import CoreGraphics
import QuartzCore

final class SmoothScroller: NSObject {
    nonisolated struct Tuning: Equatable {
        var pointsPerDetent: Double = 48
        var smoothing: Double = 0.22
        var accelerationRate: Double = 16
        var maximumGain: Double = 4
    }

    var tuning = Tuning()
    var detentUnits: Double = 1

    private var remaining: Double = 0
    private var carry: Double = 0
    private var lastInput: CFTimeInterval = 0
    private var rate: Double = 0
    private var link: CADisplayLink?

    func wheel(_ units: Int) {
        guard units != 0 else { return }
        let now = CACurrentMediaTime()
        let detents = Double(units) / max(detentUnits, 1)
        let interval = now - lastInput
        lastInput = now
        rate = interval > 0.25 ? 0 : rate * 0.7 + abs(detents) / max(interval, 0.004) * 0.3
        if remaining != 0, (remaining < 0) != (detents < 0) { remaining = 0 }
        let gain = 1 + min(max(rate - 4, 0) / tuning.accelerationRate, 1) * (tuning.maximumGain - 1)
        remaining += detents * tuning.pointsPerDetent * gain
        start()
    }

    func stop() {
        remaining = 0
        carry = 0
        link?.invalidate()
        link = nil
    }

    private func start() {
        guard link == nil else { return }
        link = NSScreen.main?.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let step = abs(remaining) < 0.5 ? remaining : remaining * tuning.smoothing
        remaining -= step
        carry += step
        let whole = carry.rounded(.towardZero)
        carry -= whole
        if whole != 0 { post(Int32(whole)) }
        if remaining == 0 {
            carry = 0
            link.invalidate()
            self.link = nil
        }
    }

    private func post(_ points: Int32) {
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: points, wheel2: 0, wheel3: 0) else { return }
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        event.post(tap: .cghidEventTap)
    }
}
