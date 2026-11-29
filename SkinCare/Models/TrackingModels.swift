// API 필드 이름(`from`·`to`)과 응답 중첩을 그대로 따른다
// swiftlint:disable identifier_name nesting
import Foundation

// 피부 추적 (skincare-docs/docs/new_new기획.md §3). 모두 조회 전용 — 새 사용자 입력은 없다.
// 날짜·정렬·대표 분석·제품 변화는 서버가 계산한다. 앱은 받은 순서대로 그린다.

enum TrackingPeriod: String, CaseIterable, Sendable {
    case week = "7d", month = "30d"

    var title: String { self == .week ? "7일" : "30일" }
    var dayCount: Int { self == .week ? 7 : 30 }
}

/// 추적 지표 코드. `overall`은 종합 점수
enum TrackingMetric: String, Decodable, Sendable, UnknownCaseDecodable {
    case overall, moisture, elasticity, pigmentation, pore, unknown
    static let unknownCase = TrackingMetric.unknown
    static let displayOrder: [TrackingMetric] = [.overall, .moisture, .elasticity, .pigmentation, .pore]

    var displayLabel: String {
        switch self {
        case .overall: "종합"
        case .moisture: "수분"
        case .elasticity: "탄력"
        case .pigmentation: "색소침착"
        case .pore: "모공"
        case .unknown: "기타"
        }
    }
}

/// `YYYY-MM-DD` 날짜 문자열 ↔ 화면 표기. 서버 날짜는 이미 사용자 시간대 기준이다.
enum TrackingDate {
    /// 날짜 기준 시간대. 앱 표시 규칙(항상 KST)과 같게 서버에 `tz`로 보낸다 (기획 §3.1 기본값 Asia/Seoul).
    static var timeZone: TimeZone { Formatting.kst }

    private static let parser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    static func date(_ value: String) -> Date? { parser.date(from: value) }
    static func string(_ date: Date) -> String { parser.string(from: date) }

    /// 11.24 (화)
    static func short(_ value: String) -> String {
        guard let date = date(value) else { return value }
        let parts = calendar.dateComponents([.month, .day, .weekday], from: date)
        let weekday = ["일", "월", "화", "수", "목", "금", "토"][((parts.weekday ?? 1) - 1) % 7]
        return "\(parts.month ?? 0).\(parts.day ?? 0) (\(weekday))"
    }

    /// 11월 24일 — VoiceOver용
    static func spoken(_ value: String) -> String {
        guard let date = date(value) else { return value }
        let parts = calendar.dateComponents([.month, .day], from: date)
        return "\(parts.month ?? 0)월 \(parts.day ?? 0)일"
    }

    /// 11/24 — 그래프 축
    static func axis(_ value: String) -> String {
        guard let date = date(value) else { return value }
        let parts = calendar.dateComponents([.month, .day], from: date)
        return "\(parts.month ?? 0)/\(parts.day ?? 0)"
    }

    /// 오늘 · 어제 · 3일 전 · 11.2 (월)
    static func relative(_ date: Date, now: Date = Date()) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ..<1: return "오늘"
        case 1: return "어제"
        case 2...30: return "\(days)일 전"
        default: return short(string(date))
        }
    }

    /// from…to 사이 모든 날짜 (양 끝 포함)
    static func range(from: String, to: String) -> [String] {
        guard let start = date(from), let end = date(to), start <= end else { return [] }
        var result: [String] = []
        var day = start
        while day <= end, result.count < 400 {
            result.append(string(day))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }
}

// MARK: - GET /tracking (15)

struct Tracking: Decodable, Sendable {
    struct MetricOption: Decodable, Sendable, Hashable {
        let code: TrackingMetric
        let label: String
        let available: Bool
    }

    struct Point: Decodable, Sendable, Hashable {
        let date: String
        let analysisId: String
        let value: Int
    }

    let period: String
    let from: String
    let to: String
    let metric: TrackingMetric
    let metrics: [MetricOption]
    let points: [Point]
    let days: [TrackingDay]
    let productEvents: [ProductEvent]

