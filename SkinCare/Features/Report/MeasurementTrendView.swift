import SwiftUI

/// SCR-11 이전 측정과 비교 (추가기획 2026-11-29 §1.3.3).
/// 변화량은 서버가 좋은 방향 점수 차이로 준다 — 양수면 항상 좋아짐.
struct MeasurementTrendView: View {
    let analysisID: String
    @Environment(\.api) private var api
    @State private var trend: MeasurementTrend?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let trend, trend.isDisplayable, let current = trend.current, let previous = trend.previous {
                content(trend, current: current, previous: previous)
            } else if trend != nil {
                EmptyStateView(systemImage: "chart.bar", title: "비교할 이전 측정이 없어요.",
                               message: "데모 값 측정이나 촬영 구도가 다른 측정은 비교하지 않아요.")
            } else if let errorMessage {
                ErrorStateView(message: errorMessage) { Task { await load() } }
            } else {
                LoadingStateView()
            }
        }
        .background(Color.canvas)
        .navigationTitle("이전 측정과 비교")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await load() }
    }

    private func load() async {
        do {
            trend = try await api.send(AnalysisAPI.trend(id: analysisID))
            errorMessage = nil
        } catch {
            errorMessage = error.userMessage
        }
    }

    private func content(_ trend: MeasurementTrend, current: MeasurementTrend.Point,
                         previous: MeasurementTrend.Point) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                summary(trend, current: current, previous: previous)
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    SectionTitle(title: "지표별 변화", caption: "회색 이전 · 검정 이번")
                    VStack(spacing: Spacing.md) {
                        ForEach(SkinMetric.displayOrder, id: \.self) { metric in
                            if let now = current.score(metric), let before = previous.score(metric) {
                                comparisonRow(metric, before: before, now: now, delta: trend.delta(metric) ?? now - before)
                            }
                        }
                    }
                    .card(.outlined, padding: Spacing.md, radius: Radius.sm)
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("▲는 좋아짐, ▼는 나빠짐이에요. 색소침착·모공은 측정값이 줄면 좋아진 것으로 표시해요.")
                    Text("막대는 모두 \"길수록 좋음\" 방향으로 맞췄어요. 데모 값 측정은 비교하지 않아요.")
                }
                .appText(.caption)
                .foregroundStyle(.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.vertical, Spacing.md)
        }
    }

    private func summary(_ trend: MeasurementTrend, current: MeasurementTrend.Point,
                         previous: MeasurementTrend.Point) -> some View {
        let delta = trend.overallDelta ?? current.overallScore - previous.overallScore
        return VStack(spacing: Spacing.sm) {
            HStack {
                Text(Formatting.shortDay(previous.createdAt))
                Spacer()
                Text(Formatting.shortDay(current.createdAt))
            }
            .appText(.caption)
            .foregroundStyle(.textMuted)
            HStack(alignment: .firstTextBaseline) {
                Text("\(previous.overallScore)").appText(.heading3).foregroundStyle(.textMuted)
                Spacer()
                Text(MeasurementTrend.deltaText(delta)).appText(.title).foregroundStyle(.ink)
                Spacer()
                Text("\(current.overallScore)").appText(.display).foregroundStyle(.ink)
            }
        }
        .card(.soft)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("종합 점수 이전 \(previous.overallScore)점, 이번 \(current.overallScore)점, \(MeasurementTrend.deltaSpoken(delta))")
        .accessibilityIdentifier("trend-summary")
    }

    private func comparisonRow(_ metric: SkinMetric, before: Int, now: Int, delta: Int) -> some View {
        HStack(spacing: Spacing.sm) {
            Text(metric.displayLabel).appText(.body).foregroundStyle(.ink).frame(width: 64, alignment: .leading)
            VStack(spacing: 4) {
                ProgressBar(value: before, color: .hairline, height: 6)
                ProgressBar(value: now, color: .ink, height: 6)
            }
            Text(MeasurementTrend.deltaText(delta))
                .appText(delta == 0 ? .caption : .link)
                .foregroundStyle(delta == 0 ? .textMuted : .ink)
                .frame(width: 64, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(metric.displayLabel)
        .accessibilityValue("이전 \(before)점, 이번 \(now)점, \(MeasurementTrend.deltaSpoken(delta))")
    }
}
