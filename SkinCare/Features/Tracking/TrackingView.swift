import SwiftUI

/// F06 피부 추적 (new_new기획 §2.6). 기간·지표를 고르면 날짜별 그래프와 제품 변화를 보여 주고,
/// 날짜를 누르면 그날 요약 → F05 기록으로 이어진다. 입력 요소는 없다.
struct TrackingView: View {
    @Environment(\.api) private var api
    @Environment(AppRouter.self) private var router
    @State private var model = TrackingModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                TabHeader(title: "피부 추적")
                PillSegmentedControl(options: TrackingPeriod.allCases.map { ($0, $0.title) }, selection: $model.period)
                    .accessibilityIdentifier("tracking-period")
                content
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.xl)
        }
        .background(Color.canvas)
        .navigationTitle("피부 추적")
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await model.load(api: api) }
        .task(id: model.query) { await model.load(api: api) }
        .onAppear(perform: applyFocus)
        .onChange(of: router.trackingFocusDate) { _, _ in applyFocus() }
    }

    private func applyFocus() {
        guard let date = router.trackingFocusDate else { return }
        router.trackingFocusDate = nil
        model.focus(on: date)
    }

    @ViewBuilder
    private var content: some View {
        if let tracking = model.tracking {
            metricChips(tracking)
            if tracking.days.isEmpty {
                emptyState
            } else {
                chartCard(tracking)
                ProductLane(events: tracking.productEvents) { model.selectedDate = $0 }
                RecordedDays(tracking: tracking, selected: model.selectedDate) { model.selectedDate = $0 }
                SelectedDayCard(tracking: tracking, date: model.selectedDate)
            }
            links
        } else if let error = model.errorMessage {
            ErrorStateView(message: error) { Task { await model.load(api: api) } }
        } else {
            LoadingStateView().frame(height: 240)
        }
    }

    private func metricChips(_ tracking: Tracking) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.xs) {
                    ForEach(TrackingMetric.displayOrder, id: \.self) { metric in
                        let available = tracking.isAvailable(metric)
                        ChoiceChip(title: metric.displayLabel, isSelected: model.metric == metric) { model.metric = metric }
                            .disabled(!available)
                            .opacity(available ? 1 : 0.4)
                            .accessibilityHint(available ? "" : "검증 중이라 고를 수 없어요")
                    }
                }
            }
            if TrackingMetric.displayOrder.contains(where: { !tracking.isAvailable($0) }) {
                let names = TrackingMetric.displayOrder.filter { !tracking.isAvailable($0) }.map(\.displayLabel)
                Text("\(names.joined(separator: "·")) 지표는 검증 중이에요.").appText(.caption).foregroundStyle(.textMuted)
            }
        }
    }

    private func chartCard(_ tracking: Tracking) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(tracking.metric.displayLabel) 점수").appText(.link).foregroundStyle(.ink)
                Spacer()
                Text("\(TrackingDate.short(tracking.from)) – \(TrackingDate.short(tracking.to))")
                    .appText(.caption).foregroundStyle(.textMuted)
            }
            if tracking.points.isEmpty {
                Text(tracking.onlyDemo ? "측정 모델 준비 중이라 그래프를 그리지 않아요." : "이 기간에는 피부 점수가 있는 기록이 없어요.")
                    .appText(.bodySmall)
                    .foregroundStyle(.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .accessibilityIdentifier("tracking-chart-empty")
            } else {
                TrackingChart(tracking: tracking, selectedDate: model.selectedDate) { model.selectedDate = $0 }
                Text("점이 없는 날은 기록이 없거나 그래프에 쓰지 않은 기록(실패·데모·측면)이에요. 높을수록 좋아요.")
                    .appText(.caption).foregroundStyle(.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card(.outlined, padding: Spacing.md, radius: Radius.sm)
    }

    private var emptyState: some View {
        VStack(spacing: Spacing.lg) {
            EmptyStateView(systemImage: "chart.xyaxis.line", title: "피부 점수가 있는 기록이 아직 없어요.",
                           message: "사진을 찍으면 날짜별로 기록이 쌓여요.")
            Button("첫 분석 시작") { router.isCaptureFlowPresented = true }
                .buttonStyle(.primary)
        }
        .card(.outlined)
    }

    private var links: some View {
        VStack(spacing: Spacing.xs) {
            NavigationLink(value: AppRoute.insights) {
                LinkRowLabel(title: "AI 인사이트", systemImage: "sparkles")
            }
            Hairline()
            NavigationLink(value: AppRoute.history) {
                LinkRowLabel(title: "전체 기록", systemImage: "list.bullet")
            }
        }
        .buttonStyle(PressableStyle())
        .card(.outlined, padding: Spacing.md, radius: Radius.sm)
    }
}

/// NavigationLink 안에 넣는 메뉴 행 모양 (MenuRow는 버튼이라 링크 안에 못 넣는다)
struct LinkRowLabel: View {
    let title: String
    var systemImage: String?

    var body: some View {
        HStack(spacing: Spacing.sm) {
            if let systemImage {
                Image(systemName: systemImage).font(.system(size: 16, weight: .medium)).foregroundStyle(.ink).frame(width: 24)
            }
            Text(title).appText(.body).foregroundStyle(.ink)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.textFaint)
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

// MARK: - 상태

@MainActor
@Observable
final class TrackingModel {
    struct Query: Equatable { let period: TrackingPeriod; let metric: TrackingMetric }

    var period: TrackingPeriod = .week
    var metric: TrackingMetric = .overall
    var selectedDate: String?
    private(set) var tracking: Tracking?
    private(set) var errorMessage: String?

    var query: Query { Query(period: period, metric: metric) }

    func load(api: APIClient) async {
        do {
            let result = try await api.send(TrackingAPI.tracking(period: period, metric: metric))
            tracking = result
            errorMessage = nil
            if !result.isAvailable(metric) { metric = .overall }
            if selectedDate.map({ $0 < result.from || $0 > result.to }) ?? true {
                selectedDate = result.points.last?.date ?? result.days.first?.date
            }
        } catch {
            if tracking == nil { errorMessage = error.userMessage }
        }
    }

    /// 결과 화면에서 "피부 추적에서 보기"로 들어올 때. 7일 밖이면 30일로 넓힌다.
    func focus(on date: String) {
        let calendar = TrackingDate.calendar
        let weekStart = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: Date())).map(TrackingDate.string)
        if let weekStart, date < weekStart { period = .month }
        selectedDate = date
    }
}

// MARK: - 제품 레인

/// 그래프 아래 제품 변화: 추가 ▲, 중단 ▽ + 제품명. 같은 날 여러 개면 "+N".
struct ProductLane: View {
    let events: [ProductEvent]
    var onSelect: ((String) -> Void)?

    var body: some View {
        if !events.isEmpty {
            let dates = Array(Set(events.map(\.date))).sorted()
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("제품 변화").appText(.link).foregroundStyle(.ink)
                ForEach(dates, id: \.self) { date in
                    let items = events.filter { $0.date == date }
                    Button { onSelect?(date) } label: {
                        HStack(spacing: Spacing.sm) {
                            Text(TrackingDate.short(date)).appText(.caption).foregroundStyle(.textMuted)
                                .frame(width: 72, alignment: .leading)
                            if let first = items.first {
                                Text("\(first.type.symbol) \(first.product)").appText(.bodySmall).foregroundStyle(.ink)
                                    .lineLimit(1)
                            }
                            if items.count > 1 {
                                Text("+\(items.count - 1)").appText(.label).foregroundStyle(.ink)
                                    .padding(.horizontal, Spacing.xs).padding(.vertical, 2)
                                    .background(Color.canvasSoft, in: Capsule())
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(TrackingDate.spoken(date)), "
                                        + items.map { "\($0.product) \($0.type.label)" }.joined(separator: ", "))
                    .accessibilityIdentifier("product-event-\(date)")
                }
                Text("두 기록 사이에 바뀐 제품이에요. 정확히 언제 바꿨는지는 알 수 없어요.")
                    .appText(.caption).foregroundStyle(.textMuted)
            }
            .card(.outlined, padding: Spacing.md, radius: Radius.sm)
        }
    }
}

// MARK: - 기록한 날 · 선택한 날

/// 기록이 있는 날 칩 (그래프를 누르기 어려울 때도 날짜를 고를 수 있게)
private struct RecordedDays: View {
    let tracking: Tracking
    let selected: String?
    let onSelect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("기록한 날").appText(.link).foregroundStyle(.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.xs) {
                    ForEach(tracking.days.map(\.date).sorted(), id: \.self) { date in
                        ChoiceChip(title: TrackingDate.axis(date), isSelected: selected == date) { onSelect(date) }
                            .accessibilityLabel(TrackingDate.spoken(date))
                    }
                }
            }
        }
    }
}