    private enum CodingKeys: String, CodingKey { case period, from, to, metric, metrics, points, days, productEvents }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        period = try fields.decode(String.self, forKey: .period)
        from = try fields.decode(String.self, forKey: .from)
        to = try fields.decode(String.self, forKey: .to)
        metric = (try? fields.decode(TrackingMetric.self, forKey: .metric)) ?? .overall
        metrics = ((try? fields.decodeIfPresent([MetricOption].self, forKey: .metrics)) ?? []).filter { $0.code != .unknown }
        points = ((try? fields.decodeIfPresent([Point].self, forKey: .points)) ?? [])
            .filter { (0...100).contains($0.value) && TrackingDate.date($0.date) != nil }
        days = (try? fields.decodeIfPresent([TrackingDay].self, forKey: .days)) ?? []
        productEvents = ((try? fields.decodeIfPresent([ProductEvent].self, forKey: .productEvents)) ?? [])
            .filter { $0.type != .unknown }
    }

    func day(_ date: String) -> TrackingDay? { days.first { $0.date == date } }
    func day(containing analysisID: String) -> TrackingDay? {
        days.first { $0.analyses.contains { $0.analysisId == analysisID } }
    }
    func events(on date: String) -> [ProductEvent] { productEvents.filter { $0.date == date } }
    func isAvailable(_ metric: TrackingMetric) -> Bool { metrics.first { $0.code == metric }?.available ?? (metric == .overall) }

    /// 분석은 있는데 그래프에 쓸 수 있는 기록이 전부 데모 값인지
    var onlyDemo: Bool {
        points.isEmpty && !days.isEmpty && days.flatMap(\.analyses).contains { $0.invalidReason == "demo" }
            && !days.flatMap(\.analyses).contains { $0.valid }
    }
}

struct TrackingDay: Decodable, Sendable, Hashable {
    let date: String
    let representativeAnalysisId: String?
    let analyses: [TrackedAnalysis]

    var representative: TrackedAnalysis? {
        analyses.first { $0.analysisId == representativeAnalysisId } ?? analyses.last
    }
}

struct TrackedAnalysis: Decodable, Sendable, Hashable, Identifiable {
    let analysisId: String
    let createdAt: Date
    let status: AnalysisStatus
    let valid: Bool
    let invalidReason: String?
    let diseaseLabel: String?
    let overallScore: Int?
    let isDemo: Bool
    let sleepHours: Int?
    let productCount: Int

    var id: String { analysisId }

    private enum CodingKeys: String, CodingKey {
        case analysisId, createdAt, status, valid, invalidReason, diseaseLabel, overallScore, isDemo, sleepHours, productCount
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        analysisId = try fields.decode(String.self, forKey: .analysisId)
        createdAt = try fields.decode(Date.self, forKey: .createdAt)
        status = (try? fields.decode(AnalysisStatus.self, forKey: .status)) ?? .unknown
        valid = (try? fields.decode(Bool.self, forKey: .valid)) ?? false
        invalidReason = try? fields.decodeIfPresent(String.self, forKey: .invalidReason)
        diseaseLabel = try? fields.decodeIfPresent(String.self, forKey: .diseaseLabel)
        overallScore = try? fields.decodeIfPresent(Int.self, forKey: .overallScore)
        isDemo = (try? fields.decodeIfPresent(Bool.self, forKey: .isDemo)) ?? false
        sleepHours = try? fields.decodeIfPresent(Int.self, forKey: .sleepHours)
        productCount = (try? fields.decodeIfPresent(Int.self, forKey: .productCount)) ?? 0
    }

    /// 그래프에 쓰이지 않은 이유 (기록 카드용)
    var invalidText: String? {
        guard !valid else { return nil }
        switch invalidReason {
        case "failed": return "분석 실패 · 점수 없음"
        case "demo": return "데모 값 · 그래프 제외"
        case "side_capture": return "측면 사진 · 그래프 제외"
        default: return "피부 점수 없음"
        }
    }
}

enum ProductEventType: String, Decodable, Sendable, UnknownCaseDecodable {
    case added, stopped, unknown
    static let unknownCase = ProductEventType.unknown

    var symbol: String { self == .added ? "▲" : "▽" }
    var label: String { self == .added ? "추가" : "중단" }
}

struct ProductEvent: Decodable, Sendable, Hashable {
    let date: String
    let type: ProductEventType
    let product: String
    let analysisId: String?
    let previousAnalysisId: String?
}

// MARK: - GET /insights (16)

