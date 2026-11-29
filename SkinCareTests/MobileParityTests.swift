import Foundation
@testable import SkinCare
import Testing

private final class TestResources {}

struct MobileParityTests {
    @Test func skinCheckIsSentForThisPhotoAndClearedForTheNextAnalysis() throws {
        var survey = Survey()
        survey.captureView = "front"
        survey.skinCheck = SkinCheck(visibleFlakes: .mild, tightness: SkinCheck.Level.none)
        survey.symptomProfile = SymptomProfile(itch: .frequent)
        let payload = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(survey.sanitized())) as? [String: Any])
        #expect(payload["skinCheck"] as? [String: String] == ["visibleFlakes": "mild", "tightness": "none"])
        #expect((payload["symptomProfile"] as? [String: String])?["itch"] == "frequent")
        #expect(survey.defaultsForNewAnalysis().skinCheck == nil)
        #expect(survey.defaultsForNewAnalysis().symptomProfile == nil)
        survey.skinCheck = SkinCheck()
        #expect(survey.sanitized().skinCheck == nil)
    }

    @Test func skinReferenceScoresDecodeWithoutAnIngredientRecommendation() throws {
        let data = Data("""
        {"analysisId":"sample","status":"WITHHELD","createdAt":"2026-11-29T03:00:00Z",
         "disease":{"label":"정상","labelEn":"normal","confidence":0.41,"uncertain":true,"probabilities":{}},
         "skinScores":{"hydration":{"points":80,"factors":[{"label":"사진에서 직접 확인한 건조 각질","answer":"약간 보임","deduction":20}]},
                       "skinCondition":null}}
        """.utf8)
        let result = try JSONCoding.decoder().decode(AnalysisView.self, from: data)
        #expect(result.skinScores?.hydration?.points == 80)
        #expect(result.skinScores?.hydration?.factors.first?.deduction == 20)
        #expect(result.skinScores?.skinCondition == nil)
        #expect(!result.canDisplayRecommendation)
    }

    @Test func weeklySkinTrendKeepsOnlyTheLatestScoredAnalysisEachDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let disease = Disease(label: "정상", labelEn: .normal, confidence: 0.22, uncertain: true, probabilities: [:])
        func item(_ day: Int, _ hour: Int, _ points: Int?) throws -> AnalysisListItem {
            let time = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour)))
            return AnalysisListItem(analysisId: "\(day)-\(hour)", createdAt: time, status: .withheld,
                                    recommendationStatus: .uncertain, disease: disease, concerns: [],
                                    skinConditionScore: points)
        }
        let history = try [
            item(29, 15, 90), item(29, 9, 60), item(27, 9, 500), item(26, 9, 66),
            item(25, 9, nil), item(24, 9, 0), item(23, 12, 75), item(23, 8, 70), item(22, 9, 99),
        ]
        let anchor = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 12)))
        let week = SkinScoreTrend(through: anchor, currentPoints: 65, history: history, calendar: calendar)
        #expect(week.days.map(\.points) == [75, 0, nil, 66, nil, nil, 65])
        #expect(week.days.first?.label == "11/23")
        #expect(week.days[0].segment == week.days[1].segment)
        #expect(week.days[1].segment != week.days[3].segment)
    }

    @Test(arguments: ["front", "side"])
    func selectedAngleIsSentInThePhotoUpload(_ angle: String) {
        var answers = Survey()
        answers.captureView = angle
        let isSide = angle == "side"
        let bytes: [UInt8] = isSide ? [0x89, 0x50, 0x4e, 0x47] : [0xff, 0xd8, 0xff]
        let request = AnalysisAPI.submit(image: Data(bytes), format: isSide ? .png : .jpeg, survey: answers)
        guard case let .multipart(form) = request.body else {
            Issue.record("Expected a multipart photo upload")
            return
        }
        let payload = String(decoding: form.encoded(), as: UTF8.self)
        #expect(payload.contains("name=\"survey\""))
        #expect(payload.contains("\"captureView\":\"\(angle)\""))
        #expect(payload.contains(isSide ? "Content-Type: image/png" : "Content-Type: image/jpeg"))
    }

    @Test func photoTrendDoesNotReadSurveyOrUnsupportedIndexVersions() throws {
        let json = """
        {"items":[
          {"analysisId":"photo","createdAt":"2026-11-26T10:00:00Z","status":"WITHHELD","concerns":[],
           "disease":{"label":"정상","labelEn":"normal","confidence":0.61,"uncertain":false,"probabilities":{}},
           "skinConditionScore":91,"photoSkinIndex":{"points":59,"version":"aihub-71645-cheek-r2-v1"}},
          {"analysisId":"survey","createdAt":"2026-11-27T10:00:00Z","status":"WITHHELD","concerns":[],
           "disease":{"label":"정상","labelEn":"normal","confidence":0.61,"uncertain":false,"probabilities":{}},
           "skinConditionScore":80},
          {"analysisId":"unknown","createdAt":"2026-11-28T10:00:00Z","status":"WITHHELD","concerns":[],
           "disease":{"label":"정상","labelEn":"normal","confidence":0.61,"uncertain":false,"probabilities":{}},
           "skinConditionScore":70,"photoSkinIndex":{"points":25,"version":"unknown"}}
        ],"page":{"page":1,"size":50,"totalItems":3,"totalPages":1}}
        """
        let page = try JSONCoding.decoder().decode(AnalysisPage.self, from: Data(json.utf8))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let anchor = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 12)))
        let version = try #require(page.items.first?.photoSkinIndex?.version)
        let photo = SkinScoreTrend(
            through: anchor, currentPoints: 61, history: page.items, source: .photo(version: version), calendar: calendar
        )
        let survey = SkinScoreTrend(through: anchor, currentPoints: nil, history: page.items, calendar: calendar)
        #expect(photo.days.map(\.points) == [nil, nil, nil, 59, nil, nil, 61])
        #expect(survey.days.compactMap(\.points) == [91, 80, 70])
        #expect(page.items[2].photoSkinIndex == nil)
    }

    @Test func sideResultAndFreshSurvey() throws {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle(for: TestResources.self)
        #endif
        let url = try #require(bundle.url(forResource: "parity-side-result", withExtension: "json"))
        let result = try JSONCoding.decoder().decode(AnalysisView.self, from: Data(contentsOf: url))
        #expect(result.canDisplayRecommendation)
        #expect(result.disease.modelVersion == "dinov2_linear_875acf74c4")
        #expect(result.disease.confidencePoints == "79.3점")
        #expect(AnalysisDisplay.classificationContext(result.disease, captureView: result.survey?.captureView) == "측면 사진 · DINOv2")
        #expect(AnalysisDisplay.classificationReason(result.disease) == "‘정상’ 79.3점, 다음 후보 ‘아토피’ 12.0점으로 67.3점 차이가 났어요.")
        #expect(result.recommendation?.ingredients?.map(\.name) == ["글리세린", "세라마이드"])
        let evidence = try #require(result.recommendation?.ingredients?.first?.evidence)
        #expect(evidence.canDisplay && evidence.claimId == "E_GLY_MOIST")
        #expect(evidence.usageConditions.contains("무향의 완제품 보습제를 제품 표시대로 사용한다."))
        #expect(evidence.sources.contains { $0.webURL?.absoluteString == "https://pubmed.ncbi.nlm.nih.gov/18025807/" })
        #expect(result.recommendation?.ingredients?.last?.evidence == nil)
        #expect(result.recommendation?.routine?.map(\.time) == [.anytime, .anytime])
        let survey = try #require(result.survey)
        #expect(survey.captureView == "side")
        let next = survey.defaultsForNewAnalysis()
        #expect(next.captureView == nil && next.symptomProfile == nil)
        #expect(next.concerns == [.dryness] && next.skinType == .dry)
        let catalog = try #require(CareCatalog.bundled)
        #expect(catalog.generalSources[catalog.key("ceramide NP")]?.webURL?.lastPathComponent == "33984185")
        #expect(catalog.matched(["글리세롤"], avoiding: []).first?.labelNames["글리세린"] == "glycerin")
        #expect(catalog.care["여드름"] != nil && catalog.diet["general"] != nil)
        #expect(!catalog.matched(["Zinc Oxide"], avoiding: []).isEmpty)
        #expect(catalog.matched(["Zinc Oxide"], avoiding: ["GLYCERIN"]).isEmpty)
        #expect(catalog.matched(["Zinc Oxide"], avoiding: nil).isEmpty)
    }

    @Test func malformedEvidenceStillDisplaysTheIngredient() throws {
        let raw = Data(#"{"name":"글리세린","priority":1,"evidence":{"usageConditions":"wrong"}}"#.utf8)
        let ingredient = try JSONDecoder().decode(Ingredient.self, from: raw)
        #expect(ingredient.name == "글리세린" && ingredient.evidence == nil)
        for url in ["file:///tmp/file", "http://example.org", "https://user@example.org", "/relative"] {
            #expect(EvidenceSource(title: "원문", url: url, summary: nil).webURL == nil)
        }
    }

    @Test func bothServersMustBeReadyForSideUpload() throws {
        for (ai, side, allowed) in [(true, nil as Bool?, false), (true, false, false),
                                    (false, true, false), (true, true, true)] {
            var status: [String: Any] = ["aiAvailable": ai, "queueLength": 0]
            if let side { status["sideCaptureAvailable"] = side }
            let data = try JSONSerialization.data(withJSONObject: status)
            let value = try JSONDecoder().decode(SystemStatus.self, from: data)
            #expect(value.canAnalyzeSide == allowed)
        }
    }
}
