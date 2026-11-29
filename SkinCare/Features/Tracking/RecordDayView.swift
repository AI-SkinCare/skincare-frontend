import SwiftUI

/// F05 날짜별 기록 (new_new기획 §2.5). 그날 분석의 설문 + AI 결과를 보여 준다. **입력·수정 요소가 없다.**
struct RecordDayView: View {
    @Environment(\.api) private var api
    @Environment(\.dismiss) private var dismiss
    @State private var model: RecordDayModel
    @State private var confirmsDelete = false

    init(date: String?, analysisID: String?) {
        _model = State(initialValue: RecordDayModel(date: date, analysisID: analysisID))
    }

    var body: some View {
        Group {
            if let analysis = model.analysis {
                content(analysis)
            } else if let error = model.errorMessage {
                ErrorStateView(message: error) { Task { await model.load(api: api) } }
            } else if model.isEmptyDay {
                EmptyStateView(systemImage: "calendar", title: "이 날은 기록이 없어요.", message: "사진을 찍은 날만 기록이 생겨요.")
            } else {
                LoadingStateView()
            }
        }
        .background(Color.canvas)
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await model.load(api: api) }
        .confirmationDialog("이 기록을 삭제할까요?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("삭제", role: .destructive) {
                Task { if await model.delete(api: api) { dismiss() } }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("분석 결과와 그날 설문이 함께 지워지고 되돌릴 수 없어요.")
        }
        .alert($model.alert)
    }

    private func content(_ analysis: AnalysisView) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                header(analysis)
                AIResultCard(analysis: analysis)
                SurveyRecordCard(survey: analysis.survey)
                if !model.events.isEmpty { productChanges }
                if model.sameDay.count > 1 { sameDayList }
                Button("이 기록 삭제", role: .destructive) { confirmsDelete = true }
                    .appText(.link)
                    .foregroundStyle(.negative)
                    .frame(maxWidth: .infinity, minHeight: ControlSize.minTouch)
                    .accessibilityIdentifier("record-delete")
            }
            .padding(.horizontal, Spacing.screen)
            .padding(.vertical, Spacing.md)
        }
    }

    private func header(_ analysis: AnalysisView) -> some View {
        let angle = analysis.survey?.captureView == "side" ? "측면" : "정면"
        return VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(TrackingDate.short(TrackingDate.string(analysis.createdAt))).appText(.heading4).foregroundStyle(.ink)
            Text("\(Formatting.dateTime(analysis.createdAt)) · \(angle) 사진").appText(.caption).foregroundStyle(.textMuted)
            Text("이 날 분석을 시작할 때 낸 설문과 AI 결과예요.").appText(.caption).foregroundStyle(.textMuted)
        }
        .accessibilityElement(children: .combine)
    }

    private var productChanges: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            SectionTitle(title: "제품 변화")
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(model.events, id: \.self) { event in
                    HStack(spacing: Spacing.xs) {
                        Text(event.type.symbol).appText(.link).foregroundStyle(.ink)
                        Text(event.product).appText(.body).foregroundStyle(.ink)
                        Text(event.type == .added ? "이 날 처음 보인 제품" : "이 날 빠진 제품")
                            .appText(.caption).foregroundStyle(.textMuted)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(event.product) \(event.type.label)")
                }
            }
            .card(.outlined, padding: Spacing.md, radius: Radius.sm)
        }
    }

    private var sameDayList: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            SectionTitle(title: "같은 날 다른 분석")
            VStack(spacing: 0) {
                ForEach(model.sameDay) { item in
                    Button { Task { await model.select(item.analysisId, api: api) } } label: {
                        HStack(spacing: Spacing.sm) {
                            Text(Formatting.time(item.createdAt)).appText(.body).foregroundStyle(.ink)
                            Text(item.overallScore.map { "피부 점수 \($0)" } ?? (item.invalidText ?? ""))
                                .appText(.bodySmall).foregroundStyle(.textMuted)
                            Spacer()
                            if item.analysisId == model.representativeID {
                                Chip(title: "그래프에 쓰인 기록")
                            }
                            if item.analysisId == model.selectedID {
                                Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(.ink)
                            }
                        }
                        .frame(minHeight: ControlSize.minTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(item.analysisId == model.selectedID ? .isSelected : [])
                }
            }
            .padding(.horizontal, Spacing.md)
            .card(.outlined, padding: 0, radius: Radius.sm)
        }
    }
}

// MARK: - AI 결과

