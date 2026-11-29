import Foundation

struct KnowledgeResult: Decodable, Sendable {
    struct Source: Decodable, Identifiable, Sendable {
        let id, title, text, publisher, url: String
    }
    let answer, asOf, origin: String
    let answerSourceId: String?
    let sources: [Source]
}

enum KnowledgeAPI {
    private struct Query: Encodable { let query: String; let kind: String }
    static func search(_ query: String, kind: String) -> APIRequest<KnowledgeResult> {
        APIRequest(method: .post, path: "/knowledge/search", body: .encoding(Query(query: query, kind: kind)))
    }
}

// 백엔드 API (docs/new_common/api변경사항.md §1)

enum AuthAPI {
    private struct Credentials: Encodable { let email: String; let password: String }
    private struct RefreshBody: Encodable { let refreshToken: String }

    static func signup(_ body: SignupRequest) -> APIRequest<SignupResponse> {
        APIRequest(method: .post, path: "/auth/signup", body: .encoding(body), requiresAuth: false)
    }

    static func login(email: String, password: String) -> APIRequest<AuthSession> {
        APIRequest(method: .post, path: "/auth/login",
                   body: .encoding(Credentials(email: email, password: password)), requiresAuth: false)
    }

    /// 쿠키 방식이면 본문 없이, 본문 방식(패치 A2)이면 저장된 토큰을 본문으로 보낸다.
    static func refresh(refreshToken: String?) -> APIRequest<AuthSession> {
        APIRequest(method: .post, path: "/auth/refresh",
                   body: refreshToken.map { .encoding(RefreshBody(refreshToken: $0)) } ?? .none,
                   requiresAuth: false)
    }

    static func logout(refreshToken: String?) -> APIRequest<EmptyResponse> {
        APIRequest(method: .post, path: "/auth/logout",
                   body: refreshToken.map { .encoding(RefreshBody(refreshToken: $0)) } ?? .none)
    }
}

enum UsersAPI {
    static func me() -> APIRequest<Me> {
        APIRequest(method: .get, path: "/users/me")
    }

    static func deleteMe() -> APIRequest<EmptyResponse> {
        APIRequest(method: .delete, path: "/users/me")
    }
}

enum PhotoUploadFormat: Sendable, Equatable {
    case jpeg, png

    var filename: String { self == .jpeg ? "face.jpg" : "face.png" }
    var mimeType: String { self == .jpeg ? "image/jpeg" : "image/png" }
}

enum AnalysisAPI {
    /// 사진 + 설문 제출 → 이미지 분류 → 추천 대기열 등록. 202 + AnalysisView
    static func submit(image: Data, format: PhotoUploadFormat = .jpeg, survey: Survey) -> APIRequest<AnalysisView> {
        var form = MultipartFormData()
        form.addFile(name: "image", filename: format.filename, mimeType: format.mimeType, data: image)
        let surveyJSON = (try? JSONEncoder().encode(survey.sanitized())).flatMap { String(data: $0, encoding: .utf8) }
        form.addField(name: "survey", value: surveyJSON ?? "{}")
        return APIRequest(method: .post, path: "/analyses", body: .multipart(form))
    }

    static func detail(id: String) -> APIRequest<AnalysisView> {
        APIRequest(method: .get, path: "/analyses/\(id)")
    }

    /// FAILED 분석만 가능. 저장된 분류로 추천만 다시 만든다.
    static func retryRecommendation(id: String) -> APIRequest<AnalysisView> {
        APIRequest(method: .post, path: "/analyses/\(id)/recommendation/retry")
    }

    static func list(page: Int, size: Int = 20) -> APIRequest<AnalysisPage> {
        APIRequest(method: .get, path: "/analyses",
                   queryItems: [URLQueryItem(name: "page", value: "\(page)"), URLQueryItem(name: "size", value: "\(size)")])
    }

    static func delete(id: String) -> APIRequest<EmptyResponse> {
        APIRequest(method: .delete, path: "/analyses/\(id)")
    }

    /// 같은 사용자의 이전 측정과 비교 (추가기획 §1.4). 비교할 수 없으면 `comparable=false`
    static func trend(id: String) -> APIRequest<MeasurementTrend> {
        APIRequest(method: .get, path: "/analyses/\(id)/trend")
    }
}

/// 피부 추적 조회 API 15·16·17 (new_new기획 §3). 모두 본인 데이터만, 새 입력 없음.
enum TrackingAPI {
    private static var tz: URLQueryItem { URLQueryItem(name: "tz", value: TrackingDate.timeZone.identifier) }

    static func tracking(period: TrackingPeriod, metric: TrackingMetric = .overall) -> APIRequest<Tracking> {
        APIRequest(method: .get, path: "/tracking", queryItems: [
            URLQueryItem(name: "period", value: period.rawValue), URLQueryItem(name: "metric", value: metric.rawValue), tz,
        ])
    }

    static func insights(period: TrackingPeriod) -> APIRequest<InsightReport> {
        APIRequest(method: .get, path: "/insights", queryItems: [URLQueryItem(name: "period", value: period.rawValue), tz])
    }

    static func ingredientCandidates() -> APIRequest<IngredientCandidates> {
        APIRequest(method: .get, path: "/ingredient-candidates", queryItems: [tz])
    }
}

enum SystemAPI {
    static func status() -> APIRequest<SystemStatus> {
        APIRequest(method: .get, path: "/system/status", requiresAuth: false)
    }
}
