import SwiftUI

/// F01 오늘의 피부 (new_new기획 §2.2). 최근 분석 + 최근 7일 미니 그래프 + 촬영·추적 버튼.
/// 분석이 0건이면 촬영 안내, 진행 중 분석이 있으면 맨 위에 진행 카드.
struct HomeView: View {
    @Environment(\.api) private var api
    @Environment(SessionStore.self) private var session
    @Environment(AppRouter.self) private var router
    @State private var model = HomeModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    TabHeader(title: "오늘의 피부") { BrandMark(size: 32) }
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(Formatting.dayWithWeekday(.now)).appText(.bodySmall).foregroundStyle(.textMuted)
                        Text("\(session.user?.nickname ?? "")님, 오늘 피부는 어떤가요.")
                            .appText(.title)
                            .foregroundStyle(.ink)
                    }
                }

                if !model.aiAvailable {
                    NoticeBanner(message: AppCopy.serverMaintenance, systemImage: "wrench.and.screwdriver")
                }

                if let latest = model.latest, latest.status.isInProgress {
                    progressCard(latest)
                }

                if model.isFirstUse {
                    firstUseCard
                    flowGuide
                } else {
                    recentSection
                    if let tracking = model.week, tracking.points.count >= 2 {
                        weekCard(tracking)
                    }
                    actions
                }
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.xl)
        }
        .background(Color.canvas)
        .refreshable { await model.load(api: api) }
        .task { await model.load(api: api) }
        .navigationTitle("오늘의 피부")
        .toolbar(.hidden, for: .navigationBar)
    }

    private func progressCard(_ item: AnalysisListItem) -> some View {
        NavigationLink(value: AppRoute.report(analysisID: item.analysisId)) {
            HStack(spacing: Spacing.sm) {
                ProgressView().tint(.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text("분석이 진행 중이에요").appText(.link).foregroundStyle(.ink)
                    Text("분류 결과는 먼저 볼 수 있어요. 추천은 만들어지는 대로 보여 드려요.")
                        .appText(.caption).foregroundStyle(.textMuted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.textFaint)
            }
            .card(.soft, padding: Spacing.md, radius: Radius.sm)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("home-progress")
    }

    /// 분석 0건: 촬영 안내 + 첫 분석 시작
    private var firstUseCard: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("첫 사진을 찍어 볼까요?").appText(.title).foregroundStyle(.ink)
                Text("찍은 날마다 설문과 AI 결과가 기록으로 쌓여 피부 변화를 볼 수 있어요.")
                    .appText(.bodySmall).foregroundStyle(.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(["정면에서 얼굴 전체가 보이게", "밝은 곳에서, 그림자 없이", "화장을 지운 맨얼굴로"], id: \.self) { tip in
                    Label(tip, systemImage: "checkmark").appText(.bodySmall).foregroundStyle(.ink)
                }
            }
            Button("첫 분석 시작") { router.isCaptureFlowPresented = true }
                .buttonStyle(.primary)
                .disabled(!model.aiAvailable)
        }
        .card(.soft)
    }

    private var actions: some View {
        VStack(spacing: Spacing.sm) {
            Button("오늘 사진 찍기") { router.isCaptureFlowPresented = true }
                .buttonStyle(.primary)
                .disabled(!model.aiAvailable)
            Button("피부 추적 보기") { router.showTracking(date: nil) }
                .buttonStyle(.outline)
        }
    }

    private func weekCard(_ tracking: Tracking) -> some View {
        Button { router.showTracking(date: nil) } label: {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text("최근 7일 종합 점수").appText(.link).foregroundStyle(.ink)
                    Spacer()
                    if let last = tracking.points.last {
                        Text("\(TrackingDate.axis(last.date)) \(last.value)점").appText(.caption).foregroundStyle(.textMuted)
                    }
                }
                TrackingChart(tracking: tracking, compact: true)
            }
            .card(.outlined, padding: Spacing.md, radius: Radius.sm)
        }
        .buttonStyle(PressableStyle())
    }

    @ViewBuilder
    private var recentSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            SectionTitle(title: "최근 분석")
            if let latest = model.latest {
                NavigationLink(value: AppRoute.report(analysisID: latest.analysisId)) {
                    RecentResultCard(item: latest)
                }
                .buttonStyle(PressableStyle())
            } else if let errorMessage = model.errorMessage {
                ErrorStateView(message: errorMessage) { Task { await model.load(api: api) } }
                    .card(.outlined)
            } else {
                RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                    .fill(Color.canvasSoft)
                    .frame(height: 112)
                    .redacted(reason: .placeholder)
            }
        }
    }

    /// 분석 흐름 안내: 촬영 → 6종 분류 → 성분 추천 (개정 수행계획서 1.1)
    private var flowGuide: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            SectionTitle(title: "이렇게 분석해요")
            VStack(spacing: 0) {
                ForEach(Array(FlowStep.all.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: Spacing.md) {
                        Image(systemName: step.icon)
                            .font(.system(size: 17, weight: .regular))
                            .foregroundStyle(.ink)
                            .frame(width: 40, height: 40)
                            .background(Color.canvasSoft, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.title).appText(.link).foregroundStyle(.ink)
                            Text(step.detail).appText(.caption).foregroundStyle(.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, 2)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, Spacing.sm)
                    .accessibilityElement(children: .combine)
                    if index < FlowStep.all.count - 1 { Hairline().padding(.leading, 56) }
                }
            }
            .padding(.horizontal, Spacing.md)
            .card(.outlined, padding: 0, radius: Radius.sm)
        }
    }
}

