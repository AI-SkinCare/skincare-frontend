import SwiftUI

/// SCR-08 결과 리포트의 "피부 상태" 섹션 (추가기획 2026-11-29 §1.3.1).
/// 분류 결과와 별개 모델의 참고 수치다. 분류 라벨과 연결해 해석하지 않는다.
struct SkinConditionSection: View {
    let analysisID: String
    let measurement: Measurement
    @Environment(\.api) private var api
    @State private var trend: MeasurementTrend?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.xs) {
                Text(AppCopy.skinConditionTitle).appText(.title).foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                if measurement.hasScores && measurement.isDemo { Chip(title: "데모 값") }
                Spacer()
            }
            content
        }
        .task(id: analysisID) { await loadTrend() }
    }

    @ViewBuilder
    private var content: some View {
        switch measurement.status {
        case .measured where measurement.hasScores:
            if measurement.isDemo {
                NoticeBanner(message: AppCopy.measurementDemoNotice, systemImage: "info.circle")
            }
            OverallScoreCard(measurement: measurement)
            MetricRows(scores: measurement.summary)
                .card(.outlined, padding: Spacing.md, radius: Radius.sm)
            if !measurement.byRoi.isEmpty {
                RegionMapCard(regions: measurement.byRoi)
            }
            if trend?.isDisplayable == true {
                NavigationLink(value: AppRoute.trend(analysisID: analysisID)) {
                    Text("이전 측정과 비교")
                }
                .buttonStyle(.outline)
                .accessibilityIdentifier("measurement-trend-link")
            }
        case .notSupported:
            Text(AppCopy.measurementSideOnly).appText(.caption).foregroundStyle(.textMuted)
        default:
            NoticeBanner(message: AppCopy.measurementUnavailable)
        }
    }

    private func loadTrend() async {
        guard measurement.canCompare else { return }
        trend = try? await api.send(AnalysisAPI.trend(id: analysisID))
    }
}

// MARK: - 종합 점수

private struct OverallScoreCard: View {
    let measurement: Measurement

    var body: some View {
        let score = measurement.overallScore ?? 0
        let grade = measurement.grade ?? .unknown
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("종합 점수").appText(.caption).foregroundStyle(.textMuted)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
                Text("\(score)").appText(.display).foregroundStyle(.ink)
                Text("/ 100").appText(.bodySmall).foregroundStyle(.textMuted)
                Spacer()
                Text(grade.displayLabel).appText(.title).foregroundStyle(.ink)
            }
            ProgressBar(value: score, color: .ink, height: 8)
            Text(AppCopy.overallScoreExplanation)
                .appText(.caption)
                .foregroundStyle(.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(.soft)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("종합 점수 \(score)점, \(grade.displayLabel)\(measurement.isDemo ? ", 데모 값" : "")")
        .accessibilityIdentifier("measurement-overall")
    }
}

// MARK: - 지표 4줄

/// 지표 이름 · 좋은 방향 점수 막대 · 등급 텍스트. 등급은 색 대신 굵기로 구분한다 (관리 필요만 ink 굵게).
struct MetricRows: View {
    let scores: [MetricScore]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(scores, id: \.metric) { item in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    HStack(spacing: Spacing.sm) {
                        Text(item.metric.displayLabel)
                            .appText(.body)
                            .foregroundStyle(.ink)
                            .frame(width: 64, alignment: .leading)
                        ProgressBar(value: item.score, color: .ink, height: 8)
                        GradeLabel(grade: item.grade)
                            .frame(width: 64, alignment: .trailing)
                    }
                    if item.lowerIsBetter {
                        Text("측정값 \(item.value) · 낮을수록 좋아요")
                            .appText(.caption)
                            .foregroundStyle(.textMuted)
                            .padding(.leading, 64 + Spacing.sm)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.metric.displayLabel)
                .accessibilityValue("\(item.score)점, \(item.grade.displayLabel)"
                                    + (item.lowerIsBetter ? ", 측정값 \(item.value), 낮을수록 좋아요" : ""))
            }
        }
    }
}

struct GradeLabel: View {
    let grade: SkinGrade

    var body: some View {
        Text(grade.displayLabel)
            .appText(grade == .care ? .link : .bodySmall)
            .foregroundStyle(grade == .care ? .ink : .textMuted)
            .lineLimit(1)
    }
}

// MARK: - 부위별

private struct RegionMapCard: View {
    let regions: [RegionScore]
    @State private var selected: SkinRegion?

    var body: some View {
        let current = regions.first { $0.roi == selected } ?? regions[0]
        VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text("부위별").appText(.link).foregroundStyle(.ink)
                Text("점을 누르면 그 부위의 4개 지표를 보여줘요.").appText(.caption).foregroundStyle(.textMuted)
            }
            HStack(alignment: .center, spacing: Spacing.lg) {
                FaceMap(regions: regions, selected: current.roi) { selected = $0 }
                    .frame(width: 150, height: 196)
                GradeLegend()
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)

            Hairline()
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text(current.roi.displayLabel).appText(.link).foregroundStyle(.ink)
                    Spacer()
                    Text("\(current.overallScore)점").appText(.link).foregroundStyle(.ink)
                    GradeLabel(grade: current.grade)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("measurement-region-detail")
                MetricRows(scores: current.summary)
            }
        }
        .card(.outlined, padding: Spacing.md, radius: Radius.sm)
    }
}

private struct FaceMap: View {
    let regions: [RegionScore]
    let selected: SkinRegion
    let onSelect: (SkinRegion) -> Void

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                Ellipse()
                    .strokeBorder(Color.hairline, lineWidth: 1.5)
                ForEach(regions, id: \.roi) { region in
                    let position = region.roi.mapPosition
                    Button { onSelect(region.roi) } label: {
                        GradeDot(grade: region.grade, isSelected: region.roi == selected)
                            .frame(width: ControlSize.minTouch, height: ControlSize.minTouch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(x: size.width * position.x, y: size.height * position.y)
                    .accessibilityLabel(region.roi.displayLabel)
                    .accessibilityValue("\(region.overallScore)점, \(region.grade.displayLabel)")
                    .accessibilityAddTraits(region.roi == selected ? .isSelected : [])
                    .accessibilityIdentifier("measurement-region-\(region.roi.rawValue)")
                }
            }
        }
    }
}

/// 등급 점. 색 대신 채움으로 구분: 관리 필요 = ink 채움, 보통 = muted 채움, 양호 = 흰 점 + 테두리.
struct GradeDot: View {
    let grade: SkinGrade
    var isSelected = false
    var size: CGFloat = 16

    var body: some View {
        ZStack {
            if isSelected {
                Circle().strokeBorder(Color.ink, lineWidth: 1.5).frame(width: size + 10, height: size + 10)
            }
            switch grade {
            case .care: Circle().fill(Color.ink).frame(width: size, height: size)
            case .normal: Circle().fill(Color.textMuted).frame(width: size, height: size)
            default:
                Circle().fill(Color.canvas).frame(width: size, height: size)
                    .overlay(Circle().strokeBorder(Color.textMuted, lineWidth: 1.5))
            }
        }
    }
}

private struct GradeLegend: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ForEach([SkinGrade.good, .normal, .care], id: \.self) { grade in
                HStack(spacing: Spacing.xs) {
                    GradeDot(grade: grade, size: 12)
                    Text(grade.displayLabel).appText(.caption).foregroundStyle(.textMuted)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