private struct AIResultCard: View {
    let analysis: AnalysisView

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            SectionTitle(title: "AI 결과")
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("이미지 분류 참고 결과").appText(.caption).foregroundStyle(.textMuted)
                        Text(analysis.disease.label).appText(.heading4)
                            .foregroundStyle(analysis.disease.uncertain ? .textMuted : .ink)
                    }
                    Spacer()
                    if let points = analysis.disease.confidencePoints {
                        Text("모델 분류 점수 \(points)").appText(.caption).foregroundStyle(.textMuted)
                    }
                }
                measurement
                ingredients
                NavigationLink(value: AppRoute.report(analysisID: analysis.analysisId)) {
                    Text("결과 리포트 보기")
                }
                .buttonStyle(.outline)
            }
            .card(.outlined, padding: Spacing.md, radius: Radius.sm)
        }
    }

    @ViewBuilder
    private var measurement: some View {
        if let measurement = analysis.measurement, measurement.hasScores, let score = measurement.overallScore {
            Hairline()
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text("피부 점수").appText(.bodySmall).foregroundStyle(.textMuted)
                Text("\(score)").appText(.title).foregroundStyle(.ink)
                GradeLabel(grade: measurement.grade ?? .unknown)
                if measurement.isDemo { Chip(title: "데모") }
                Spacer()
            }
            .accessibilityElement(children: .combine)
            MetricRows(scores: measurement.summary)
        } else if analysis.status == .failed {
            Text("분석이 끝나지 않아 이 날 점수는 없어요.").appText(.bodySmall).foregroundStyle(.textMuted)
        } else if analysis.measurement?.status == .notSupported {
            Text(AppCopy.measurementSideOnly).appText(.bodySmall).foregroundStyle(.textMuted)
        }
    }

    @ViewBuilder
    private var ingredients: some View {
        let top = (analysis.recommendation?.ingredients ?? []).sorted { $0.priority < $1.priority }.prefix(3)
        if analysis.canDisplayRecommendation, !top.isEmpty {
            Hairline()
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("추천 성분").appText(.link).foregroundStyle(.ink)
                Text(top.map(\.name).joined(separator: " · ")).appText(.body).foregroundStyle(.ink)
                NavigationLink(value: AppRoute.recommendation(analysisID: analysis.analysisId)) {
                    Text("오늘의 추천 보기").appText(.bodySmall).underline()
                }
                .foregroundStyle(.textMuted)
            }
        }
    }
}

// MARK: - 그날 설문 (답하지 않은 항목은 줄을 숨긴다)

private struct SurveyRecordCard: View {
    let survey: Survey?

    var body: some View {
        let rows = self.rows
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                SectionTitle(title: "그날 설문")
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(rows, id: \.0) { title, value in
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                            Text(title).appText(.bodySmall).foregroundStyle(.textMuted).frame(width: 84, alignment: .leading)
                            Text(value).appText(.body).foregroundStyle(.ink).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .card(.outlined, padding: Spacing.md, radius: Radius.sm)
            }
        }
    }

    private var rows: [(String, String)] {
        guard let survey = survey?.sanitized() else { return [] }
        var rows: [(String, String)] = []
        if let hours = survey.sleepHours { rows.append(("수면", "\(hours)시간")) }
        if let products = survey.currentProducts, !products.isEmpty { rows.append(("사용 제품", products.joined(separator: ", "))) }
        if let concerns = survey.concerns, !concerns.isEmpty {
            rows.append(("고민", concerns.map(\.displayLabel).joined(separator: ", ")))
        }
        if let avoid = survey.avoidIngredients, !avoid.isEmpty { rows.append(("피할 성분", avoid.joined(separator: ", "))) }
        if let water = survey.waterIntakeLevel { rows.append(("수분 섭취", water.label)) }
        if let sun = survey.sunExposureLevel { rows.append(("햇빛", sun.label)) }
        if let stress = survey.stressLevel { rows.append(("스트레스", stress.label)) }
        if let symptoms = symptomLine(survey.symptomProfile) { rows.append(("증상", symptoms)) }
        return rows
    }

    private func symptomLine(_ profile: SymptomProfile?) -> String? {
        guard let profile else { return nil }
        var parts: [String] = []
        if let itch = profile.itch { parts.append("가려움 " + itch.label) }
        if let flaking = profile.flaking { parts.append("각질 " + flaking.label) }
        if profile.recurringRedness == true { parts.append("반복되는 붉어짐") }
        if profile.visiblePlugs == true { parts.append("보이는 피지 막힘") }
        if let onset = profile.onset { parts.append(onset.label) }
        if let areas = profile.areas, !areas.isEmpty { parts.append(areas.map(\.label).joined(separator: "·")) }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

// MARK: - 상태

@MainActor
@Observable
final class RecordDayModel {
    private let requestedDate: String?
    private let requestedID: String?
    private(set) var day: TrackingDay?
    private(set) var events: [ProductEvent] = []
    private(set) var analysis: AnalysisView?
    private(set) var selectedID: String?
    private(set) var errorMessage: String?
    private(set) var isEmptyDay = false
    var alert: AlertItem?

    init(date: String?, analysisID: String?) {
        requestedDate = date
        requestedID = analysisID
    }

    var title: String { (day?.date ?? requestedDate).map(TrackingDate.short) ?? "기록" }
    var sameDay: [TrackedAnalysis] { day?.analyses ?? [] }
    var representativeID: String? { day?.representativeAnalysisId }

    func load(api: APIClient) async {
        do {
            let tracking = try await api.send(TrackingAPI.tracking(period: .month))
            day = requestedID.flatMap { tracking.day(containing: $0) } ?? requestedDate.flatMap { tracking.day($0) }
            events = day.map { tracking.events(on: $0.date) } ?? []
        } catch {
            // 추적 조회가 안 되어도 분석 ID가 있으면 그 기록만 보여준다.
        }
        guard let id = requestedID ?? day?.representative?.analysisId else {
            isEmptyDay = true
            return
        }
        await select(id, api: api)
    }

    func select(_ id: String, api: APIClient) async {
        do {
            analysis = try await api.send(AnalysisAPI.detail(id: id))
            selectedID = id
            errorMessage = nil
        } catch {
            if analysis == nil { errorMessage = error.userMessage } else { alert = AlertItem(message: error.userMessage) }
        }
    }

    func delete(api: APIClient) async -> Bool {
        guard let id = selectedID else { return false }
        do {
            _ = try await api.send(AnalysisAPI.delete(id: id))
            return true
        } catch {
            alert = AlertItem(message: error.userMessage)
            return false
        }
    }
}
