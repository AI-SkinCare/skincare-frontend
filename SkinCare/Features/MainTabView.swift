import SwiftUI

/// 로그인 후 하단 탭: 홈 · 추적 · 성분 · 내 정보 (new_new기획 §2.1)
struct MainTabView: View {
    @State private var router = AppRouter()

    var body: some View {
        TabView(selection: $router.selectedTab) {
            NavigationStack(path: $router.homePath) {
                HomeView().appRouteDestinations()
            }
            .tabItem { Label("홈", systemImage: router.selectedTab == .home ? "house.fill" : "house") }
            .tag(AppTab.home)

            NavigationStack(path: $router.trackingPath) {
                TrackingView().appRouteDestinations()
            }
            .tabItem { Label("추적", systemImage: "chart.xyaxis.line") }
            .tag(AppTab.tracking)

            NavigationStack(path: $router.ingredientsPath) {
                IngredientCandidatesView().appRouteDestinations()
            }
            .tabItem { Label("성분", systemImage: router.selectedTab == .ingredients ? "drop.fill" : "drop") }
            .tag(AppTab.ingredients)

            NavigationStack {
                MyPageView()
            }
            .tabItem { Label("내 정보", systemImage: router.selectedTab == .myPage ? "person.fill" : "person") }
            .tag(AppTab.myPage)
        }
        .environment(router)
        .fullScreenCover(isPresented: $router.isCaptureFlowPresented) {
            CaptureFlowView()
                .environment(router)
        }
        #if DEBUG
        .onAppear { DebugLaunch.applyStartScreen(to: router) }
        #endif
    }
}

extension View {
    func appRouteDestinations() -> some View {
        navigationDestination(for: AppRoute.self) { route in
            switch route {
            case .report(let id): ReportView(analysisID: id)
            case .recommendation(let id): RecommendationView(analysisID: id)
            case .trend(let id): MeasurementTrendView(analysisID: id)
            case let .record(date, id): RecordDayView(date: date, analysisID: id)
            case .history: HistoryView(isPushed: true)
            case .insights: InsightsView()
            }
        }
    }
}
