#if DEBUG
// 목 응답 분기가 많아 복잡도 규칙은 이 파일에서만 끈다 (Debug 전용)
// swiftlint:disable cyclomatic_complexity function_parameter_count function_body_length
import Foundation

/// `-MockAPI` 실행 시 백엔드 대신 응답한다. 응답 형식은 docs/new_common/api변경사항.md §1을 따른다.
final class MockURLProtocol: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let (status, body) = MockServer.respond(to: request)
        // 로딩 상태가 보이도록 약간 지연 (URL 로딩 스레드에서 실행되므로 블로킹해도 무방)
        let isSubmit = request.url?.path().hasSuffix("/analyses") == true && request.httpMethod == "POST"
        Thread.sleep(forTimeInterval: isSubmit ? 1.5 : 0.25)
        let headers = ["Content-Type": "application/json", "X-Request-Id": "mock-\(UUID().uuidString)"]
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

enum MockData {
    static let completedID = "01MOCKCOMPLETED00000000000"
    static let queuedID = "01MOCKQUEUED00000000000000"
    static let generatingID = "01MOCKGENERATING0000000000"
    static let uncertainID = "01MOCKUNCERTAIN00000000000"
    static let noConcernID = "01MOCKNOCONCERN00000000000"
    static let failedID = "01MOCKFAILED00000000000000"
    static let submittedID = "01MOCKNEW00000000000000000"
    static let demoID = "01MOCKDEMO0000000000000000"
    static let measureFailedID = "01MOCKMEASUREFAIL000000000"
    static let olderMeasuredID = "01MOCKOLD1000000000000000"
}

private enum MockServer {
    nonisolated(unsafe) static var submittedAt = Date()
    nonisolated(unsafe) static var retriedAt: Date?

    static func respond(to request: URLRequest) -> (Int, Data) {
        let path = request.url?.path().replacingOccurrences(of: "/api/v1", with: "") ?? ""
        let method = request.httpMethod ?? "GET"
        let parts = path.split(separator: "/").map(String.init)
        let route = "\(method) " + parts.enumerated().map { index, part in
            // 분석 ID 자리는 {id}로 바꿔서 분기
            index == 1 && parts.first == "analyses" ? "{id}" : part
        }.joined(separator: "/")
        let id = parts.count > 1 ? parts[1] : ""

        switch route {
        case "POST knowledge/search":
            // A fixed example for the in-app demo and UI tests.
            let text = "사용한 제품과 피부 편안함을 같은 날짜에 기록할 수 있어요."
            return ok(["kind": "guide", "asOf": "2026-11-24", "origin": "retrieved", "answer": text,
                       "answerSourceId": "DIARY", "sources": [["id": "DIARY", "title": "피부 일지 점수",
                       "text": text, "publisher": "SkinCare", "url": "https://github.com/AI-SkinCare/skincare-frontend"]]])
        case "POST auth/login", "POST auth/refresh":
            return ok(authSession)
        case "POST auth/signup":
            return ok(["userId": 42], status: 201)
        case "POST auth/logout", "DELETE users/me", "DELETE analyses/{id}":
            return (204, Data())
        case "GET users/me":
            return ok(["id": 42, "email": "dohee@example.com", "nickname": "도희",
                       "createdAt": "2026-09-28T02:11:00Z", "analysisCount": 6])
        case "GET system/status":
            return ok(["aiAvailable": !DebugLaunch.mockAIDown, "queueLength": 2, "estimatedWaitSec": 90,
                       "checkedAt": iso(Date())])
        case "GET analyses":
            return ok(analysisList)
        case "POST analyses":
            submittedAt = Date()
            return ok(analysisView(id: MockData.submittedID), status: 202)
        case "POST analyses/{id}/recommendation/retry":
            guard id == MockData.failedID else {
                return (409, json(["success": false, "error": ["code": "E4005", "message": "지금은 다시 요청할 수 없어요."]]))
            }
            retriedAt = Date()
            return ok(analysisView(id: id), status: 202)
        case "GET analyses/{id}":
            return ok(analysisView(id: id))
        case "GET analyses/{id}/trend":
            return ok(trend(id: id))
        case "GET tracking":
            return ok(MockTracking.tracking(period: query(request, "period") ?? "7d", metric: query(request, "metric") ?? "overall"))
        case "GET insights":
            return ok(MockTracking.insights(period: query(request, "period") ?? "7d"))
        case "GET ingredient-candidates":
            return ok(MockTracking.candidates())
        default:
            return (404, json(["success": false, "error": ["code": "E4003", "message": "결과를 찾을 수 없어요."]]))
        }
    }

