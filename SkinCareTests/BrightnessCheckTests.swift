import Foundation
@testable import SkinCare
import SwiftUI
import Testing

struct BrightnessCheckTests {
    @Test func levelsFollowTheAllowedRange() {
        #expect(BrightnessCheck.level(34) == .tooDark)
        #expect(BrightnessCheck.level(35) == .good)
        #expect(BrightnessCheck.level(80) == .good)
        #expect(BrightnessCheck.level(81) == .tooBright)
        #expect(BrightnessCheck.percent(fromLuma: 255) == 100)
        #expect(BrightnessCheck.percent(fromLuma: 127.5) == 50)
    }

    @Test func meanLumaReadsOnlyTheGuideRegion() throws {
        // 왼쪽 절반 0, 오른쪽 절반 200인 16×16 평면
        var pixels = [UInt8](repeating: 0, count: 16 * 16)
        for y in 0..<16 { for x in 8..<16 { pixels[y * 16 + x] = 200 } }
        let right = pixels.withUnsafeBufferPointer {
            BrightnessCheck.meanLuma(plane: $0.baseAddress!, width: 16, height: 16, bytesPerRow: 16,
                                     region: CGRect(x: 0.5, y: 0, width: 0.5, height: 1), step: 1)
        }
        let whole = pixels.withUnsafeBufferPointer {
            BrightnessCheck.meanLuma(plane: $0.baseAddress!, width: 16, height: 16, bytesPerRow: 16,
                                     region: CGRect(x: 0, y: 0, width: 1, height: 1), step: 1)
        }
        #expect(right == 200)
        #expect(whole == 100)
        let outside = pixels.withUnsafeBufferPointer {
            BrightnessCheck.meanLuma(plane: $0.baseAddress!, width: 16, height: 16, bytesPerRow: 16,
                                     region: CGRect(x: 2, y: 2, width: 1, height: 1))
        }
        #expect(outside == nil)
    }

    @MainActor
    @Test func shutterNeedsBrightnessToStayInRange() {
        let tracker = BrightnessTracker()
        let start = Date()
        tracker.update(percent: 20, now: start)
        #expect(tracker.level == .tooDark && !tracker.isAcceptable)
        for step in 1...12 { tracker.update(percent: 60, now: start.addingTimeInterval(Double(step) * 0.1)) }
        #expect(tracker.level == .good)
        #expect(tracker.isAcceptable)
        tracker.update(percent: 100, now: start.addingTimeInterval(1.4))
        tracker.update(percent: 100, now: start.addingTimeInterval(1.5))
        tracker.update(percent: 100, now: start.addingTimeInterval(1.6))
        #expect(tracker.level == .tooBright)
        #expect(!tracker.isAcceptable)
    }

    @MainActor
    @Test func renderMeterForReview() throws {
        let path = ProcessInfo.processInfo.environment["BRIGHTNESS_RENDER_DIR"]
        guard let path else { return }
        for value in [22, 58, 91] {
            let renderer = ImageRenderer(content: BrightnessMeter(value: value).frame(width: 360).padding().background(Color.gray))
            renderer.scale = 3
            let data = try #require(renderer.uiImage?.pngData())
            try data.write(to: URL(fileURLWithPath: path).appendingPathComponent("meter-\(value).png"))
        }
    }
}
