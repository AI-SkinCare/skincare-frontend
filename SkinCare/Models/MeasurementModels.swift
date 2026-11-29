import Foundation

// 피부 상태 측정 (skincare-docs/docs/추가기획_20261129.md §1.4)
// 점수·등급은 서버가 계산해서 준다. 앱은 받은 값을 그대로 그린다.

enum MeasurementStatus: String, Decodable, Sendable, UnknownCaseDecodable {
    case measured
    /// AI 실패·시간 초과·형식 오류 — 분류·추천은 그대로 진행된다
    case unavailable
    /// 측면 사진 등 측정 대상이 아님
    case notSupported = "not_supported"
    case unknown
    static let unknownCase = MeasurementStatus.unknown
}

enum SkinGrade: String, Decodable, Sendable, UnknownCaseDecodable {
    case good, normal, care, unknown
    static let unknownCase = SkinGrade.unknown

    var displayLabel: String {
        switch self {
        case .good: "양호"
        case .normal: "보통"
        case .care: "관리 필요"
        case .unknown: "-"
        }
    }
}

enum SkinMetric: String, Decodable, Sendable, UnknownCaseDecodable {
    case moisture, elasticity, pigmentation, pore, unknown
    static let unknownCase = SkinMetric.unknown
    static let displayOrder: [SkinMetric] = [.moisture, .elasticity, .pigmentation, .pore]

    var displayLabel: String {
        switch self {
        case .moisture: "수분"
        case .elasticity: "탄력"
        case .pigmentation: "색소침착"
        case .pore: "모공"
        case .unknown: "기타"
        }
    }
}

/// 부위. 맵 위 점의 위치를 함께 가진다 (얼굴 윤곽 기준 0–1 좌표).
enum SkinRegion: String, Decodable, Sendable, UnknownCaseDecodable {
    case forehead, glabella
    case cheekLeft = "cheek_left"
    case cheekRight = "cheek_right"
    case chin, unknown
    static let unknownCase = SkinRegion.unknown
    static let displayOrder: [SkinRegion] = [.forehead, .glabella, .cheekLeft, .cheekRight, .chin]

    var displayLabel: String {
        switch self {
        case .forehead: "이마"
        case .glabella: "미간"
        case .cheekLeft: "왼볼"
        case .cheekRight: "오른볼"
        case .chin: "턱"
        case .unknown: "기타"
        }
    }

    /// 화면에 보이는 얼굴 기준 위치. 왼볼은 화면 왼쪽.
    var mapPosition: (x: Double, y: Double) {
        switch self {
        case .forehead: (0.5, 0.2)
        case .glabella: (0.5, 0.38)
        case .cheekLeft: (0.24, 0.58)
        case .cheekRight: (0.76, 0.58)
        case .chin: (0.5, 0.86)
        case .unknown: (0.5, 0.5)
        }
    }
}

struct MetricScore: Decodable, Sendable, Equatable {
    let metric: SkinMetric
    /// 원래 측정값 0–100
    let value: Int
    /// 좋은 방향으로 맞춘 값 0–100. 막대 길이·등급 기준
    let score: Int
    let grade: SkinGrade
    /// 색소침착·모공은 true — "측정값 NN · 낮을수록 좋아요"를 표시
    let lowerIsBetter: Bool
}

struct RegionScore: Decodable, Sendable, Equatable {
    let roi: SkinRegion
    let overallScore: Int
    let grade: SkinGrade
    let summary: [MetricScore]
}

/// `AnalysisView.measurement`. `null`이면 이 기능 전에 만든 분석이다.
struct Measurement: Decodable, Sendable, Equatable {
    let status: MeasurementStatus
    let isDemo: Bool
    let overallScore: Int?
    let grade: SkinGrade?
    let summary: [MetricScore]
    let byRoi: [RegionScore]
    let unavailableReason: String?

