import Charts
import SwiftUI

struct SkinScoreTrendView: View {
    @Environment(\.api) private var api
    @State private var trend: SkinScoreTrend?
    @State private var errorMessage: String?

    let referenceDate: Date
    let currentPoints: Int?
    var source: SkinScoreTrend.Source = .survey

    private var scoreTitle: String {
        switch source {
        case .survey: "피부 종합 참고 점수"
        case .photo: "사진 기반 피부 참고 점수"
        }
    }

    private var chartIdentifier: String {
        switch source {
        case .survey: "skin-week-chart"
        case .photo: "skin-photo-week-chart"
        }
    }

    var body: some View {
        Group {
            if let trend {
                content(trend)
            } else if let errorMessage {
                ErrorStateView(message: errorMessage) { Task { await load() } }
            } else {
                LoadingStateView()
            }
        }
        .background(Color.canvas)
        .navigationTitle("최근 7일 변화")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func content(_ trend: SkinScoreTrend) -> some View {
        let recorded = trend.days.filter { $0.points != nil }
        return ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                SectionTitle(title: scoreTitle)
                if case .photo = source {
                    Text("사진 왼쪽 볼의 탄력 추정값을 같은 모델로 비교해요.")
                        .appText(.bodySmall)
                        .foregroundStyle(.textMuted)
                }
                if let first = trend.days.first, let last = trend.days.last {
                    Text("\(first.label)–\(last.label) · 100점 만점")
                        .appText(.caption)
                        .foregroundStyle(.textMuted)
                }
                if recorded.isEmpty {
                    Text("이 기간에는 계산된 피부 점수가 없어요.")
                        .appText(.bodySmall)
                        .foregroundStyle(.textMuted)
                } else {
                    chart(trend, recorded: recorded)
                    if recorded.count > 1, let first = recorded.first, let last = recorded.last,
                       let from = first.points, let to = last.points {
                        Hairline()
                        HStack {
                            VStack(alignment: .leading, spacing: Spacing.xxs) {
                                Text("변화 요약").appText(.link)
                                Text("\(first.label) → \(last.label)").appText(.caption).foregroundStyle(.textMuted)
                            }
                            Spacer(minLength: Spacing.xs)
                            Text("\(from) → \(to)점").appText(.heading4)
                        }
                    }
                    Text("하루에 분석이 여러 번이면 계산된 마지막 점수를 표시해요.")
                        .appText(.caption)
                        .foregroundStyle(.textMuted)
                }
            }
            .card(.outlined, padding: Spacing.md, radius: Radius.sm)
            .padding(Spacing.screen)
        }
    }

    private func chart(_ trend: SkinScoreTrend, recorded: [SkinScoreTrend.Day]) -> some View {
        Chart(trend.days) { day in
            if let points = day.points {
                LineMark(x: .value("날짜", day.offset), y: .value("점수", points), series: .value("연속 기록", day.segment))
                    .foregroundStyle(Color.ink)
                PointMark(x: .value("날짜", day.offset), y: .value("점수", points))
                    .foregroundStyle(Color.ink)
                    .annotation(position: .top) { Text("\(points)").font(.caption2) }
            }
        }
        .chartXScale(domain: 0...6, range: .plotDimension(padding: 12))
        .chartYScale(domain: 0...100, range: .plotDimension(padding: 12))
        .chartXAxis {
            AxisMarks(values: trend.days.map(\.offset)) { value in
                AxisValueLabel {
                    if let offset = value.as(Int.self), let day = trend.days.first(where: { $0.offset == offset }) {
                        Text(day.label).font(.caption2).foregroundStyle(.textMuted)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 25, 50, 75, 100]) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let points = value.as(Int.self) {
                        Text("\(points)").font(.caption2).foregroundStyle(.textMuted)
                    }
                }
            }
        }
        .frame(height: 210)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("최근 7일 \(scoreTitle) 그래프")
        .accessibilityValue(recorded.compactMap { day in day.points.map { "\(day.label) \($0)점" } }.joined(separator: ", "))
        .accessibilityIdentifier(chartIdentifier)
    }

    private func load() async {
        errorMessage = nil
        let calendar = Calendar.current
        let start = SkinScoreTrend.startDate(through: referenceDate, calendar: calendar)
        var history: [AnalysisListItem] = []
        var page = 1
        do {
            while !Task.isCancelled {
                let response = try await api.send(AnalysisAPI.list(page: page, size: 50))
                history.append(contentsOf: response.items)
                if page >= response.page.totalPages || response.items.isEmpty
                    || response.items.contains(where: { $0.createdAt < start }) { break }
                page += 1
            }
            guard !Task.isCancelled else { return }
            trend = SkinScoreTrend(
                through: referenceDate, currentPoints: currentPoints, history: history, source: source, calendar: calendar
            )
        } catch {
            if !Task.isCancelled { errorMessage = error.userMessage }
        }
    }
}
