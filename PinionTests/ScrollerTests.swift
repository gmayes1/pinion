import Testing

@testable import Pinion

struct ScrollerTests {
    @Test func `a 60 Hz frame moves the tuned share of the distance`() {
        let step = SmoothScroller.step(remaining: 100, smoothing: 0.22, frameInterval: 1.0 / 60)
        #expect(abs(step - 22) < 0.0001)
    }

    @Test(arguments: [120.0, 144.0, 240.0, 30.0])
    func `scrolling settles at the same speed at any refresh rate`(hertz: Double) {
        let elapsed = 0.25
        var remaining = 1000.0
        for _ in 0..<Int((elapsed * hertz).rounded()) {
            remaining -= SmoothScroller.step(
                remaining: remaining, smoothing: 0.22, frameInterval: elapsed / (elapsed * hertz).rounded())
        }
        var reference = 1000.0
        for _ in 0..<Int(elapsed * 60) {
            reference -= SmoothScroller.step(remaining: reference, smoothing: 0.22, frameInterval: 1.0 / 60)
        }
        #expect(abs(remaining - reference) < 0.0001)
    }

    @Test func `the last half point is sent whole`() {
        #expect(SmoothScroller.step(remaining: -0.4, smoothing: 0.22, frameInterval: 1.0 / 60) == -0.4)
    }
}
