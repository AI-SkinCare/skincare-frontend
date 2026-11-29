import XCTest

final class MobileFlowUITests: XCTestCase {
    @MainActor
    private func launch(_ screen: String, additionalArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-MockAPI", "-StartScreen", screen] + additionalArguments
        app.launch()
        return app
    }

    @MainActor
    func testHomeShowsTodayActionsWithoutLocalJournal() {
        let app = launch("home")
        XCTAssertTrue(app.buttons["오늘 사진 찍기"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["피부 추적 보기"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "home-week-chart").firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["매일 피부 기록"].exists)
        XCTAssertFalse(app.buttons["피부 자료 검색"].exists)
        app.buttons["피부 추적 보기"].tap()
        XCTAssertTrue(app.staticTexts["피부 추적"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testFirstUserSeesCaptureGuide() {
        let app = launch("home", additionalArguments: ["-MockEmpty"])
        XCTAssertTrue(app.buttons["첫 분석 시작"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["화장을 지운 맨얼굴로"].exists)
        XCTAssertFalse(app.buttons["피부 추적 보기"].exists)
    }

    @MainActor
    func testTrackingShowsGraphProductChangesAndReadOnlyRecord() {
        let app = launch("tracking")
        let chart = app.descendants(matching: .any).matching(identifier: "tracking-chart").firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 12))
        XCTAssertTrue((chart.value as? String)?.contains("종합 63점") == true, chart.value as? String ?? "")
        app.buttons["30일"].tap()
        let retinol = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "레티놀 세럼 추가")).firstMatch
        scrollTo(retinol, in: app)
        XCTAssertTrue(retinol.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["수분"].isEnabled)
        let day = app.buttons["tracking-selected-day"].firstMatch
        scrollTo(day, in: app)
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.tap()
        XCTAssertTrue(app.staticTexts["AI 결과"].waitForExistence(timeout: 8))
        let survey = app.staticTexts["그날 설문"].firstMatch
        scrollTo(survey, in: app)
        XCTAssertTrue(survey.exists)
        XCTAssertEqual(app.textFields.count, 0)
        XCTAssertEqual(app.sliders.count, 0)
        let delete = app.buttons["record-delete"].firstMatch
        scrollTo(delete, in: app)
        XCTAssertTrue(delete.exists)
    }

    @MainActor
    func testTrackingExplainsDemoAndEmptyStates() {
        let demo = launch("tracking", additionalArguments: ["-MockTracking", "demo"])
        let empty = demo.descendants(matching: .any).matching(identifier: "tracking-chart-empty").firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 12))
        XCTAssertEqual(empty.label, "측정 모델 준비 중이라 그래프를 그리지 않아요.")
        demo.terminate()
        let none = launch("tracking", additionalArguments: ["-MockTracking", "empty"])
        XCTAssertTrue(none.staticTexts["피부 점수가 있는 기록이 아직 없어요."].waitForExistence(timeout: 12))
        XCTAssertTrue(none.buttons["첫 분석 시작"].exists)
    }

    @MainActor
    func testInsightsSeparateObservationsFromActionsAndExplainWithholding() {
        let app = launch("insights")
        let sleep = app.descendants(matching: .any).matching(identifier: "insight-observation-sleep").firstMatch
        XCTAssertTrue(sleep.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["다음 행동"].exists)
        XCTAssertTrue(app.staticTexts["인사이트는 기록 사이의 관찰이며 원인이나 효과를 뜻하지 않아요."].exists)
        app.terminate()
        let sparse = launch("insights", additionalArguments: ["-MockTracking", "simultaneous"])
        let withheld = sparse.descendants(matching: .any).matching(identifier: "insight-withheld").firstMatch
        XCTAssertTrue(withheld.waitForExistence(timeout: 12))
        XCTAssertTrue(sparse.staticTexts["판단 보류"].exists)
        XCTAssertFalse(sparse.descendants(matching: .any).matching(identifier: "insight-observation-sleep").firstMatch.exists)
    }

    @MainActor
    func testIngredientCandidatesShowEvidenceAndUnmatchedProducts() {
        let app = launch("ingredients")
        let evidence = app.buttons["candidate-evidence-세라마이드"].firstMatch
        XCTAssertTrue(evidence.waitForExistence(timeout: 12))
        evidence.tap()
        XCTAssertTrue(app.staticTexts["전성분 제품 · □□ 세라 수분크림 50ml"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["보류 사유 · 기록이 부족해요"].exists)
        let unmatched = app.staticTexts["엄마가 준 크림"].firstMatch
        scrollTo(unmatched, in: app)
        XCTAssertTrue(unmatched.exists)
        app.terminate()
        let empty = launch("ingredients", additionalArguments: ["-MockTracking", "empty"])
        XCTAssertTrue(empty.staticTexts["정리할 성분이 아직 없어요."].waitForExistence(timeout: 12))
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 10) {
        for _ in 0..<attempts where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    @MainActor
    private func keepScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testReportShowsSkinConditionRegionsAndTrend() {
        let app = launch("report-completed")
        let overall = app.descendants(matching: .any).matching(identifier: "measurement-overall").firstMatch
        XCTAssertTrue(app.staticTexts["피부 상태"].waitForExistence(timeout: 12) || overall.waitForExistence(timeout: 1))
        scrollTo(overall, in: app)
        XCTAssertTrue(overall.exists)
        XCTAssertEqual(overall.label, "종합 점수 63점, 보통")
        keepScreenshot("skin-condition-overall")
        let chin = app.buttons["measurement-region-chin"].firstMatch
        scrollTo(chin, in: app)
        XCTAssertTrue(chin.exists)
        chin.tap()
        let detail = app.descendants(matching: .any).matching(identifier: "measurement-region-detail").firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 3))
        XCTAssertTrue(detail.label.contains("턱"), detail.label)
        keepScreenshot("skin-condition-regions")
        let compare = app.buttons["measurement-trend-link"].firstMatch
        scrollTo(compare, in: app)
        XCTAssertTrue(compare.waitForExistence(timeout: 5))
        compare.tap()
        XCTAssertTrue(app.navigationBars["이전 측정과 비교"].waitForExistence(timeout: 5))
        let summary = app.descendants(matching: .any).matching(identifier: "trend-summary").firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertEqual(summary.label, "종합 점수 이전 60점, 이번 63점, 3점 좋아짐")
    }

    @MainActor
    func testDemoAndFailedMeasurementsExplainThemselves() {
        let demo = launch("report-demo")
        let badge = demo.staticTexts["데모 값"].firstMatch
        XCTAssertTrue(demo.staticTexts["피부 상태"].waitForExistence(timeout: 12))
        scrollTo(badge, in: demo)
        XCTAssertTrue(badge.exists)
        XCTAssertTrue(demo.staticTexts["측정 모델 준비 중이라 예시 수치를 보여 드려요. 실제 피부 상태와 관계없어요."].exists)
        XCTAssertFalse(demo.buttons["measurement-trend-link"].exists)
        keepScreenshot("skin-condition-demo")
        demo.terminate()

        let failed = launch("report-measure-failed")
        let notice = failed.staticTexts["이번 사진은 피부 상태를 측정하지 못했어요. 분류와 추천은 그대로 볼 수 있어요."].firstMatch
        XCTAssertTrue(failed.staticTexts["피부 상태"].waitForExistence(timeout: 12))
        scrollTo(notice, in: failed)
        XCTAssertTrue(notice.exists)
        XCTAssertFalse(failed.descendants(matching: .any).matching(identifier: "measurement-overall").firstMatch.exists)
    }

    @MainActor
    func testCaptureRequiresExplicitAngleBeforeOpeningPhotoSources() {
        let app = launch("capture")
        let front = app.buttons["정면"].firstMatch
        let side = app.buttons["측면"].firstMatch
        let album = app.buttons["capture-album"].firstMatch
        XCTAssertTrue(front.waitForExistence(timeout: 12))
        XCTAssertFalse(front.isSelected)
        XCTAssertFalse(side.isSelected)
        for _ in 0..<3 where !album.exists { app.swipeUp() }
        XCTAssertTrue(album.exists)
        XCTAssertFalse(album.isEnabled)
        if !side.isHittable { app.swipeDown() }
        side.tap()
        XCTAssertTrue(side.isSelected)
        XCTAssertTrue(album.isEnabled)
        front.tap()
        XCTAssertTrue(front.isSelected)
        XCTAssertFalse(side.isSelected)
    }

    @MainActor
    func testGeneratedReportShowsIngredientsRoutineAndCare() {
        let app = launch("recommendation")
        XCTAssertTrue(app.navigationBars["맞춤 추천"].waitForExistence(timeout: 15))
        for title in ["추천 성분", "관리 루틴", "일상 관리", "식습관 메모"] {
            let element = app.staticTexts[title].firstMatch
            for _ in 0..<8 {
                if element.exists && element.isHittable { break }
                app.swipeUp()
            }
            XCTAssertTrue(element.exists, title)
        }
    }

    @MainActor
    func testSearchShowsCitedPassage() {
        let app = launch("recommendation")
        XCTAssertTrue(app.navigationBars["맞춤 추천"].waitForExistence(timeout: 15))
        let diet = app.buttons["식습관 자료 더 보기"].firstMatch
        scrollTo(diet, in: app, attempts: 14)
        XCTAssertTrue(diet.exists)
        diet.tap()
        XCTAssertTrue(app.textFields["성분명이나 질문 입력"].waitForExistence(timeout: 6))
        let answer = app.staticTexts["사용한 제품과 피부 편안함을 같은 날짜에 기록할 수 있어요."]
        XCTAssertTrue(answer.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        let citation = app.descendants(matching: .any).matching(identifier: "knowledge-answer-source").firstMatch
        XCTAssertTrue(citation.exists, app.debugDescription)
        XCTAssertEqual(citation.label, "답변 출처 · SkinCare")
    }

    @MainActor
    func testHistoricalIngredientHasLabeledGeneralSource() {
        let app = launch("recommendation")
        XCTAssertTrue(app.navigationBars["맞춤 추천"].waitForExistence(timeout: 15))
        let button = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "세라마이드 근거 보기")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(app.staticTexts["일반 참고자료"].firstMatch.waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["이 결과에는 성분별 출처가 저장되어 있지 않아요."].firstMatch.exists)
    }

    @MainActor
    func testShowsSkinScoreGaugesAndExpandsReasons() {
        let app = launch("report-completed")
        let condition = app.descendants(matching: .any).matching(identifier: "skin-condition-gauge").firstMatch
        XCTAssertTrue(condition.waitForExistence(timeout: 15))
        XCTAssertEqual(condition.label, "65점 / 100점")
        let hydration = app.staticTexts["skin-hydration-score"]
        XCTAssertTrue(hydration.exists)
        XCTAssertEqual(hydration.label, "80점 / 100점")

        let disclosure = app.buttons["왜 이 점수인가요?"].firstMatch
        for _ in 0..<3 where !disclosure.isHittable { app.swipeUp() }
        disclosure.tap()
        let reason = app.staticTexts["사진에서 직접 확인한 건조 각질 · 약간 보임 · −20점"].firstMatch
        XCTAssertTrue(reason.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["설문에서 답한 가려움 · 가끔 · −20점"].firstMatch.exists)

        let trend = app.buttons["최근 7일 변화"].firstMatch
        for _ in 0..<3 where !trend.isHittable { app.swipeUp() }
        trend.tap()
        XCTAssertTrue(app.navigationBars["최근 7일 변화"].waitForExistence(timeout: 8))
        let chart = app.descendants(matching: .any).matching(identifier: "skin-week-chart").firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 8))
        XCTAssertTrue((chart.value as? String)?.contains("50점") == true)
        XCTAssertTrue((chart.value as? String)?.contains("65점") == true)
    }

    @MainActor
    func testShowsClassificationScoreAndExplanation() {
        let app = launch("report-uncertain")
        XCTAssertTrue(app.navigationBars["분석 결과"].waitForExistence(timeout: 15))
        let summary = app.descendants(matching: .any).matching(identifier: "classification-summary").firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("55.0점 / 100점"))
        let reason = app.staticTexts["왜 이렇게 분류했나요?"].firstMatch
        XCTAssertTrue(reason.waitForExistence(timeout: 5))
        let detail = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "46.0점 차이")).firstMatch
        XCTAssertTrue(detail.exists)
        XCTAssertTrue(app.staticTexts["분류가 불확실해 판단을 보류했어요."].exists)
        XCTAssertTrue(app.staticTexts["이 결과에는 표시할 수 있는 참고 영역 지도가 없어요."].exists)
    }

    @MainActor
    func testWithheldReportHasNoRecommendationLink() {
        let app = launch("report-no-concern")
        XCTAssertTrue(app.navigationBars["분석 결과"].waitForExistence(timeout: 15))
        let message = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "자동 추천을 만들지 않았어요")).firstMatch
        for _ in 0..<6 {
            if message.exists { break }
            app.swipeUp()
        }
        XCTAssertTrue(message.exists)
        XCTAssertFalse(app.buttons["추천 자세히 보기"].exists)
    }
}
