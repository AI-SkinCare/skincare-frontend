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
