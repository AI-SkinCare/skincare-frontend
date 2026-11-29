import XCTest

final class MobileFlowUITests: XCTestCase {
    @MainActor
    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-MockAPI", "-StartScreen", screen]
        app.launch()
        return app
    }

    @MainActor
    func testHomeHidesKnowledgeSearch() {
        let app = launch("home")
        XCTAssertTrue(app.buttons["피부 분석 시작"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["매일 피부 기록"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["피부 자료 검색"].exists)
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
        let app = launch("home")
        let journal = app.buttons["매일 피부 기록"].firstMatch
        XCTAssertTrue(journal.waitForExistence(timeout: 12))
        if !journal.isHittable { app.swipeUp() }
        journal.tap()
        let basis = app.buttons["점수 계산 근거"].firstMatch
        for _ in 0..<4 where !(basis.exists && basis.isHittable) { app.swipeUp() }
        basis.tap()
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
