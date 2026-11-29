import SwiftUI

struct PhotoSkinIndexCard: View {
    let index: PhotoSkinIndex
    let referenceDate: Date

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            SectionTitle(title: "사진 기반 피부 참고 점수", caption: "볼 탄력 기준")
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text("\(index.points)").appText(.heading3)
                Text("/ 100점").appText(.bodySmall).foregroundStyle(.textMuted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(index.points)점 / 100점")
            .accessibilityIdentifier("photo-skin-index")
            ProgressView(value: Double(index.points), total: 100)
                .tint(.ink)
                .accessibilityHidden(true)
            Text("사진 왼쪽 볼의 탄력 추정값을 100점 만점으로 환산했어요.")
                .appText(.bodySmall)
                .foregroundStyle(.textMuted)
            NavigationLink("사진 점수 7일 변화") {
                SkinScoreTrendView(referenceDate: referenceDate, currentPoints: index.points,
                                   source: .photo(version: index.version))
            }
            .buttonStyle(.outline)
        }
        .card(.outlined, padding: Spacing.md, radius: Radius.sm)
    }
}