    // MARK: - 응답 데이터

    private static var authSession: [String: Any] {
        [
            "accessToken": "mock-access", "expiresIn": 3600, "refreshToken": "mock-refresh",
            "user": ["id": 42, "email": "dohee@example.com", "nickname": "도희"],
        ]
    }

    private static let classes = ["건선", "아토피", "여드름", "정상", "주사", "지루"]
    private static let classesEn = ["psoriasis", "atopic", "acne", "normal", "rosacea", "seborrheic"]

    private static func disease(_ label: String, _ confidence: Double) -> [String: Any] {
        let rest = (1 - confidence) / 5
        var probabilities: [String: Double] = [:]
        for name in classes { probabilities[name] = name == label ? confidence : rest }
        let index = classes.firstIndex(of: label) ?? 0
        return [
            "label": label, "labelEn": classesEn[index], "confidence": confidence, "uncertain": confidence < 0.6,
            "probabilities": probabilities, "modelVersion": "densenet121_s2_3ea9506", "inferenceMs": 45,
        ]
    }

    private static var analysisList: [String: Any] {
        if DebugLaunch.mockEmpty {
            return ["items": [], "page": ["page": 1, "size": 20, "totalItems": 0, "totalPages": 0]]
        }
        let day: TimeInterval = 86_400
        let items: [[String: Any]] = [
            item(MockData.completedID, Date().addingTimeInterval(-3_600), "COMPLETED", "generated",
                 disease("아토피", 0.9), ["sensitivity"], skinConditionScore: 65),
            item(MockData.generatingID, Date().addingTimeInterval(-day * 2), "GENERATING", nil, disease("여드름", 0.82), []),
            item(MockData.noConcernID, Date().addingTimeInterval(-day * 5), "WITHHELD", "no_concern",
                 disease("정상", 0.9), [], skinConditionScore: 50),
            item(MockData.uncertainID, Date().addingTimeInterval(-day * 12), "WITHHELD", "uncertain", disease("아토피", 0.55), []),
            item(MockData.failedID, Date().addingTimeInterval(-day * 20), "FAILED", nil, disease("주사", 0.78), []),
            item(MockData.olderMeasuredID, Date().addingTimeInterval(-day * 33), "COMPLETED", "generated",
                 disease("지루", 0.71), ["sensitivity", "dryness"]),
        ]
        return ["items": items, "page": ["page": 1, "size": 20, "totalItems": items.count, "totalPages": 1]]
    }

    private static func item(_ id: String, _ date: Date, _ status: String, _ recommendationStatus: String?,
                             _ disease: [String: Any], _ concerns: [String], skinConditionScore: Int? = nil) -> [String: Any] {
        var brief: Any = NSNull()
        if let full = measurement(id: id) as? [String: Any] {
            brief = ["status": full["status"] ?? "measured", "isDemo": full["isDemo"] ?? false,
                     "overallScore": full["overallScore"] ?? NSNull(), "grade": full["grade"] ?? NSNull()]
        }
        var result: [String: Any] = ["analysisId": id, "createdAt": iso(date), "status": status,
                                     "recommendationStatus": recommendationStatus ?? NSNull(), "disease": disease,
                                     "concerns": concerns, "measurement": brief]
        if let skinConditionScore { result["skinConditionScore"] = skinConditionScore }
        return result
    }

