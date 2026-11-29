import Foundation
@testable import SkinCare
import Testing

/// skincare-docs/docs/new_new기획.md §3 예시 응답을 디코딩한다.
struct TrackingTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test func trackingKeepsGapsDaysAndProductEvents() throws {
        let tracking = try decode(Tracking.self, """
        {"period":"30d","from":"2026-10-31","to":"2026-11-29","tz":"Asia/Seoul","metric":"overall",
         "metrics":[{"code":"overall","label":"종합","available":true},{"code":"moisture","label":"수분","available":false},
                    {"code":"future","label":"?","available":true}],
         "points":[{"date":"2026-11-20","analysisId":"a","value":58},{"date":"2026-11-24","analysisId":"b","value":61},
                   {"date":"bad","analysisId":"x","value":50},{"date":"2026-11-25","analysisId":"y","value":140}],
         "days":[
          {"date":"2026-11-29","representativeAnalysisId":"c","analyses":[
            {"analysisId":"c","createdAt":"2026-11-29T00:12:33Z","status":"COMPLETED","valid":true,"invalidReason":null,
             "diseaseLabel":"아토피","overallScore":63,"isDemo":false,"sleepHours":6,"productCount":3}]},
          {"date":"2026-11-27","representativeAnalysisId":null,"analyses":[
            {"analysisId":"f","createdAt":"2026-11-27T11:02:00Z","status":"FAILED","valid":false,"invalidReason":"failed",
             "diseaseLabel":"여드름","overallScore":null,"isDemo":false,"sleepHours":null,"productCount":3}]}],
         "productEvents":[
          {"date":"2026-11-24","type":"added","product":"레티놀 세럼","analysisId":"b","previousAnalysisId":"a"},
          {"date":"2026-11-24","type":"stopped","product":"토너","analysisId":"b","previousAnalysisId":"a"},
          {"date":"2026-11-24","type":"renamed","product":"?","analysisId":"b","previousAnalysisId":"a"}]}
        """)
        #expect(tracking.points.map(\.date) == ["2026-11-20", "2026-11-24"])
        #expect(tracking.metrics.map(\.code) == [.overall, .moisture])
        #expect(!tracking.isAvailable(.moisture) && tracking.isAvailable(.overall))
        #expect(tracking.day(containing: "f")?.representative?.invalidText == "분석 실패 · 점수 없음")
        #expect(tracking.day("2026-11-29")?.representative?.overallScore == 63)
        #expect(tracking.events(on: "2026-11-24").map(\.type) == [.added, .stopped])
        #expect(TrackingDate.range(from: tracking.from, to: tracking.to).count == 30)
    }

    @Test func insightsKeepObservationsSeparateFromWithholding() throws {
        let report = try decode(InsightReport.self, """
        {"period":"7d","from":"2026-11-23","to":"2026-11-29","status":"withheld",
         "withheldReasons":[{"code":"insufficient_records","message":"비교할 기록이 부족해요."}],
         "basis":{"analysisCount":2,"validDayCount":2,"metric":"overall"},"observations":[],
         "nextActions":["사진을 며칠 더 찍어 기록을 모아 주세요."]}
        """)
        #expect(!report.isGenerated)
        #expect(report.withheldReasons.first?.code == "insufficient_records")

        let generated = try decode(InsightReport.self, """
        {"period":"30d","from":"2026-10-31","to":"2026-11-29","status":"generated","withheldReasons":[],
         "basis":{"analysisCount":9,"validDayCount":7},
         "observations":[{"kind":"sleep","text":"수면이 6시간 미만이었던 날의 평균이 5점 낮았어요.",
           "evidence":{"groupA":{"label":"수면 6시간 미만","days":3,"average":57},
                       "groupB":{"label":"수면 6시간 이상","days":4,"average":62},"analysisIds":["a","b"]}}],
         "nextActions":["다음 촬영 때도 수면 시간을 적어 주세요."]}
        """)
        #expect(generated.isGenerated)
        #expect(generated.observations.first?.evidenceLine == "수면 6시간 미만 3일 평균 57점 · 수면 6시간 이상 4일 평균 62점")
    }

    @Test func ingredientCandidatesExplainHoldReasons() throws {
        let result = try decode(IngredientCandidates.self, """
        {"asOf":"2026-11-29","candidates":[
          {"ingredient":"레티놀","status":"hold","holdReason":"simultaneous_changes","reason":"…",
           "products":[{"name":"레티놀 세럼","matchedProduct":"△△ 레티놀 세럼","usedFrom":"2026-11-24","usedTo":"2026-11-29",
                        "analysisCount":2}],"analysisIds":["b"]}],
         "unmatchedProducts":[{"name":"엄마가 준 크림","lastSeen":"2026-11-29"}]}
        """)
        #expect(result.candidates.first?.isWatch == false)
        #expect(result.candidates.first?.holdReasonLabel == "같은 기간 바뀐 제품이 여럿이에요")
        #expect(result.unmatchedProducts.map(\.name) == ["엄마가 준 크림"])
    }

    @Test func newAnalysisDoesNotPrefillLastNightsSleep() {
        let previous = Survey(gender: .female, ageBand: .twenties, sleepHours: 5, currentProducts: ["수분크림"])
        let next = previous.defaultsForNewAnalysis()
        #expect(next.sleepHours == nil)
        #expect(next.currentProducts == ["수분크림"])
    }

    @Test func trackingDatesReadInKoreanTime() throws {
        #expect(TrackingDate.short("2026-11-24") == "11.24 (화)")
        #expect(TrackingDate.spoken("2026-11-24") == "11월 24일")
        let lateUTC = try #require(ISO8601DateFormatter().date(from: "2026-11-28T15:30:00Z"))
        #expect(TrackingDate.string(lateUTC) == "2026-11-29")
    }
}
