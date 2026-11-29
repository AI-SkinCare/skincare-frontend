import Foundation

struct SkinScoreTrend {
    enum Source {
        case survey
        case photo(version: String)

        func points(_ item: AnalysisListItem) -> Int? {
            switch self {
            case .survey: item.skinConditionScore
            case let .photo(version): item.photoSkinIndex?.version == version ? item.photoSkinIndex?.points : nil
            }
        }
    }

    struct Day: Identifiable {
        let offset: Int
        let label: String
        let points: Int?
        let segment: Int

        var id: Int { offset }
    }

    let days: [Day]

    static func startDate(through date: Date, calendar: Calendar) -> Date {
        let lastDay = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: -6, to: lastDay) ?? lastDay
    }

    init(
        through date: Date, currentPoints: Int?, history: [AnalysisListItem],
        source: Source = .survey, calendar: Calendar = .current
    ) {
        let start = Self.startDate(through: date, calendar: calendar)
        let lastDay = calendar.startOfDay(for: date)
        var latest: [Date: (time: Date, points: Int)] = [:]
        for item in history where (start...date).contains(item.createdAt) {
            guard let points = source.points(item), (0...100).contains(points) else { continue }
            let day = calendar.startOfDay(for: item.createdAt)
            if let saved = latest[day], saved.time >= item.createdAt { continue }
            latest[day] = (item.createdAt, points)
        }
        if let currentPoints, (0...100).contains(currentPoints) {
            latest[lastDay] = (date, currentPoints)
        }

        var segment = 0
        days = (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let parts = calendar.dateComponents([.month, .day], from: day)
            let points = latest[day]?.points
            if points == nil { segment += 1 }
            return Day(offset: offset, label: "\(parts.month ?? 0)/\(parts.day ?? 0)", points: points, segment: segment)
        }
    }
}