    /// 분석별 상태. 새로 제출한 분석은 QUEUED(5초) → GENERATING(12초) → COMPLETED로 진행한다.
    private static func analysisView(id: String) -> [String: Any] {
        var status = "COMPLETED"
        var created = Date().addingTimeInterval(-3_600)
        var classification = disease("아토피", 0.9)

        switch id {
        case MockData.queuedID: status = "QUEUED"; created = Date().addingTimeInterval(-20)
        case MockData.generatingID: status = "GENERATING"; created = Date().addingTimeInterval(-40); classification = disease("여드름", 0.82)
        case MockData.uncertainID: status = "WITHHELD"; classification = disease("아토피", 0.55)
        case MockData.noConcernID: status = "WITHHELD"; classification = disease("정상", 0.9)
        case MockData.failedID:
            classification = disease("주사", 0.78)
            if let retriedAt {
                let elapsed = Date().timeIntervalSince(retriedAt)
                status = elapsed < 3 ? "QUEUED" : elapsed < 8 ? "GENERATING" : "COMPLETED"
                created = retriedAt
            } else {
                status = "FAILED"
            }
        case MockData.demoID: classification = disease("여드름", 0.86)
        case MockData.measureFailedID: classification = disease("주사", 0.8)
        case MockData.submittedID:
            created = submittedAt
            let elapsed = Date().timeIntervalSince(submittedAt)
            status = elapsed < 5 ? "QUEUED" : elapsed < 12 ? "GENERATING" : "COMPLETED"
        default: break
        }

        let tracked = MockTracking.record(id: id)
        if let tracked {
            created = tracked.createdAt
            status = tracked.status
            classification = disease(tracked.disease, 0.86)
        }

        let isFinal = ["COMPLETED", "WITHHELD", "FAILED"].contains(status)
        var recommendationStatus: Any = NSNull()
        switch (status, id) {
        case ("COMPLETED", _): recommendationStatus = "generated"
        case ("WITHHELD", MockData.noConcernID): recommendationStatus = "no_concern"
        case ("WITHHELD", _): recommendationStatus = "uncertain"
        default: break
        }

        var report: [String: Any] = [
            "analysisId": id,
            "status": status,
            "disease": classification,
            "recommendationStatus": recommendationStatus,
            "recommendation": status == "COMPLETED" ? recommendation : NSNull(),
            "guidance": ["COMPLETED", "WITHHELD"].contains(status) ? guidance : [],
            "error": status == "FAILED" ? ["code": "E3002", "message": "추천 생성 시간이 초과됐어요. 다시 요청해 주세요."] : NSNull(),
            "queuePosition": status == "QUEUED" ? 2 : NSNull(),
            "estimatedWaitSec": status == "QUEUED" ? 90 : NSNull(),
            "createdAt": iso(created),
            "completedAt": isFinal ? iso(created.addingTimeInterval(48)) : NSNull(),
            "measurement": tracked.map(trackedMeasurement) ?? measurement(id: id),
            "survey": [
                "gender": "female", "ageBand": "20s", "skinType": "dry",
                "waterIntakeLevel": "low", "sunExposureLevel": "high", "stressLevel": "medium",
                "concerns": ["sensitivity"], "currentProducts": tracked?.products ?? ["토너", "수분크림"],
                "note": "볼이 자주 붉어지고 당겨요", "sleepHours": tracked?.sleepHours ?? 6,
                "captureView": tracked?.isSide == true ? "side" : "front",
            ],
        ]
        if id == MockData.completedID {
            report["skinScores"] = [
                "hydration": [
                    "points": 80,
                    "factors": [
                        ["label": "사진에서 직접 확인한 건조 각질", "answer": "약간 보임", "deduction": 20],
                        ["label": "설문에서 답한 당김·건조함", "answer": "없음", "deduction": 0],
                    ],
                ],
                "skinCondition": [
                    "points": 65,
                    "factors": [
                        ["label": "사진에서 직접 확인한 건조 각질", "answer": "약간 보임", "deduction": 15],
                        ["label": "설문에서 답한 당김·건조함", "answer": "없음", "deduction": 0],
                        ["label": "설문에서 답한 가려움", "answer": "가끔", "deduction": 20],
                    ],
                ],
            ]
        }
        return report
    }

    private static let guidance = [
        "이미지 모델의 6종 분류 참고 결과이며 의학적 진단이 아닙니다. 분류 점수만으로 다른 질환을 배제할 수 없습니다.",
        "성분 추천은 화장품 수준의 보조 관리 정보입니다. 질환 확인과 치료는 피부과 전문의와 상담하세요.",
    ]

