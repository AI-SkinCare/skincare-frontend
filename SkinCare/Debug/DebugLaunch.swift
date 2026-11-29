#if DEBUG
import Foundation
import UIKit

/// Debug 빌드 전용 실행 옵션. Xcode 스킴 Arguments 또는 `simctl launch`로 넘긴다.
///
/// - `-MockAPI`: 백엔드 없이 목 응답으로 실행 (자동 로그인 상태)
/// - `-MockAIDown`: 목 응답에서 분석 서버 점검 중
/// - `-MockEmpty`: 목 응답에서 분석 이력 없음
/// - `-FixtureScenario <값>`: 실제 백엔드(개발 서버)에 `X-Fixture-Scenario` 헤더를 붙인다 (API 변경사항 §1.5).
///   값: `ok` `uncertain` `no-concern` `rec-timeout` `rec-slow` `no-face` `ai-down`
/// - `-StartScreen <이름>`: 해당 화면을 바로 연다. 이름은 `StartScreen` 참고
enum DebugLaunch {
    enum StartScreen: String {
        case login, signup, home, guide, capture, camera, survey
        case albumAlign = "album-align"
        case reportCompleted = "report-completed"
        case reportQueued = "report-queued"
        case reportGenerating = "report-generating"
        case reportUncertain = "report-uncertain"
        case reportNoConcern = "report-no-concern"
        case reportFailed = "report-failed"
        case reportDemo = "report-demo"
        case reportMeasureFailed = "report-measure-failed"
        case trend
        case tracking, insights, ingredients, record
        case recommendation, history, mypage
    }

    private static let arguments = ProcessInfo.processInfo.arguments

    static var usesMockAPI: Bool { arguments.contains("-MockAPI") }
    static var mockAIDown: Bool { arguments.contains("-MockAIDown") }
    static var mockEmpty: Bool { arguments.contains("-MockEmpty") }

    static var fixtureScenario: String? {
        guard let index = arguments.firstIndex(of: "-FixtureScenario"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    static var startScreen: StartScreen? {
        guard let index = arguments.firstIndex(of: "-StartScreen"), index + 1 < arguments.count else { return nil }
        return StartScreen(rawValue: arguments[index + 1])
    }

    /// `album-align` 화면 확인용 가짜 사진 (얼굴 없음, 1200×1600)
    static func sampleAlbumImage() -> Data? {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1600), format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return format
        }())
        return renderer.jpegData(withCompressionQuality: 0.9) { context in
            UIColor(red: 0.85, green: 0.78, blue: 0.72, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 1600))
            UIColor(red: 0.72, green: 0.62, blue: 0.55, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 350, y: 400, width: 500, height: 650))
        }
    }

    static func makeAPIClient() -> APIClient {
        guard usesMockAPI else { return APIClient() }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return APIClient(
            baseURL: URL(string: "https://mock.skincare.local/api/v1")!,
            session: URLSession(configuration: configuration),
            store: MockTokenStore()
        )
    }

    @MainActor
    static func applyStartScreen(to router: AppRouter) {
        let reportIDs: [StartScreen: String] = [
            .reportCompleted: MockData.completedID, .reportQueued: MockData.queuedID,
            .reportGenerating: MockData.generatingID, .reportUncertain: MockData.uncertainID,
            .reportNoConcern: MockData.noConcernID, .reportFailed: MockData.failedID,
            .reportDemo: MockData.demoID, .reportMeasureFailed: MockData.measureFailedID,
        ]
        switch startScreen {
        case .guide, .capture, .camera, .survey, .albumAlign:
            router.isCaptureFlowPresented = true
        case .recommendation:
            router.homePath = [.report(analysisID: MockData.completedID), .recommendation(analysisID: MockData.completedID)]
        case .trend:
            router.homePath = [.report(analysisID: MockData.completedID), .trend(analysisID: MockData.completedID)]
        case .history:
            router.selectedTab = .tracking
            router.trackingPath = [.history]
        case .tracking:
            router.selectedTab = .tracking
        case .insights:
            router.selectedTab = .tracking
            router.trackingPath = [.insights]
        case .ingredients:
            router.selectedTab = .ingredients
        case .record:
            router.selectedTab = .tracking
            router.trackingPath = [.record(date: TrackingDate.string(Date()), analysisID: nil)]
        case .mypage:
            router.selectedTab = .myPage
        case let screen?:
            if let id = reportIDs[screen] { router.homePath = [.report(analysisID: id)] }
        case nil:
            break
        }
    }
}

private final class MockTokenStore: RefreshTokenStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String? = "mock-refresh"
    func load() -> String? { lock.withLock { token } }
    func save(_ token: String) { lock.withLock { self.token = token } }
    func clear() { lock.withLock { token = nil } }
}
#endif