struct InsightReport: Decodable, Sendable {
    struct Reason: Decodable, Sendable, Hashable {
        let code: String
        let message: String
    }

    struct Basis: Decodable, Sendable {
        let analysisCount: Int
        let validDayCount: Int
    }

    struct Observation: Decodable, Sendable, Hashable {
        enum Kind: String, Decodable, Sendable, UnknownCaseDecodable {
            case sleep, product, unknown
            static let unknownCase = Kind.unknown
            var label: String { self == .sleep ? "수면" : self == .product ? "제품" : "관찰" }
        }

        struct Evidence: Decodable, Sendable, Hashable {
            struct Group: Decodable, Sendable, Hashable {
                let label: String?
                let days: Int
                let average: Int
            }
            let groupA, groupB, before, after: Group?
            let product: String?
            let analysisIds: [String]
        }

        let kind: Kind
        let text: String
        let evidence: Evidence?

        /// 근거 한 줄: "수면 6시간 미만 3일 평균 57점 · 수면 6시간 이상 4일 평균 62점"
        var evidenceLine: String? {
            guard let evidence else { return nil }
            func describe(_ group: Evidence.Group?, _ fallback: String) -> String? {
                group.map { "\($0.label ?? fallback) \($0.days)일 평균 \($0.average)점" }
            }
            let parts = [describe(evidence.groupA, "A"), describe(evidence.groupB, "B"),
                         describe(evidence.before, "전"), describe(evidence.after, "후")].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
    }

    let period: String
    let from: String
    let to: String
    let status: String
    let withheldReasons: [Reason]
    let basis: Basis?
    let observations: [Observation]
    let nextActions: [String]

    private enum CodingKeys: String, CodingKey {
        case period, from, to, status, withheldReasons, basis, observations, nextActions
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        period = try fields.decode(String.self, forKey: .period)
        from = try fields.decode(String.self, forKey: .from)
        to = try fields.decode(String.self, forKey: .to)
        status = (try? fields.decode(String.self, forKey: .status)) ?? "withheld"
        withheldReasons = (try? fields.decodeIfPresent([Reason].self, forKey: .withheldReasons)) ?? []
        basis = try? fields.decodeIfPresent(Basis.self, forKey: .basis)
        observations = ((try? fields.decodeIfPresent([Observation].self, forKey: .observations)) ?? [])
            .filter { $0.kind != .unknown && !$0.text.isEmpty }
        nextActions = (try? fields.decodeIfPresent([String].self, forKey: .nextActions)) ?? []
    }

    var isGenerated: Bool { status == "generated" && !observations.isEmpty }
}

// MARK: - GET /ingredient-candidates (17)

struct IngredientCandidates: Decodable, Sendable {
    struct Candidate: Decodable, Sendable, Hashable {
        struct Product: Decodable, Sendable, Hashable {
            let name: String
            let matchedProduct: String?
            let usedFrom: String?
            let usedTo: String?
            let analysisCount: Int
        }

        let ingredient: String
        let status: String
        let holdReason: String?
        let reason: String
        let products: [Product]
        let analysisIds: [String]

        var isWatch: Bool { status == "watch" }
        var statusLabel: String { isWatch ? "계속 살펴볼 성분" : "보류" }
        var holdReasonLabel: String? {
            switch holdReason {
            case "simultaneous_changes": "같은 기간 바뀐 제품이 여럿이에요"
            case "insufficient_records": "기록이 부족해요"
            case "avoid_listed": "피할 성분과 겹쳐요"
            case "unmatched": "전성분을 확인하지 못했어요"
            default: nil
            }
        }
    }

    struct UnmatchedProduct: Decodable, Sendable, Hashable {
        let name: String
        let lastSeen: String?
    }

    let asOf: String?
    let candidates: [Candidate]
    let unmatchedProducts: [UnmatchedProduct]

    private enum CodingKeys: String, CodingKey { case asOf, candidates, unmatchedProducts }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        asOf = try? fields.decodeIfPresent(String.self, forKey: .asOf)
        candidates = (try? fields.decodeIfPresent([Candidate].self, forKey: .candidates)) ?? []
        unmatchedProducts = (try? fields.decodeIfPresent([UnmatchedProduct].self, forKey: .unmatchedProducts)) ?? []
    }
}
// swiftlint:enable identifier_name nesting
