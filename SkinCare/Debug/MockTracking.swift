#if DEBUG
// swiftlint:disable function_body_length identifier_name large_tuple
import Foundation

/// 피부 추적 목 데이터 (new_new기획 §3.5 fixture). `-MockTracking <rich|sparse|simultaneous|demo|empty>`, 기본 rich.
/// 날짜는 오늘 기준 며칠 전으로 만든다. 계산 규칙(유효·대표 분석·제품 변화)은 기획 §3.1·§3.2를 따른다.
enum MockTracking {
    struct Record {
        let id: String
        let daysAgo: Int
        let hour: Int
        let status: String
        let invalidReason: String?
        let overall: Int?
        let sleepHours: Int?
        let products: [String]
        let disease: String

        var isDemo: Bool { invalidReason == "demo" }
        var isSide: Bool { invalidReason == "side_capture" }
        var valid: Bool { invalidReason == nil }

        var createdAt: Date {
            let calendar = TrackingDate.calendar
            let day = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: Date())) ?? Date()
            return calendar.date(byAdding: .hour, value: hour, to: day) ?? day
        }

        var date: String { TrackingDate.string(createdAt) }

        func score(_ metric: String) -> Int? {
            guard let overall else { return nil }
            let offset = ["moisture": 1, "elasticity": 8, "pigmentation": -2, "pore": -6][metric] ?? 0
            return min(max(overall + offset, 0), 100)
        }
    }

    static var scenario: String {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-MockTracking"), index + 1 < arguments.count else { return "rich" }
        return arguments[index + 1]
    }

    private static let base = ["수분크림", "비타 토너"]

    /// 시간 오름차순
    static var records: [Record] {
        func record(_ ago: Int, _ hour: Int, _ overall: Int?, sleep: Int?, products: [String],
                    status: String = "COMPLETED", invalid: String? = nil, disease: String = "아토피") -> Record {
            Record(id: String(format: "01MOCKTRK%02d%02d00000000000", ago, hour), daysAgo: ago, hour: hour, status: status,
                   invalidReason: invalid, overall: overall, sleepHours: sleep, products: products, disease: disease)
        }
        let withRetinol = base + ["레티놀 세럼"]
        let afterStop = ["수분크림", "레티놀 세럼"]
        switch scenario {
        case "empty":
            return []
        case "sparse":
            return [record(3, 9, 58, sleep: 6, products: base), record(0, 9, 61, sleep: 7, products: base)]
        case "simultaneous":
            return [
                record(20, 9, 55, sleep: 7, products: base), record(16, 9, 57, sleep: 6, products: base),
                record(13, 9, 56, sleep: 5, products: ["수분크림", "레티놀 세럼"]),
                record(9, 9, 59, sleep: 7, products: ["수분크림", "레티놀 세럼"]),
                record(2, 9, 60, sleep: 6, products: ["수분크림", "레티놀 세럼"]),
            ]
        default:
            let demo = scenario == "demo"
            let rows: [Record] = [
                record(28, 9, 55, sleep: 7, products: base),
                record(25, 21, 57, sleep: 6, products: base),
                record(21, 10, nil, sleep: 5, products: base, status: "FAILED", invalid: "failed", disease: "여드름"),
                record(17, 9, 58, sleep: 8, products: base),
                record(13, 20, 56, sleep: 5, products: withRetinol),
                record(10, 9, 59, sleep: 7, products: withRetinol, invalid: "side_capture"),
                record(5, 9, 61, sleep: 6, products: afterStop),
                record(2, 8, 58, sleep: 5, products: afterStop),
                record(2, 21, 60, sleep: 5, products: afterStop),
                record(0, 9, 63, sleep: 7, products: afterStop),
            ]
            guard demo else { return rows }
            return rows.map { row in
                row.invalidReason == nil
                    ? Record(id: row.id, daysAgo: row.daysAgo, hour: row.hour, status: row.status, invalidReason: "demo",
                             overall: row.overall, sleepHours: row.sleepHours, products: row.products, disease: row.disease)
                    : row
            }
        }
    }

    static func record(id: String) -> Record? { records.first { $0.id == id } }

    // MARK: - 15 tracking

    private static func bounds(_ period: String) -> (from: String, to: String, fromDate: Date) {
        let calendar = TrackingDate.calendar
        let today = calendar.startOfDay(for: Date())
        let days = period == "30d" ? 30 : 7
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        return (TrackingDate.string(start), TrackingDate.string(today), start)
    }

    static func tracking(period: String, metric: String) -> [String: Any] {
        let (from, to, start) = bounds(period)
        let all = records
        let inRange = all.filter { $0.createdAt >= start }
        let metrics: [[String: Any]] = ["overall", "moisture", "elasticity", "pigmentation", "pore"].map { code in
            ["code": code, "label": TrackingMetric(rawValue: code)?.displayLabel ?? code, "available": code != "moisture"]
        }
        let grouped = Dictionary(grouping: inRange, by: \.date)
        let representative = grouped.mapValues { rows in rows.filter(\.valid).max { $0.createdAt < $1.createdAt } }
        let points: [[String: Any]] = metric == "moisture" ? [] : grouped.keys.sorted().compactMap { date in
            guard let row = representative[date] ?? nil, let value = metric == "overall" ? row.overall : row.score(metric) else {
                return nil
            }
            return ["date": date, "analysisId": row.id, "value": value]
        }
        let days: [[String: Any]] = grouped.keys.sorted(by: >).map { date in
            let rows = (grouped[date] ?? []).sorted { $0.createdAt < $1.createdAt }
            return [
                "date": date, "representativeAnalysisId": (representative[date] ?? nil)?.id ?? NSNull(),
                "analyses": rows.map { row -> [String: Any] in
                    [
                        "analysisId": row.id, "createdAt": iso(row.createdAt), "status": row.status, "valid": row.valid,
                        "invalidReason": row.invalidReason ?? NSNull(), "diseaseLabel": row.disease,
                        "overallScore": row.status == "FAILED" ? NSNull() : (row.overall ?? NSNull()) as Any,
                        "isDemo": row.isDemo, "sleepHours": row.sleepHours ?? NSNull(), "productCount": row.products.count,
                    ]
                },
            ]
        }
        return ["period": period, "from": from, "to": to, "tz": TrackingDate.timeZone.identifier, "metric": metric,
                "metrics": metrics, "points": points, "days": days, "productEvents": productEvents(all, after: start)]
    }

    private static func productEvents(_ rows: [Record], after start: Date) -> [[String: Any]] {
        var events: [[String: Any]] = []
        for (previous, current) in zip(rows, rows.dropFirst()) where current.createdAt >= start {
            for product in current.products where !previous.products.contains(product) {
                events.append(["date": current.date, "type": "added", "product": product,
                               "analysisId": current.id, "previousAnalysisId": previous.id])
            }
            for product in previous.products where !current.products.contains(product) {
                events.append(["date": current.date, "type": "stopped", "product": product,
                               "analysisId": current.id, "previousAnalysisId": previous.id])
            }
        }
        return events
    }

    // MARK: - 16 insights

    static func insights(period: String) -> [String: Any] {
        let (from, to, start) = bounds(period)
        let rows = records.filter { $0.createdAt >= start }
        let validDays = Set(rows.filter(\.valid).map(\.date)).count
        var result: [String: Any] = [
            "period": period, "from": from, "to": to, "status": "withheld", "withheldReasons": [],
            "basis": ["analysisCount": rows.count, "validDayCount": validDays, "metric": "overall"],
            "observations": [], "nextActions": ["사진을 며칠 더 찍어 기록을 모아 주세요."],
        ]
        func withheld(_ code: String, _ message: String) -> [String: Any] {
            var copy = result
            copy["withheldReasons"] = [["code": code, "message": message]]
            return copy
        }
        switch scenario {
        case "empty", "sparse":
            return withheld("insufficient_records", "비교할 기록이 부족해요. 피부 점수가 있는 날이 \(max(3 - validDays, 1))일 더 필요해요.")
        case "demo":
            return withheld("demo_only", "측정 모델 준비 중이라 데모 값만 있어서 비교하지 않아요.")
        case "simultaneous":
            let day = records.first { $0.daysAgo == 13 }.map { TrackingDate.axis($0.date) } ?? ""
            result = withheld("simultaneous_changes", "\(day)에 제품 2개가 함께 바뀌어 어느 제품 때문인지 나눠 볼 수 없어요.")
            result["nextActions"] = ["제품은 한 번에 하나씩 바꾸고 1–2주 기록해 보세요."]
            return result
        default:
            break
        }
        let ids = rows.filter(\.valid).map(\.id)
        let retinolDay = records.first { $0.daysAgo == 13 }?.date ?? to
        var observations: [[String: Any]] = [[
            "kind": "sleep",
            "text": "수면이 6시간 미만이었던 날(2일)의 종합 점수 평균이 그 밖의 날(4일)보다 3점 낮았어요.",
            "evidence": ["groupA": ["label": "수면 6시간 미만", "days": 2, "average": 57],
                         "groupB": ["label": "수면 6시간 이상", "days": 4, "average": 60],
                         "analysisIds": Array(ids.suffix(4))],
        ]]
        var reasons: [[String: Any]] = []
        if period == "30d" {
            observations.append([
                "kind": "product",
                "text": "레티놀 세럼을 추가한 \(TrackingDate.axis(retinolDay)) 전 2일 평균 58점, 이후 2일 평균 60점이었어요.",
                "evidence": ["product": "레티놀 세럼", "eventDate": retinolDay, "type": "added",
                             "before": ["days": 2, "average": 58], "after": ["days": 2, "average": 60],
                             "analysisIds": Array(ids.prefix(5).suffix(4))],
            ])
        } else {
            reasons = [["code": "no_product_changes", "message": "이 기간에는 비교할 만한 제품 변화가 없어요."]]
        }
        result["status"] = "generated"
        result["withheldReasons"] = reasons
        result["observations"] = observations
        result["nextActions"] = ["다음 촬영 때도 설문에 어젯밤 수면 시간을 적어 주세요."]
            + (period == "30d" ? ["레티놀 세럼은 다른 제품을 바꾸지 않은 채로 1–2주 더 기록해 보세요."] : [])
        return result
    }

    // MARK: - 17 ingredient candidates

    static func candidates() -> [String: Any] {
        let rows = records
        guard let latest = rows.last else { return ["asOf": TrackingDate.string(Date()), "candidates": [], "unmatchedProducts": []] }
        let ids = rows.filter(\.valid).map(\.id)
        func product(_ name: String, matched: String) -> [String: Any] {
            let using = rows.filter { $0.products.contains(name) }
            return ["name": name, "matchedProduct": matched, "usedFrom": using.first?.date ?? NSNull(),
                    "usedTo": using.last?.date ?? NSNull(), "analysisCount": using.count]
        }
        var candidates: [[String: Any]] = []
        switch scenario {
        case "sparse":
            candidates = [["ingredient": "나이아신아마이드", "status": "hold", "holdReason": "insufficient_records",
                           "reason": "이 성분이 든 제품을 쓴 기록이 아직 2건이라 판단을 보류해요.",
                           "products": [product("비타 토너", matched: "○○ 비타 토너 200ml")], "analysisIds": ids]]
        case "simultaneous":
            candidates = [["ingredient": "레티놀", "status": "hold", "holdReason": "simultaneous_changes",
                           "reason": "레티놀 세럼을 추가한 날 비타 토너도 빠져서 판단을 보류해요.",
                           "products": [product("레티놀 세럼", matched: "△△ 레티놀 세럼 30ml")], "analysisIds": Array(ids.suffix(3))]]
        default:
            candidates = [
                ["ingredient": "세라마이드", "status": "watch",
                 "reason": "이 성분이 든 제품을 처음부터 계속 썼고, 이 제품은 바뀌지 않았어요.",
                 "products": [product("수분크림", matched: "□□ 세라 수분크림 50ml")], "analysisIds": ids],
                ["ingredient": "나이아신아마이드", "status": "watch",
                 "reason": "이 성분이 든 제품을 쓴 기간에 함께 바뀐 다른 제품이 없었어요.",
                 "products": [product("비타 토너", matched: "○○ 비타 토너 200ml")], "analysisIds": Array(ids.prefix(4))],
                ["ingredient": "레티놀", "status": "hold", "holdReason": "insufficient_records",
                 "reason": "레티놀 세럼을 쓴 뒤 피부 점수가 있는 날이 아직 적어 판단을 보류해요.",
                 "products": [product("레티놀 세럼", matched: "△△ 레티놀 세럼 30ml")], "analysisIds": Array(ids.suffix(3))],
            ]
        }
        let unmatched: [[String: Any]] = scenario == "rich" || scenario == "demo"
            ? [["name": "엄마가 준 크림", "lastSeen": latest.date]] : []
        return ["asOf": latest.date, "candidates": candidates, "unmatchedProducts": unmatched]
    }

    private static func iso(_ date: Date) -> String { date.formatted(Date.ISO8601FormatStyle()) }
}
// swiftlint:enable function_body_length identifier_name large_tuple
#endif
