import XCTest

/// Operates the shipping views with the same fictional records used in the UI tests.
final class PresentationFilmTests: XCTestCase {
    @MainActor
    private func open(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-MockAPI", "-StartScreen", screen, "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        return app
    }

    @MainActor
    private func mark(_ name: String) {
        Thread.sleep(forTimeInterval: 0.8)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "film_\(name)_\(Int64(Date().timeIntervalSince1970 * 1000))"
        shot.lifetime = .keepAlways
        add(shot)
        Thread.sleep(forTimeInterval: 2.5)
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<7 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    @MainActor
    func test01Capture() {
        let app = open("home")
        XCTAssertTrue(app.buttons["오늘 사진 찍기"].waitForExistence(timeout: 12))
        mark("home")
        app.buttons["오늘 사진 찍기"].tap()
        mark("guide")
        let capture = open("capture")
        let side = capture.buttons["측면"].firstMatch
        XCTAssertTrue(side.waitForExistence(timeout: 10))
        mark("angle")
        side.tap()
        mark("side")
        let album = capture.buttons["capture-album"].firstMatch
        reveal(album, in: capture)
        album.tap()
        let photo = capture.scrollViews["photosView_content_scroll_view"].images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 12))
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let use = capture.buttons["이 사진 사용"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 15))
        let ready = NSPredicate(format: "enabled == true AND hittable == true")
        let canConfirm = XCTNSPredicateExpectation(predicate: ready, object: use)
        XCTAssertEqual(XCTWaiter.wait(for: [canConfirm], timeout: 120), .completed)
        mark("align")
        use.tap()
        let next = capture.buttons["다음"].firstMatch
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: next)], timeout: 45), .completed)
        mark("preview")
    }

    @MainActor
    func test02Survey() {
        let app = open("survey")
        let woman = app.buttons["여성"].firstMatch
        XCTAssertTrue(woman.waitForExistence(timeout: 10))
        mark("survey")
        woman.tap()
        for label in ["30대", "건성"] {
            let option = app.buttons[label].firstMatch
            reveal(option, in: app)
            option.tap()
        }
        mark("selected")
        let next = app.buttons["다음"].firstMatch
        reveal(next, in: app)
        next.tap()
        mark("optional")
        app.swipeUp()
        mark("symptoms")
    }

    @MainActor
    func test03Results() {
        _ = open("report-generating")
        mark("waiting")
        let app = open("report-completed")
        XCTAssertTrue(app.navigationBars["분석 결과"].waitForExistence(timeout: 12))
        mark("report")
        app.swipeUp()
        mark("measure")
        let rec = open("recommendation")
        XCTAssertTrue(rec.navigationBars["맞춤 추천"].waitForExistence(timeout: 10))
        mark("recommend")
        let evidence = rec.buttons.containing(NSPredicate(format: "label CONTAINS %@", "세라마이드 근거 보기")).firstMatch
        reveal(evidence, in: rec)
        if evidence.isHittable { evidence.tap(); mark("evidence"); evidence.tap() }
        for (name, title) in [("routine", "관리 루틴"), ("care", "일상 관리"), ("diet", "식습관 메모")] {
            let section = rec.staticTexts[title].firstMatch
            reveal(section, in: rec)
            if section.exists { mark(name) }
        }
    }

    @MainActor
    func test04Tracking() {
        let app = open("tracking")
        let period = app.buttons["30일"].firstMatch
        XCTAssertTrue(period.waitForExistence(timeout: 10))
        mark("week")
        period.tap()
        mark("month")
        let day = app.buttons["tracking-selected-day"].firstMatch
        reveal(day, in: app)
        if day.isHittable {
            day.tap()
            mark("day")
        }
        let ingredients = open("ingredients")
        let evidence = ingredients.buttons["candidate-evidence-세라마이드"].firstMatch
        XCTAssertTrue(evidence.waitForExistence(timeout: 12))
        mark("candidates")
        evidence.tap()
        mark("candidateEvidence")
        _ = open("insights")
        mark("insights")
    }
}
