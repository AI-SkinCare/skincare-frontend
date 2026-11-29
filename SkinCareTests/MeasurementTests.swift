import Foundation
@testable import SkinCare
import Testing

/// skincare-docs/docs/추가기획_20261129.md §1.4 예시 응답을 디코딩한다.
struct MeasurementTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: Data(json.utf8))
    }

    private let analysisPrefix = """
    {"analysisId":"01J9","status":"QUEUED","createdAt":"2026-10-15T09:12:33Z",
     "disease":{"label":"아토피","labelEn":"atopic","confidence":0.9,"uncertain":false,"probabilities":{}},
    """

    @Test func measuredResponseKeepsFixedOrderAndDropsUnknownParts() throws {
        let view = try decode(AnalysisView.self, analysisPrefix + """
        "measurement":{"status":"measured","isDemo":false,"overallScore":63,"grade":"normal",
          "summary":[
            {"metric":"pore","value":45,"score":55,"grade":"normal","lowerIsBetter":true},
            {"metric":"moisture","value":61,"score":61,"grade":"normal","lowerIsBetter":false},
            {"metric":"future","value":1,"score":1,"grade":"care","lowerIsBetter":false},
            {"metric":"elasticity","value":74,"score":74,"grade":"good","lowerIsBetter":false},
            {"metric":"pigmentation","value":38,"score":62,"grade":"normal","lowerIsBetter":true}],
          "byRoi":[
            {"roi":"chin","overallScore":55,"grade":"normal","summary":[]},
            {"roi":"lip","overallScore":40,"grade":"normal","summary":[]},
            {"roi":"forehead","overallScore":61,"grade":"normal","summary":[]}],
          "confidence":0.87,"modelVersion":"skin_reg_v1","unavailableReason":null}}
        """)
        let measurement = try #require(view.measurement)
        #expect(measurement.summary.map(\.metric) == [.moisture, .elasticity, .pigmentation, .pore])
        #expect(measurement.byRoi.map(\.roi) == [.forehead, .chin])
        #expect(measurement.hasScores && measurement.canCompare)
        #expect(measurement.summary[2].lowerIsBetter && measurement.summary[2].score == 62)
    }

    @Test func demoUnavailableAndMissingMeasurementsDoNotBreakTheReport() throws {
        let demo = try decode(AnalysisView.self, analysisPrefix + """
        "measurement":{"status":"measured","isDemo":true,"overallScore":53,"grade":"normal","summary":[
          {"metric":"moisture","value":70,"score":70,"grade":"good","lowerIsBetter":false}],"byRoi":[]}}
        """)
        #expect(demo.measurement?.hasScores == true)
        #expect(demo.measurement?.canCompare == false)

        let failed = try decode(AnalysisView.self, analysisPrefix + """
        "measurement":{"status":"unavailable","isDemo":false,"overallScore":null,"grade":null,"summary":[],"byRoi":[],
          "unavailableReason":"timeout"}}
        """)
        #expect(failed.measurement?.status == .unavailable)
        #expect(failed.measurement?.hasScores == false)

        let old = try decode(AnalysisView.self, analysisPrefix + "\"measurement\":null}")
        #expect(old.measurement == nil)

        let broken = try decode(AnalysisView.self, analysisPrefix + "\"measurement\":{\"summary\":3}}")
        #expect(broken.measurement == nil)
        #expect(broken.disease.label == "아토피")
    }

    @Test func historyLineShowsScoreOnlyWhenMeasured() throws {
        let measured = try decode(MeasurementBrief.self, #"{"status":"measured","isDemo":false,"overallScore":63,"grade":"normal"}"#)
        let demo = try decode(MeasurementBrief.self, #"{"status":"measured","isDemo":true,"overallScore":53,"grade":"normal"}"#)
        let failed = try decode(MeasurementBrief.self, #"{"status":"unavailable","isDemo":false,"overallScore":null,"grade":null}"#)
        #expect(measured.scoreLine == "피부 점수 63")
        #expect(demo.scoreLine == "피부 점수 53 · 데모")
        #expect(failed.scoreLine == nil)
    }

    @Test func trendDeltaIsAlwaysPositiveWhenBetter() throws {
        let trend = try decode(MeasurementTrend.self, """
        {"comparable":true,"reason":null,
         "current":{"analysisId":"b","createdAt":"2026-10-15T09:12:33Z","overallScore":63,
                    "scores":{"moisture":61,"elasticity":74,"pigmentation":62,"pore":55}},
         "previous":{"analysisId":"a","createdAt":"2026-09-28T08:01:10Z","overallScore":60,
                     "scores":{"moisture":54,"elasticity":72,"pigmentation":60,"pore":53}},
         "delta":{"overallScore":3,"moisture":7,"elasticity":2,"pigmentation":2,"pore":-2}}
        """)
        #expect(trend.isDisplayable)
        #expect(trend.overallDelta == 3)
        #expect(MeasurementTrend.deltaText(trend.delta(.moisture) ?? 0) == "▲7")
        #expect(MeasurementTrend.deltaText(trend.delta(.pore) ?? 0) == "▼2")
        #expect(MeasurementTrend.deltaText(0) == "변화 없음")

        let none = try decode(MeasurementTrend.self,
                              #"{"comparable":false,"reason":"no_previous","current":null,"previous":null,"delta":null}"#)
        #expect(!none.isDisplayable)
    }
}