    private static var recommendation: [String: Any] {
        [
            "skinType": ["code": "dry", "label": "건성"],
            "concerns": [["code": "sensitivity", "label": "민감성(트러블/자극감)"]],
            "ingredients": [
                ["name": "쑥잎 추출물", "purpose": "예민해진 피부를 진정시키는 데 도움을 줄 수 있어요.", "priority": 1],
                ["name": "판테놀", "purpose": "피부 장벽을 지키는 데 도움을 줄 수 있어요.", "priority": 2],
                ["name": "세라마이드", "purpose": "수분이 빠져나가지 않게 잡아 주는 데 도움을 줄 수 있어요.", "priority": 3],
                ["name": "대나무추출물", "purpose": NSNull(), "priority": 4],
            ],
            "routine": [
                ["step": 1, "time": "morning", "action": "미온수로 가볍게 세안해요."],
                ["step": 2, "time": "daily", "action": "향료가 적은 진정 토너로 결을 정돈해요."],
                ["step": 3, "time": "morning", "action": "자극이 적은 자외선 차단제를 발라요."],
                ["step": 1, "time": "evening", "action": "저자극 클렌저로 부드럽게 씻어내요."],
                ["step": 2, "time": "evening", "action": "세라마이드 크림으로 보습을 마무리해요."],
                ["step": 1, "time": "anytime", "action": "뜨거운 물과 강한 각질 제거는 피해요."],
            ],
            "reasoning": [
                "건성 피부에 민감함을 고민으로 골라 주셨어요. 수분 섭취가 적고 자외선 노출이 많은 편이라 피부가 쉽게 당기고 예민해질 수 있어요.",
                "쑥잎 추출물과 판테놀은 예민해진 피부를 진정시키고 장벽을 지키는 데 쓰이는 성분이에요. 세라마이드는 보습을 오래 유지하는 데 도움을 줄 수 있어요.",
                "아침에는 자극이 적은 자외선 차단제를, 저녁에는 보습 크림으로 마무리해 주세요. 새 제품은 팔 안쪽에 먼저 발라 보고 사용하는 것이 좋아요.",
            ],
            "answer": "건성이면서 민감함이 고민이라면 진정과 보습을 함께 챙기는 게 좋아요. 쑥잎 추출물과 판테놀이 들어간 순한 제품으로 루틴을 단순하게 유지해 보세요. 자외선 차단도 잊지 마세요.",
            "inputNotes": ["나이는 연령대(20s) 중간값 25세로 추정"],
            "disclaimer": AppCopy.disclaimer,
            "filtered": true, "usedFallback": false, "modelVersion": "rec_sllm_v2", "inferenceMs": 47_038,
        ]
    }

    // MARK: - 피부 상태 측정 (추가기획 2026-11-29 §1.4 계산 규칙)

    private static let metricKeys = ["moisture", "elasticity", "pigmentation", "pore"]

    /// 원래 측정값 0–100 (수분·탄력·색소침착·모공). 분석별로 고정.
    private static func rawValues(id: String) -> [Int]? {
        switch id {
        case MockData.completedID, MockData.submittedID: [61, 74, 38, 45]
        case MockData.olderMeasuredID: [54, 72, 40, 47]
        case MockData.noConcernID: [72, 78, 30, 36]
        case MockData.generatingID, MockData.queuedID: [58, 66, 52, 61]
        case MockData.demoID: [70, 49, 43, 66]
        default: nil
        }
    }

    private static func grade(_ score: Int) -> String { score >= 70 ? "good" : score >= 40 ? "normal" : "care" }

    private static func scores(_ values: [Int]) -> [Int] {
        values.enumerated().map { index, value in index >= 2 ? 100 - value : value }
    }

    private static func overall(_ values: [Int]) -> Int {
        Int((Double(scores(values).reduce(0, +)) / 4).rounded(.toNearestOrAwayFromZero))
    }

    private static func summary(_ values: [Int]) -> [[String: Any]] {
        zip(metricKeys, zip(values, scores(values))).enumerated().map { index, pair in
            ["metric": pair.0, "value": pair.1.0, "score": pair.1.1, "grade": grade(pair.1.1), "lowerIsBetter": index >= 2]
        }
    }

