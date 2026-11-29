import SwiftUI

/// 카메라·앨범 공통 얼굴 타원 가이드
enum FaceGuideLayout {
    /// 화면 너비 68%, 세로 4:3, 위 안내 문구와 아래 버튼 사이 가운데. 전체 화면(안전 영역 무시) 좌표.
    static func guideRect(in size: CGSize) -> CGRect {
        let width = size.width * 0.68
        let height = width * 4 / 3
        return CGRect(x: (size.width - width) / 2, y: size.height * 0.46 - height / 2, width: width, height: height)
    }

    /// 정면은 타원 가이드 주변에 여유를 두고, 측면은 전송 영역을 정사각형으로 표시한다.
    static func cropArea(for guide: CGRect, side: Bool = false) -> CGRect {
        if side {
            let half = guide.width * 0.72
            return CGRect(x: guide.midX - half, y: guide.midY - half, width: half * 2, height: half * 2)
        }
        return guide.insetBy(dx: -guide.width * 0.3, dy: -guide.height * 0.2)
    }

    static func centeredSideCrop(in size: CGSize) -> CGRect {
        let edge = min(size.width, size.height)
        return CGRect(x: floor((size.width - edge) / 2), y: floor((size.height - edge) / 2), width: edge, height: edge)
    }

    /// 화면 채움(aspect fill)으로 보이던 이미지에서 화면 영역 `area`에 해당하는 픽셀 영역. 이미지 밖은 잘라낸다.
    static func pixelRect(of area: CGRect, viewSize: CGSize, imageSize: CGSize) -> CGRect? {
        guard viewSize.width > 0, viewSize.height > 0, imageSize.width > 0, imageSize.height > 0 else { return nil }
        let scale = max(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        let originX = (viewSize.width - imageSize.width * scale) / 2
        let originY = (viewSize.height - imageSize.height * scale) / 2
        let rect = CGRect(x: (area.minX - originX) / scale, y: (area.minY - originY) / scale,
                          width: area.width / scale, height: area.height / scale)
        let clipped = rect.intersection(CGRect(origin: .zero, size: imageSize)).integral
        return clipped.isNull || clipped.isEmpty ? nil : clipped
    }
}

/// 타원 바깥을 어둡게 하고 타원 테두리를 그린다. 맞으면 실선, 아니면 점선.
struct FaceGuideOverlay: View {
    let guide: CGRect
    var isAligned = false
    var square = false

    var body: some View {
        ZStack {
            Path { path in
                path.addRect(CGRect(x: -1000, y: -1000, width: 4000, height: 4000))
                if square { path.addRect(guide) } else { path.addEllipse(in: guide) }
            }
            .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))

            Path { path in
                if square { path.addRect(guide) } else { path.addEllipse(in: guide) }
            }
                .stroke(.white.opacity(isAligned ? 1 : 0.85),
                        style: StrokeStyle(lineWidth: isAligned ? 4 : 2.5, dash: isAligned ? [] : [10, 8]))
                .animation(.easeOut(duration: 0.2), value: isAligned)

            if isAligned {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.ink)
                    .frame(width: 32, height: 32)
                    .background(.white, in: Circle())
                    .position(x: guide.midX, y: guide.maxY)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isAligned)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 가이드 위쪽 안내 문구 (현재 판정 이유를 보여준다)
struct FaceGuideMessage: View {
    let result: FaceAlignment.Result

    var body: some View {
        Text(result.message)
            .appText(.title)
            .foregroundStyle(.white)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs)
            .background(.black.opacity(result.isAligned ? 0 : 0.25), in: Capsule())
            .contentTransition(.opacity)
            .animation(.easeOut(duration: 0.2), value: result)
            .accessibilityLabel(result.message)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// 원형 셔터 버튼. 얼굴이 맞을 때만 켜진다.
struct ShutterButton: View {
    let isEnabled: Bool
    let isBusy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(.white.opacity(isEnabled ? 1 : 0.4), lineWidth: 4).frame(width: 80, height: 80)
                Circle().fill(.white.opacity(isEnabled ? 1 : 0.3)).frame(width: 64, height: 64)
                    .scaleEffect(isBusy ? 0.85 : 1)
                if isBusy { ProgressView().tint(.ink) }
            }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isBusy)
        .animation(.easeOut(duration: 0.2), value: isEnabled)
        .accessibilityLabel("촬영")
        .accessibilityHint(isEnabled ? "" : "얼굴을 원 안에 맞추면 촬영할 수 있어요")
    }
}

/// 카메라 화면의 실시간 밝기 표시: 현재 값 + 0–100 막대 위 허용 범위 + 현재 위치 + 안내.
/// 카메라 위에 올라가므로 흰 글씨·반투명 검정 바탕을 쓴다(얼굴 안내 문구와 같은 규칙).
struct BrightnessMeter: View {
    let value: Int?

    private var range: ClosedRange<Int> { BrightnessCheck.range }
    private var level: BrightnessCheck.Level? { value.map(BrightnessCheck.level) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Image(systemName: "sun.max").font(.system(size: 13, weight: .semibold))
                Text("밝기").appText(.label)
                Text(value.map(String.init) ?? "–").appText(.title).monospacedDigit()
                    .contentTransition(.numericText())
                Spacer()
                Text("적정 \(range.lowerBound)–\(range.upperBound)").appText(.label).opacity(0.8)
            }
            bar
            Text(level?.message ?? "밝기를 재는 중이에요")
                .appText(.caption)
                .opacity(level == .good ? 0.8 : 1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
        .animation(.easeOut(duration: 0.15), value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("밝기")
        .accessibilityValue(value.map { "\($0), 적정 범위 \(range.lowerBound)에서 \(range.upperBound), \(BrightnessCheck.level($0).shortLabel)" }
                            ?? "측정 중")
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("brightness-meter")
    }

    private var bar: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let x = { (point: Int) in width * CGFloat(min(max(point, 0), 100)) / 100 }
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18)).frame(height: 6)
                // 허용 범위
                Capsule().fill(.white.opacity(0.55))
                    .frame(width: x(range.upperBound) - x(range.lowerBound), height: 6)
                    .offset(x: x(range.lowerBound))
                ForEach([range.lowerBound, range.upperBound], id: \.self) { edge in
                    Rectangle().fill(.white).frame(width: 1.5, height: 14).offset(x: x(edge) - 0.75)
                }
                if let value {
                    Circle()
                        .fill(level == .good ? Color.white : Color.white.opacity(0.0))
                        .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                        .frame(width: 16, height: 16)
                        .offset(x: x(value) - 8)
                }
            }
            .frame(height: 16)
        }
        .frame(height: 16)
    }
}