    init(status: MeasurementStatus, isDemo: Bool = false, overallScore: Int? = nil, grade: SkinGrade? = nil,
         summary: [MetricScore] = [], byRoi: [RegionScore] = [], unavailableReason: String? = nil) {
        self.status = status
        self.isDemo = isDemo
        self.overallScore = overallScore
        self.grade = grade
        self.summary = summary
        self.byRoi = byRoi
        self.unavailableReason = unavailableReason
    }

    private enum CodingKeys: String, CodingKey {
        case status, isDemo, overallScore, grade, summary, byRoi, unavailableReason
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        status = try fields.decode(MeasurementStatus.self, forKey: .status)
        isDemo = (try? fields.decodeIfPresent(Bool.self, forKey: .isDemo)) ?? false
        overallScore = try? fields.decodeIfPresent(Int.self, forKey: .overallScore)
        grade = try? fields.decodeIfPresent(SkinGrade.self, forKey: .grade)
        summary = Self.sorted((try? fields.decodeIfPresent([MetricScore].self, forKey: .summary)) ?? [])
        let regions = (try? fields.decodeIfPresent([RegionScore].self, forKey: .byRoi)) ?? []
        byRoi = SkinRegion.displayOrder.compactMap { region in
            regions.first { $0.roi == region }.map { RegionScore(roi: $0.roi, overallScore: $0.overallScore,
                                                                  grade: $0.grade, summary: Self.sorted($0.summary)) }
        }
        unavailableReason = try? fields.decodeIfPresent(String.self, forKey: .unavailableReason)
    }

    /// 4개 지표를 고정 순서로. 모르는 지표·범위 밖 값은 버린다.
    private static func sorted(_ items: [MetricScore]) -> [MetricScore] {
        SkinMetric.displayOrder.compactMap { metric in
            items.first { $0.metric == metric && (0...100).contains($0.score) && (0...100).contains($0.value) }
        }
    }

    /// 점수를 그릴 수 있는 측정인지
    var hasScores: Bool { status == .measured && overallScore != nil && !summary.isEmpty }
    /// 이전 측정과 비교할 수 있는 후보인지 (서버 비교 API를 부를지 결정)
    var canCompare: Bool { hasScores && !isDemo }
}

/// `ListItem.measurement` — 이력·홈 카드용 요약
struct MeasurementBrief: Decodable, Sendable, Equatable {
    let status: MeasurementStatus
    let isDemo: Bool
    let overallScore: Int?
    let grade: SkinGrade?

    var scoreLine: String? {
        guard status == .measured, let overallScore else { return nil }
        return "피부 점수 \(overallScore)" + (isDemo ? " · 데모" : "")
    }
}

// MARK: - 이전 측정과 비교

/// `GET /analyses/{id}/trend`
struct MeasurementTrend: Decodable, Sendable {
    struct Point: Decodable, Sendable {
        let analysisId: String
        let createdAt: Date
        let overallScore: Int
        /// 좋은 방향 점수 (`summary[].score`)
        let scores: [String: Int]

        func score(_ metric: SkinMetric) -> Int? { scores[metric.rawValue] }
    }

    let comparable: Bool
    let reason: String?
    let current: Point?
    let previous: Point?
    /// 좋은 방향 점수 차이. 양수 = 좋아짐
    let delta: [String: Int]?

    var isDisplayable: Bool { comparable && current != nil && previous != nil && delta != nil }
    var overallDelta: Int? { delta?["overallScore"] }
    func delta(_ metric: SkinMetric) -> Int? { delta?[metric.rawValue] }

    /// ▲3 · ▼2 · 변화 없음
    static func deltaText(_ value: Int) -> String {
        value > 0 ? "▲\(value)" : value < 0 ? "▼\(-value)" : "변화 없음"
    }

    static func deltaSpoken(_ value: Int) -> String {
        value > 0 ? "\(value)점 좋아짐" : value < 0 ? "\(-value)점 나빠짐" : "변화 없음"
    }
}