private struct SelectedDayCard: View {
    let tracking: Tracking
    let date: String?

    var body: some View {
        if let date {
            if let day = tracking.day(date), let main = day.representative {
                NavigationLink(value: AppRoute.record(date: date, analysisID: nil)) {
                    HStack(alignment: .center, spacing: Spacing.md) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(TrackingDate.short(date)).appText(.link).foregroundStyle(.ink)
                            Text(summary(main, count: day.analyses.count)).appText(.bodySmall).foregroundStyle(.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                            if let note = main.invalidText {
                                Text(note).appText(.caption).foregroundStyle(.textMuted)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.textFaint)
                    }
                    .card(.soft, padding: Spacing.md, radius: Radius.sm)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("tracking-selected-day")
            } else {
                Text("\(TrackingDate.short(date)) · 이 날은 기록이 없어요.")
                    .appText(.bodySmall).foregroundStyle(.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(.soft, padding: Spacing.md, radius: Radius.sm)
                    .accessibilityIdentifier("tracking-selected-day")
            }
        }
    }

    private func summary(_ item: TrackedAnalysis, count: Int) -> String {
        var parts: [String] = []
        if let score = item.overallScore { parts.append("피부 점수 \(score)" + (item.isDemo ? " · 데모" : "")) }
        if let sleep = item.sleepHours { parts.append("수면 \(sleep)시간") }
        parts.append("제품 \(item.productCount)개")
        if count > 1 { parts.append("분석 \(count)건") }
        return parts.joined(separator: " · ")
    }
}