    /// 분석별 측정. 실패 → unavailable, 불확실(측면 사진 가정) → not_supported, FAILED 분석은 구버전 행(null).
    private static func measurement(id: String) -> Any {
        switch id {
        case MockData.measureFailedID:
            return emptyMeasurement("unavailable", reason: "timeout")
        case MockData.uncertainID:
            return emptyMeasurement("not_supported", reason: "side_capture")
        case MockData.failedID:
            return NSNull()
        default: break
        }
        guard let values = rawValues(id: id) else { return NSNull() }
        let isDemo = id == MockData.demoID
        let offsets: [(String, [Int])] = [
            ("forehead", [-3, -3, -3, 6]), ("glabella", [2, 1, 4, 10]), ("cheek_left", [5, 2, 3, -7]),
            ("cheek_right", [6, 3, 6, -5]), ("chin", [-12, -4, -10, 2]),
        ]
        let regions: [[String: Any]] = isDemo ? [] : offsets.map { roi, delta in
            let regional = zip(values, delta).map { min(max($0 + $1, 0), 100) }
            return ["roi": roi, "overallScore": overall(regional), "grade": grade(overall(regional)), "summary": summary(regional)]
        }
        return [
            "status": "measured", "isDemo": isDemo, "overallScore": overall(values), "grade": grade(overall(values)),
            "summary": summary(values), "byRoi": regions, "confidence": isDemo ? 0.0 : 0.87,
            "modelVersion": isDemo ? "skin_reg_stub" : "skin_reg_v1", "unavailableReason": NSNull(),
        ] as [String: Any]
    }

    private static func emptyMeasurement(_ status: String, reason: String) -> [String: Any] {
        ["status": status, "isDemo": false, "overallScore": NSNull(), "grade": NSNull(), "summary": [], "byRoi": [],
         "confidence": NSNull(), "modelVersion": NSNull(), "unavailableReason": reason]
    }

    /// 완료 분석(1시간 전)은 33일 전 측정과 비교된다. 그 밖에는 비교할 이전 측정이 없다.
    private static func trend(id: String) -> [String: Any] {
        guard let values = rawValues(id: id), id != MockData.demoID else {
            let reason = id == MockData.demoID ? "current_is_demo" : "current_not_measured"
            return ["comparable": false, "reason": reason, "current": NSNull(), "previous": NSNull(), "delta": NSNull()]
        }
        func point(_ id: String, _ values: [Int], _ date: Date) -> [String: Any] {
            ["analysisId": id, "createdAt": iso(date), "overallScore": overall(values),
             "scores": Dictionary(uniqueKeysWithValues: zip(metricKeys, scores(values)))]
        }
        let current = point(id, values, Date().addingTimeInterval(-3_600))
        guard id == MockData.completedID, let before = rawValues(id: MockData.olderMeasuredID) else {
            return ["comparable": false, "reason": "no_previous", "current": current, "previous": NSNull(), "delta": NSNull()]
        }
        var delta = Dictionary(uniqueKeysWithValues: zip(metricKeys, zip(scores(values), scores(before)).map { $0 - $1 }))
        delta["overallScore"] = overall(values) - overall(before)
        return ["comparable": true, "reason": NSNull(), "current": current,
                "previous": point(MockData.olderMeasuredID, before, Date().addingTimeInterval(-86_400 * 33)), "delta": delta]
    }

    /// 추적 목 기록의 측정. 실패는 측정 없음, 측면은 not_supported, 데모는 isDemo.
    private static func trackedMeasurement(_ record: MockTracking.Record) -> Any {
        if record.isSide { return emptyMeasurement("not_supported", reason: "side_capture") }
        guard record.status != "FAILED", let overall = record.overall else { return emptyMeasurement("unavailable", reason: "ai_error") }
        let scores = metricKeys.map { record.score($0) ?? overall }
        let values = scores.enumerated().map { index, score in index >= 2 ? 100 - score : score }
        return [
            "status": "measured", "isDemo": record.isDemo, "overallScore": overall, "grade": grade(overall),
            "summary": summary(values), "byRoi": [], "confidence": record.isDemo ? 0.0 : 0.87,
            "modelVersion": record.isDemo ? "skin_reg_stub" : "skin_reg_v1", "unavailableReason": NSNull(),
        ] as [String: Any]
    }

    private static func query(_ request: URLRequest, _ name: String) -> String? {
        request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
            .queryItems?.first { $0.name == name }?.value
    }

    // MARK: - 유틸

    private static func ok(_ data: Any, status: Int = 200) -> (Int, Data) {
        (status, json(["success": true, "data": data]))
    }

    private static func json(_ object: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    private static func iso(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle())
    }
}
// swiftlint:enable cyclomatic_complexity function_parameter_count function_body_length
#endif
