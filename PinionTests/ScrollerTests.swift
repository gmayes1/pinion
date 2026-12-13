import Testing
@testable import Pinion

struct ScrollerTests {
    @Test func `a 60 Hz frame moves the tuned share of the distance`() {
        let step = SmoothScroller.step(remaining: 100, smoothing: 0.22, frameInterval: 1.0 / 60)
        #expect(abs(step - 22) < 0.0001)
    }

    @Test(arguments: [120.0, 240.0, 30.0])
    func `scrolling settles at the same speed at any refresh rate`(hertz: Double) {
        var remaining = 100.0
        for _ in 0..<Int(hertz / 10) {
            remaining -= SmoothScroller.step(remaining: remaining, smoothing: 0.22, frameInterval: 1 / hertz)
        }
        var reference = 100.0
        for _ in 0..<6 {
            reference -= SmoothScroller.step(remaining: reference, smoothing: 0.22, frameInterval: 1.0 / 60)
        }
        #expect(abs(remaining - reference) < 0.0001)
    }

    @Test func `the last half point is sent whole`() {
        #expect(SmoothScroller.step(remaining: -0.4, smoothing: 0.22, frameInterval: 1.0 / 60) == -0.4)
    }
}
