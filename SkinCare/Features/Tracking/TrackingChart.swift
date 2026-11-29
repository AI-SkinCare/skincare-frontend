import Charts
import SwiftUI

/// 날짜별 좋은 방향 점수 그래프 (new_new기획 §2.6). x = 기간 전체 날짜(하루 1칸), y = 0–100.
/// 유효한 분석이 있는 날만 점을 찍고, 연속한 날만 선으로 잇는다(없는 날은 빈 구간). 색은 쓰지 않는다.
struct TrackingChart: View {
    let tracking: Tracking
    var selectedDate: String?
    var compact = false
    var onSelect: ((String) -> Void)?

    private var dates: [String] { TrackingDate.range(from: tracking.from, to: tracking.to) }

    private struct Plot: Identifiable {
        let index: Int
        let date: String
        let value: Int
        let segment: Int
        var id: Int { index }
    }

    private var plots: [Plot] {
        let indexOf = Dictionary(uniqueKeysWithValues: dates.enumerated().map { ($1, $0) })
        var segment = 0
        var previous: Int?
        return tracking.points.compactMap { point -> Plot? in
            guard let index = indexOf[point.date] else { return nil }
            if let previous, index != previous + 1 { segment += 1 }
            previous = index
            return Plot(index: index, date: point.date, value: point.value, segment: segment)
        }
    }

    var body: some View {
        let plots = plots
        let selectedIndex = selectedDate.flatMap { dates.firstIndex(of: $0) }
        return Chart {
            ForEach(plots) { plot in
                marks(for: plot, selectedIndex: selectedIndex)
            }
            if let selectedIndex, !compact {
                RuleMark(x: .value("선택", selectedIndex))
                    .foregroundStyle(Color.hairline)
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
        }
        .chartXScale(domain: 0...max(dates.count - 1, 1), range: .plotDimension(padding: compact ? 6 : 22))
        .chartYScale(domain: 0...100, range: .plotDimension(padding: compact ? 4 : 10))
        .chartXAxis { xAxis }
        .chartYAxis { yAxis }
        .chartOverlay { proxy in overlay(proxy) }
        .frame(height: compact ? 64 : 200)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(accessibilityPoints(plots))
        .accessibilityIdentifier(compact ? "home-week-chart" : "tracking-chart")
    }

    @ChartContentBuilder
    private func marks(for plot: Plot, selectedIndex: Int?) -> some ChartContent {
        LineMark(x: .value("날짜", plot.index), y: .value("점수", plot.value), series: .value("구간", plot.segment))
            .foregroundStyle(Color.ink)
            .lineStyle(StrokeStyle(lineWidth: compact ? 1.5 : 2))
        PointMark(x: .value("날짜", plot.index), y: .value("점수", plot.value))
            .foregroundStyle(Color.ink)
            .symbolSize(symbolSize(plot, selectedIndex: selectedIndex))
            .annotation(position: .top, spacing: 4) {
                if showsLabel(plot, selectedIndex: selectedIndex) {
                    Text("\(plot.value)").font(.pretendard(.medium, size: 10)).foregroundStyle(.ink)
                }
            }
    }

    private func symbolSize(_ plot: Plot, selectedIndex: Int?) -> CGFloat {
        if compact { return 24 }
        return plot.index == selectedIndex ? 90 : 44
    }

    private func showsLabel(_ plot: Plot, selectedIndex: Int?) -> Bool {
        !compact && (dates.count <= 7 || plot.index == selectedIndex)
    }

    @AxisContentBuilder
    private var xAxis: some AxisContent {
        AxisMarks(values: compact ? [] : axisIndices) { value in
            AxisValueLabel {
                if let index = value.as(Int.self), dates.indices.contains(index) {
                    Text(TrackingDate.axis(dates[index])).font(.pretendard(.medium, size: 10)).foregroundStyle(.textMuted)
                }
            }
        }
    }

    @AxisContentBuilder
    private var yAxis: some AxisContent {
        AxisMarks(position: .leading, values: compact ? [] : [0, 50, 100]) { value in
            AxisGridLine().foregroundStyle(Color.hairlineSoft)
            AxisValueLabel {
                if let points = value.as(Int.self) {
                    Text("\(points)").font(.pretendard(.medium, size: 10)).foregroundStyle(.textMuted)
                }
            }
        }
    }

    @ViewBuilder
    private func overlay(_ proxy: ChartProxy) -> some View {
        if onSelect != nil, !compact {
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onTapGesture { location in select(at: location, proxy: proxy, geometry: geometry) }
            }
        }
    }

    private func select(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let frame = proxy.plotFrame else { return }
        let x = location.x - geometry[frame].origin.x
        guard let raw: Double = proxy.value(atX: x) else { return }
        let index = min(max(Int(raw.rounded()), 0), dates.count - 1)
        if dates.indices.contains(index) { onSelect?(dates[index]) }
    }

    private var accessibilityTitle: String {
        "\(tracking.metric.displayLabel) 점수 그래프, \(TrackingDate.spoken(tracking.from))부터 \(TrackingDate.spoken(tracking.to))까지"
    }

    private func accessibilityPoints(_ plots: [Plot]) -> String {
        guard !plots.isEmpty else { return "점수가 있는 날이 없어요" }
        return plots.map { "\(TrackingDate.spoken($0.date)), \(tracking.metric.displayLabel) \($0.value)점" }.joined(separator: ". ")
    }

    private var axisIndices: [Int] {
        let count = dates.count
        guard count > 7 else { return Array(0..<count) }
        return Array(stride(from: 0, to: count, by: 7)) + [count - 1]
    }
}
