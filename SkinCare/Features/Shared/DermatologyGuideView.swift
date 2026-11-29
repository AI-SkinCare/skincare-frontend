import SwiftUI

struct DermatologyGuideButton: View {
    @State private var showsGuide = false

    var body: some View {
        Button(AppCopy.dermatologyGuideTitle) { showsGuide = true }
            .buttonStyle(.outline)
            .sheet(isPresented: $showsGuide) { DermatologyGuideView() }
    }
}

private struct DermatologyGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    Text(AppCopy.moleChangeGuidance)
                        .appText(.heading3)
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Text("심평원 건강지도에서 현재 위치나 지역을 선택하세요.")
                        Text("‘병원·약국 종류별 찾기’에서 의료기관 종류를 고른 뒤 진료과목을 ‘피부과’로 설정해 검색하세요.")
                        Text("현재 위치 사용을 허용하지 않아도 지역을 직접 선택할 수 있어요.")
                        if let url = AppCopy.dermatologyMapURL {
                            Link("가까운 피부과 찾기", destination: url)
                                .buttonStyle(.primary)
                                .accessibilityHint("심평원 건강지도를 열어요.")
                                .accessibilityIdentifier("dermatology-map")
                        }
                    }
                    .appText(.bodySmall)
                    .foregroundStyle(.textMuted)
                    .card(.soft)
                    if let url = AppCopy.moleChangeSourceURL {
                        Link("진료 안내 출처 · 국가암정보센터", destination: url)
                            .appText(.link)
                            .frame(minHeight: ControlSize.minTouch)
                            .accessibilityIdentifier("dermatology-source")
                    }
                }
                .padding(Spacing.screen)
            }
            .background(Color.canvas)
            .navigationTitle(AppCopy.dermatologyGuideTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                }
            }
        }
    }
}
