import Foundation

struct SkinCheck: Codable, Sendable, Equatable {
    enum Level: String, Codable, Sendable, CaseIterable {
        case none, mild, marked

        var photoLabel: String {
            switch self {
            case .none: "각질 없음"
            case .mild: "약간 보임"
            case .marked: "뚜렷하게 보임"
            }
        }

        var tightnessLabel: String {
            switch self {
            case .none: "당김 없음"
            case .mild: "가끔 당김"
            case .marked: "자주 당김"
            }
        }
    }

    var visibleFlakes: Level?
    var tightness: Level?

    var hasAnswers: Bool { visibleFlakes != nil || tightness != nil }
}

struct SkinReferenceScores: Decodable, Sendable {
    struct Score: Decodable, Sendable {
        struct Factor: Decodable, Sendable {
            let label: String
            let answer: String
            let deduction: Int
        }

        let points: Int
        let factors: [Factor]
    }

    let hydration: Score?
    let skinCondition: Score?
}
