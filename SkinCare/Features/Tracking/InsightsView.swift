import SwiftUI

/// F07 AI 인사이트 (new_new기획 §2.7). 관찰과 다음 행동을 다른 카드로 나누고, 근거가 부족하면 보류 사유를 보여 준다.
struct InsightsView: View {
    @Environment(\.api) private var api
    @Environment(AppRouter.self) private var router
    @State private var period: TrackingPeriod = .month
    @State private var report: InsightReport?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                PillSegmentedControl(options: TrackingPeriod.allCases.map { ($0, $0.title) }, selection: $period)
                if let report {
                    content(report)
                } else if let errorMessage {
                    ErrorStateView(message: errorMessage) { Task { await load() } }
                } else {
                    LoadingStateView().frame(height: 200)
                }
                Text(AppCopy.insightNotice)
                    .appText(.caption).foregroundStyle(.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.vertical, Spacing.md)
        }
        .background(Color.canvas)
        .navigationTitle("AI 인사이트")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task(id: period) { await load() }
    }

    private func load() async {
        do {
            report = try await api.send(TrackingAPI.insights(period: period))
            errorMessage = nil
        } catch {
            if report == nil { errorMessage = error.userMessage }
        }
    }

    @ViewBuilder
    private func content(_ report: InsightReport) -> some View {
        if let basis = report.basis {
            Text("\(TrackingDate.axis(report.from)) ~ \(TrackingDate.axis(report.to)) · 분석 \(basis.analysisCount)건 중 "
                 + "점수가 있는 \(basis.validDayCount)일로 비교했어요")
                .appText(.bodySmall).foregroundStyle(.textMuted)
                .accessibilityIdentifier("insight-basis")
        }
        if report.isGenerated {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                SectionTitle(title: "관찰")
                ForEach(report.observations, id: \.self) { observation in
                    ObservationCard(observation: observation)
                }
            }
        }
        if !report.withheldReasons.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                SectionTitle(title: report.isGenerated ? "아직 보지 못한 것" : "판단 보류")
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(report.withheldReasons, id: \.self) { reason in
                        HStack(alignment: .top, spacing: Spacing.xs) {
                            Image(systemName: "pause.circle").font(.system(size: 14, weight: .medium)).padding(.top, 2)
                            Text(reason.message).appText(.body).fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(.ink)
                    }
                }
                .card(.soft, padding: Spacing.md, radius: Radius.sm)
                .accessibilityIdentifier("insight-withheld")
            }
        }
        if !report.nextActions.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                SectionTitle(title: "다음 행동")
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(Array(report.nextActions.enumerated()), id: \.offset) { index, action in
                        HStack(alignment: .top, spacing: Spacing.sm) {
                            Text("\(index + 1)").appText(.label).foregroundStyle(.onPrimary)
                                .frame(width: 20, height: 20).background(Color.ink, in: Circle())
                            Text(action).appText(.body).foregroundStyle(.ink).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .card(.outlined, padding: Spacing.md, radius: Radius.sm)
                .accessibilityIdentifier("insight-actions")
            }
        }
        if !report.isGenerated, report.basis?.analysisCount == 0 {
            Button("첫 분석 시작") { router.isCaptureFlowPresented = true }.buttonStyle(.primary)
        }
    }
}

private struct ObservationCard: View {
    let observation: InsightReport.Observation

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Chip(title: observation.kind.label)
            Text(observation.text).appText(.body).foregroundStyle(.ink).fixedSize(horizontal: false, vertical: true)
            if let line = observation.evidenceLine {
                Text("근거 · " + line).appText(.caption).foregroundStyle(.textMuted).fixedSize(horizontal: false, vertical: true)
            }
            if let ids = observation.evidence?.analysisIds, !ids.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.xs) {
                        Text("근거 기록").appText(.caption).foregroundStyle(.textMuted)
                        ForEach(ids, id: \.self) { id in
                            NavigationLink(value: AppRoute.record(date: nil, analysisID: id)) {
                                Text("기록 \((ids.firstIndex(of: id) ?? 0) + 1)").appText(.label).foregroundStyle(.ink)
                                    .padding(.horizontal, Spacing.sm).padding(.vertical, 6)
                                    .background(Color.canvasSoft, in: Capsule())
                            }
                        }
                    }
                }
            }
        }
        .card(.outlined, padding: Spacing.md, radius: Radius.sm)
        .accessibilityIdentifier("insight-observation-\(observation.kind.rawValue)")
    }
}
