import SwiftUI

/// F08 내 성분 후보 (new_new기획 §2.8). 설문에 적은 제품의 전성분으로 계속 살펴볼 성분과 보류 사유를 보여 준다.
/// 성분 효능 판정이 아니다.
struct IngredientCandidatesView: View {
    @Environment(\.api) private var api
    @Environment(AppRouter.self) private var router
    @State private var result: IngredientCandidates?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                TabHeader(title: "내 성분 후보")
                Text(AppCopy.ingredientCandidateNotice).appText(.caption).foregroundStyle(.textMuted)
                if let result {
                    content(result)
                } else if let errorMessage {
                    ErrorStateView(message: errorMessage) { Task { await load() } }
                } else {
                    LoadingStateView().frame(height: 200)
                }
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.xl)
        }
        .background(Color.canvas)
        .navigationTitle("내 성분 후보")
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        do {
            result = try await api.send(TrackingAPI.ingredientCandidates())
            errorMessage = nil
        } catch {
            if result == nil { errorMessage = error.userMessage }
        }
    }

    @ViewBuilder
    private func content(_ result: IngredientCandidates) -> some View {
        if result.candidates.isEmpty, result.unmatchedProducts.isEmpty {
            VStack(spacing: Spacing.lg) {
                EmptyStateView(systemImage: "drop", title: "정리할 성분이 아직 없어요.",
                               message: "설문에 요즘 쓰는 제품을 적으면 성분을 정리해 드려요.")
                Button("사진 찍고 설문 쓰기") { router.isCaptureFlowPresented = true }.buttonStyle(.primary)
            }
            .card(.outlined)
        } else {
            if let asOf = result.asOf {
                Text("\(TrackingDate.short(asOf)) 기록까지 반영했어요.").appText(.bodySmall).foregroundStyle(.textMuted)
            }
            ForEach(result.candidates, id: \.self) { candidate in
                CandidateCard(candidate: candidate)
            }
            if !result.unmatchedProducts.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    SectionTitle(title: "전성분을 찾지 못한 제품")
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        ForEach(result.unmatchedProducts, id: \.self) { product in
                            HStack {
                                Text(product.name).appText(.body).foregroundStyle(.ink)
                                Spacer()
                                if let lastSeen = product.lastSeen {
                                    Text("최근 \(TrackingDate.axis(lastSeen))").appText(.caption).foregroundStyle(.textMuted)
                                }
                            }
                        }
                        Text("이 제품은 성분 판단에 쓰지 않아요.").appText(.caption).foregroundStyle(.textMuted)
                    }
                    .card(.outlined, padding: Spacing.md, radius: Radius.sm)
                }
                .accessibilityIdentifier("unmatched-products")
            }
        }
    }
}

private struct CandidateCard: View {
    let candidate: IngredientCandidates.Candidate
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(candidate.ingredient).appText(.title).foregroundStyle(candidate.isWatch ? .ink : .textMuted)
                Chip(title: candidate.statusLabel, isSelected: candidate.isWatch)
                Spacer()
            }
            if let hold = candidate.holdReasonLabel {
                Text("보류 사유 · " + hold).appText(.bodySmall).foregroundStyle(.ink)
            }
            Text(candidate.reason).appText(.bodySmall).foregroundStyle(.textMuted).fixedSize(horizontal: false, vertical: true)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Text(expanded ? "근거 접기" : "근거 보기")
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold))
                }
                .appText(.bodySmall).foregroundStyle(.ink)
                .frame(minHeight: ControlSize.minTouch)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("candidate-evidence-\(candidate.ingredient)")
            if expanded {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(candidate.products, id: \.self) { product in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(product.name).appText(.link).foregroundStyle(.ink)
                            if let matched = product.matchedProduct {
                                Text("전성분 제품 · " + matched).appText(.caption).foregroundStyle(.textMuted)
                            }
                            Text(usage(product)).appText(.caption).foregroundStyle(.textMuted)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, Spacing.xxs)
            }
        }
        .card(.outlined, padding: Spacing.md, radius: Radius.sm)
    }

    private func usage(_ product: IngredientCandidates.Candidate.Product) -> String {
        let span = [product.usedFrom, product.usedTo].compactMap { $0.map(TrackingDate.axis) }.joined(separator: "~")
        return (span.isEmpty ? "" : "쓴 기간 \(span) · ") + "그 기간 분석 \(product.analysisCount)건"
    }
}
