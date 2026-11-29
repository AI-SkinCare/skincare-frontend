import CoreGraphics
import Foundation

/// 촬영 밝기 판정. 카메라 영상의 얼굴 가이드 영역 평균 밝기(0–100)가 허용 범위 안일 때만 셔터를 켠다.
/// 너무 어두우면 피부 결이 노이즈에 묻히고, 너무 밝으면 반사로 색·결이 날아가 분류·측정이 흔들린다.
enum BrightnessCheck {
    /// 허용 범위 (0–100). 카메라 자동 노출이 맞춘 뒤의 얼굴 영역 기준
    static let range = 35...80
    static let scale = 0...100

    enum Level: Equatable, Sendable {
        case tooDark, good, tooBright

        var message: String {
            switch self {
            case .tooDark: "너무 어두워요. 밝은 곳으로 옮겨 주세요."
            case .good: "밝기 좋아요"
            case .tooBright: "너무 밝아요. 직사광선·강한 조명을 피해 주세요."
            }
        }

        var shortLabel: String {
            switch self {
            case .tooDark: "어두움"
            case .good: "적정"
            case .tooBright: "밝음"
            }
        }
    }

    static func level(_ value: Int) -> Level {
        value < range.lowerBound ? .tooDark : value > range.upperBound ? .tooBright : .good
    }

    /// 8비트 밝기 평균(0–255) → 0–100
    static func percent(fromLuma luma: Double) -> Int {
        Int((min(max(luma, 0), 255) / 255 * 100).rounded())
    }

    /// Y(밝기) 평면의 `region`(0–1 정규화, 버퍼 좌표) 평균. 속도를 위해 `step` 픽셀마다 하나씩 본다.
    static func meanLuma(plane: UnsafePointer<UInt8>, width: Int, height: Int, bytesPerRow: Int,
                         region: CGRect, step: Int = 8) -> Double? {
        guard width > 0, height > 0 else { return nil }
        let clipped = region.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !clipped.isNull, clipped.width > 0, clipped.height > 0 else { return nil }
        let x0 = Int(clipped.minX * Double(width)), x1 = min(Int(clipped.maxX * Double(width)), width)
        let y0 = Int(clipped.minY * Double(height)), y1 = min(Int(clipped.maxY * Double(height)), height)
        var sum = 0
        var count = 0
        var y = y0
        while y < y1 {
            let row = plane + y * bytesPerRow
            var x = x0
            while x < x1 {
                sum += Int(row[x])
                count += 1
                x += step
            }
            y += step
        }
        return count == 0 ? nil : Double(sum) / Double(count)
    }
}

/// 화면용 밝기 상태. 깜빡임을 줄이려고 지수 평균을 쓰고, 범위 안을 잠시 유지해야 촬영 가능으로 본다.
@MainActor
@Observable
final class BrightnessTracker {
    static let smoothing = 0.35
    static let stableDuration: TimeInterval = 0.4

    private(set) var value: Int?
    private(set) var isAcceptable = false
    private var smoothed: Double?
    private var goodSince: Date?

    var level: BrightnessCheck.Level? { value.map(BrightnessCheck.level) }

    func update(percent: Double, now: Date = Date()) {
        let next = smoothed.map { $0 + Self.smoothing * (percent - $0) } ?? percent
        smoothed = next
        let rounded = Int(next.rounded())
        if rounded != value { value = rounded }
        if BrightnessCheck.level(rounded) == .good {
            if goodSince == nil { goodSince = now }
        } else {
            goodSince = nil
        }
        let acceptable = goodSince.map { now.timeIntervalSince($0) >= Self.stableDuration } ?? false
        if acceptable != isAcceptable { isAcceptable = acceptable }
    }
}
