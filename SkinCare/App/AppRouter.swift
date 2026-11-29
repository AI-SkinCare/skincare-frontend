import Foundation
import Observation

/// 하단 탭: 홈(F01) · 추적(F06) · 성분(F08) · 내 정보 (new_new기획 §2.1)
enum AppTab: Hashable {
    case home, tracking, ingredients, myPage
}

/// 탭 안에서 push 하는 화면 (패치 §2 화면 목록)
enum AppRoute: Hashable {
    case report(analysisID: String)
    case recommendation(analysisID: String)
    case trend(analysisID: String)
    /// F05 날짜별 기록(읽기 전용). 날짜나 분석 ID 중 하나로 연다.
    case record(date: String?, analysisID: String?)
    /// 전체 기록 (기존 이력 목록)
    case history
    /// F07 AI 인사이트
    case insights
}

@MainActor
@Observable
final class AppRouter {
    var selectedTab: AppTab = .home
    var homePath: [AppRoute] = []
    var trackingPath: [AppRoute] = []
    var ingredientsPath: [AppRoute] = []
    /// 추적 탭에서 미리 선택할 날짜 (결과 화면 "피부 추적에서 보기")
    var trackingFocusDate: String?
    /// 촬영 흐름(SCR-04~07)은 탭을 가리는 전체 화면으로 띄운다.
    var isCaptureFlowPresented = false

    /// 분석 제출 직후: 촬영 흐름을 닫고 홈 탭에서 결과 리포트를 연다.
    func showReport(analysisID: String) {
        isCaptureFlowPresented = false
        selectedTab = .home
        homePath = [.report(analysisID: analysisID)]
    }

    /// 추적 탭으로 옮겨 그 날짜를 선택한 상태로 연다.
    func showTracking(date: String?) {
        trackingFocusDate = date
        trackingPath = []
        selectedTab = .tracking
    }

    func reset() {
        selectedTab = .home
        homePath = []
        trackingPath = []
        ingredientsPath = []
        trackingFocusDate = nil
        isCaptureFlowPresented = false
    }
}