private struct FlowStep {
    let icon: String
    let title: String
    let detail: String

    static let all = [
        FlowStep(icon: "camera.viewfinder", title: "얼굴 사진 촬영", detail: "정면·측면 중 하나를 고르고 얼굴 전체가 보이게 찍어요."),
        FlowStep(icon: "square.grid.3x2", title: "6종 이미지 분류",
                 detail: "건선 · 아토피 · 여드름 · 정상 · 주사 · 지루 중 가장 가까운 결과를 보여줘요."),
        FlowStep(icon: "drop", title: "성분 · 관리법 추천", detail: "분류 결과와 설문을 바탕으로 맞는 성분과 루틴을 추천해요."),
    ]
}

private struct RecentResultCard: View {
    let item: AnalysisListItem

    var body: some View {
        HStack(spacing: Spacing.md) {
            DiseaseTile(disease: item.disease, size: 60)
            VStack(alignment: .leading, spacing: 6) {
                Text(TrackingDate.relative(item.createdAt))
                    .appText(.caption)
                    .foregroundStyle(.textMuted)
                HStack(spacing: Spacing.xs) {
                    Text(item.disease.label).appText(.link).foregroundStyle(.ink)
                    if let score = item.disease.confidencePoints {
                        Text("모델 분류 점수 \(score) / 100점").appText(.caption).foregroundStyle(.textMuted)
                    }
                }
                MeasurementScoreLine(measurement: item.measurement)
                AnalysisStatusLine(status: item.status, recommendationStatus: item.recommendationStatus, concerns: item.concerns)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.textFaint)
        }
        .card(.outlined, padding: Spacing.md)
        .accessibilityElement(children: .combine)
        .accessibilityHint("결과 리포트 열기")
    }
}

@MainActor
@Observable
final class HomeModel {
    private(set) var status: SystemStatus?
    private(set) var latest: AnalysisListItem?
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    /// 최근 7일 종합 점수 (점 2개 미만이면 화면에서 숨김)
    private(set) var week: Tracking?

    /// 상태를 못 받아오면 막지 않는다 — 제출 시 서버가 E3001로 다시 막는다.
    var aiAvailable: Bool { status?.aiAvailable ?? true }
    /// 분석 0건 — 촬영 안내를 보여준다
    var isFirstUse: Bool { hasLoaded && latest == nil }

    func load(api: APIClient) async {
        async let statusResult = try? api.send(SystemAPI.status())
        async let weekResult = try? api.send(TrackingAPI.tracking(period: .week))
        do {
            let page = try await api.send(AnalysisAPI.list(page: 1, size: 1))
            latest = page.items.first
            hasLoaded = true
            errorMessage = nil
        } catch {
            if !hasLoaded { errorMessage = error.userMessage }
        }
        status = await statusResult
        week = await weekResult
    }
}
