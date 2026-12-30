// SPDX-License-Identifier: AGPL-3.0-only
import XCTest

final class NodusReaderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        if (testRun?.failureCount ?? 0) > 0, ProcessInfo.processInfo.environment["NODUS_EXTERNAL_CAPTURE"] == "1" {
            snap("Failure-\(name)")
        }
    }

    func testPronunciationDictionaryCRUD() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        if app.windows.firstMatch.frame.width >= 700 {
            app.staticTexts["All Books"].firstMatch.tap()
        } else {
            tapTab("Library", in: app)
        }
        app.staticTexts["Moby-Dick"].firstMatch.press(forDuration: 1.2)
        app.buttons["Pronunciations…"].tap()
        let written = app.textFields["PronunciationWritten"]
        XCTAssertTrue(written.waitForExistence(timeout: 10))
        written.tap()
        written.typeText("Ishmael")
        let spoken = app.textFields["PronunciationSpoken"]
        spoken.tap()
        spoken.typeText("Ish mail")
        app.buttons["SavePronunciation"].tap()
        XCTAssertTrue(app.staticTexts["Ish mail"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        app.staticTexts["Moby-Dick"].firstMatch.press(forDuration: 1.2)
        app.buttons["Pronunciations…"].tap()
        XCTAssertTrue(app.staticTexts["Ish mail"].waitForExistence(timeout: 10))
        app.buttons["Delete pronunciation"].firstMatch.tap()
        XCTAssertFalse(app.staticTexts["Ish mail"].exists)
    }

    func testPronunciationSelectionInPDF() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let pdf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Experiments in Plant Hybridization")).firstMatch
        XCTAssertTrue(pdf.waitForExistence(timeout: 10))
        pdf.tap()
        let intelligent = app.segmentedControls.buttons["Intelligent Reading"].firstMatch
        XCTAssertTrue(intelligent.waitForExistence(timeout: 15))
        intelligent.tap()
        let paragraphs = app.textViews
        XCTAssertTrue(paragraphs.firstMatch.waitForExistence(timeout: 60))
        let target = paragraphs.count > 1 ? paragraphs.element(boundBy: 1) : paragraphs.firstMatch
        target.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).press(forDuration: 1.2)
        snap("Pronunciation-Selection-Menu")
        let action = app.menuItems["Pronunciation…"].firstMatch.waitForExistence(timeout: 2)
            ? app.menuItems["Pronunciation…"].firstMatch : app.buttons["Pronunciation…"].firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 8))
        action.tap()
        let written = app.textFields["PronunciationWritten"]
        XCTAssertTrue(written.waitForExistence(timeout: 8))
        XCTAssertFalse((written.value as? String ?? "").isEmpty)
        snap("Pronunciation-Selection-Editor")
    }

    func testStudioVoiceCreationOnPhone() throws {
        // Studio voices (Ming cloning) are Mac only: Voices & Models has no Studio tab on iOS.
        try XCTSkipIf(true, "Studio voices are available on the Mac only")
        let app = launch(extra: ["-NodusShowMingClone", "record"])
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        tapTab("Settings", in: app)
        app.staticTexts["Voices & Models"].firstMatch.tap()
        let studio = app.segmentedControls.buttons["Studio"].firstMatch
        XCTAssertTrue(studio.waitForExistence(timeout: 10))
        studio.tap()
        XCTAssertTrue(app.buttons["Save Voice"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Save Voice"].isEnabled)
        XCTAssertTrue(app.textFields["StudioVoiceName"].exists)
        XCTAssertTrue(app.buttons["Record"].exists)
        snap("iPhone-Qwen-Record-Voice")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Install a model to create voices"].waitForExistence(timeout: 10))
        snap("iPhone-Qwen-Studio")
    }

    func testProgressiveAudioQueueControlsOnPhone() throws {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        tapTab("Settings", in: app)
        app.staticTexts["iCloud & Storage"].firstMatch.tap()
        let open = app.buttons["Audio generation…"].firstMatch
        for _ in 0..<4 where !open.isHittable { app.swipeUp() }
        XCTAssertTrue(open.waitForExistence(timeout: 8)); open.tap()
        let progressive = app.switches["ProgressiveOfflineAudio"]
        XCTAssertTrue(progressive.waitForExistence(timeout: 10))
        XCTAssertTrue(app.steppers.containing(NSPredicate(format: "label CONTAINS %@", "Chapters or parts ready: 2")).firstMatch.exists)
        snap("iPhone-Progressive-Audio-Queue")
        // SwiftUI exposes the labelled row and the actual thumb as nested
        // switches; tapping the row centre lands on non-interactive padding.
        progressive.switches.firstMatch.tap()
        let window = app.steppers.containing(NSPredicate(format: "label CONTAINS %@", "Chapters or parts ready:")).firstMatch
        XCTAssertTrue(window.waitForNonExistence(timeout: 5))
        app.buttons["Done"].tap()
    }

    func testStudioImportedClipSelectionOnPhone() throws {
        // Studio voices (Ming cloning) are Mac only: Voices & Models has no Studio tab on iOS.
        try XCTSkipIf(true, "Studio voices are available on the Mac only")
        let app = launch(extra: ["-NodusShowMingClone", "file", "-NodusStudioTrimSample", "-NodusSkipStudioTranscription"])
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        tapTab("Settings", in: app)
        app.staticTexts["Voices & Models"].firstMatch.tap()
        app.segmentedControls.buttons["Studio"].firstMatch.tap()
        let start = app.sliders["Sample start"]
        XCTAssertTrue(start.waitForExistence(timeout: 12))
        start.adjust(toNormalizedSliderPosition: 0.2)
        XCTAssertTrue(app.buttons["Listen / stop"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Save Voice"].isEnabled)
        snap("iPhone-Studio-Trim-Selection")
        app.buttons["Cancel"].tap()
    }

    func testPhoneScreens() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60),
                      "The sample library did not finish importing")

        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test captures the iPhone layout")

        snap("iPhone-01-Home")

        tapTab("Library", in: app)
        XCTAssertTrue(app.staticTexts["Library"].firstMatch.waitForExistence(timeout: 10))
        snap("iPhone-02-Library")

        let moby = app.staticTexts["Moby-Dick"].firstMatch
        XCTAssertTrue(moby.waitForExistence(timeout: 10))
        moby.tap()
        XCTAssertTrue(app.staticTexts["Loomings"].firstMatch.waitForExistence(timeout: 15))
        snap("iPhone-03-Reader")

        // "Aa" opens the appearance popover.
        app.buttons["Appearance and typography"].tap()
        XCTAssertTrue(app.switches["This book only"].firstMatch.waitForExistence(timeout: 8))
        snap("iPhone-04-Appearance")
        dismissPopover(in: app)
        app.buttons["Back to library"].tap()

        // Collections have their own tab and search.
        tapTab("Collections", in: app)
        XCTAssertTrue(app.staticTexts["Collections"].firstMatch.waitForExistence(timeout: 10))
        snap("iPhone-05-Collections")
        let history = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'History'")).firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 8))
        history.tap()
        XCTAssertTrue(app.staticTexts["In History"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.textFields["Search this collection"].firstMatch.exists)
        snap("iPhone-06-Collection")
        app.navigationBars.buttons.firstMatch.tap()

        tapTab("Settings", in: app)
        XCTAssertTrue(app.staticTexts["Settings"].firstMatch.waitForExistence(timeout: 10))
        snap("iPhone-07-Settings")

        app.staticTexts["Reading & Typography"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Line spacing"].firstMatch.waitForExistence(timeout: 8))
        snap("iPhone-08-Typography")
        app.navigationBars.buttons.firstMatch.tap()

        app.staticTexts["Voices & Models"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Voices"].firstMatch.waitForExistence(timeout: 10))
        sleep(2)
        snap("iPhone-09-Voices")
        let models = app.buttons["Models"].firstMatch
        if models.waitForExistence(timeout: 3) {
            models.tap()
        } else {
            app.segmentedControls.buttons["Models"].firstMatch.tap()
        }
        sleep(1)
        snap("iPhone-10-Models")

        // Search lives in Library (no separate Search tab).
        tapTab("Library", in: app)
        let field = app.textFields["Search library"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText("Ishmael")
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 8))
        snap("iPhone-11-Search")
        XCTAssertTrue(app.tabBars.buttons["Collections"].exists)
        XCTAssertFalse(app.tabBars.buttons["Search"].exists)
    }

    func testPhoneLibraryCollectionsNavigation() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "iPhone navigation")

        tapTab("Library", in: app)
        let librarySearch = app.textFields["Search library"].firstMatch
        XCTAssertTrue(librarySearch.waitForExistence(timeout: 10))
        let inProgress = app.buttons["In progress"].firstMatch
        XCTAssertTrue(inProgress.exists)
        XCTAssertLessThan(librarySearch.frame.maxY, inProgress.frame.minY)
        XCTAssertLessThan(inProgress.frame.maxY, app.staticTexts["Moby-Dick"].firstMatch.frame.minY)
        XCTAssertFalse(app.buttons["New collection"].exists)
        snap("iPhone-CollectionsUpdate-01-Library")

        tapTab("Collections", in: app)
        let search = app.textFields["Search collections"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["New collection"].exists)
        snap("iPhone-CollectionsUpdate-02-Collections")

        search.tap()
        search.typeText("francoism")
        let nested = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Francoism'")).firstMatch
        XCTAssertTrue(nested.waitForExistence(timeout: 8), "Search must find nested collections")
        nested.tap()
        XCTAssertTrue(app.staticTexts["In Francoism"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.textFields["Search this collection"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertEqual(search.value as? String, "francoism")
        app.buttons["Clear search"].firstMatch.tap()

        search.tap()
        search.typeText("zz-no-such-collection")
        XCTAssertTrue(app.staticTexts["No matches"].waitForExistence(timeout: 8))
        app.buttons["Clear search"].firstMatch.tap()
        app.buttons["Show as list"].tap()
        XCTAssertTrue(app.buttons["Show as grid"].exists)
        let history = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'History'")).firstMatch
        XCTAssertTrue(history.exists)
        history.tap()
        XCTAssertTrue(app.staticTexts["In History"].firstMatch.waitForExistence(timeout: 10))

        tapTab("Library", in: app)
        XCTAssertTrue(librarySearch.waitForExistence(timeout: 8))
        inProgress.tap()
        XCTAssertFalse(app.staticTexts["Meditations"].exists)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].exists)
    }

    func testLongContentsFastScrollAndSingleLineNumbers() throws {
        let app = launch(resetReadingState: true, longContents: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "iPhone contents navigation")
        tapTab("Library", in: app)
        let search = app.textFields["Search library"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("Long Contents Test")
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Long Contents Test'")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 60))
        book.tap()
        let contents = app.buttons["Contents, bookmarks and notes"]
        XCTAssertTrue(contents.waitForExistence(timeout: 30))
        contents.tap()
        let bar = app.otherElements["ReaderContentsScrollbar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        // Grab the thumb directly while the sheet is still at its medium detent.
        let mediumHeight = bar.frame.height
        let thumbCenter = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 22 / mediumHeight))
        let mediumBottom = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99))
        thumbCenter.press(forDuration: 0.05, thenDragTo: mediumBottom)
        XCTAssertTrue(app.staticTexts["ContentsNumber-1200"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["ContentsNumber-1200"].isHittable)
        XCTAssertEqual(bar.frame.height, mediumHeight, accuracy: 2, "Dragging the thumb must not resize the sheet")

        let title = app.navigationBars.firstMatch
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
        let top = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02))
        let bottom = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99))
        bottom.press(forDuration: 0.05, thenDragTo: top)
        XCTAssertTrue(app.staticTexts["ContentsNumber-1"].waitForExistence(timeout: 10))
        top.press(forDuration: 0.05, thenDragTo: bottom)
        let last = app.staticTexts["ContentsNumber-1200"]
        XCTAssertTrue(last.waitForExistence(timeout: 10), "One drag must reach the end of a long contents list")
        XCTAssertLessThan(last.frame.height, last.frame.width, "Four-digit numbers must stay on one line")
        snap("iPhone-ContentsUpdate-01-FastScroll")
        bottom.press(forDuration: 0.1, thenDragTo: top)
        XCTAssertTrue(app.staticTexts["ContentsNumber-1"].waitForExistence(timeout: 10))
        // Normal swipes still work, and the thumb reflects their position.
        app.scrollViews.firstMatch.swipeUp()
        XCTAssertNotEqual(bar.value as? String, "0%")
        top.press(forDuration: 0.1, thenDragTo: bottom)
        let lastChapter = app.buttons.containing(.staticText, identifier: "ContentsNumber-1200").firstMatch
        XCTAssertTrue(lastChapter.waitForExistence(timeout: 10))
        lastChapter.tap()
        XCTAssertTrue(app.staticTexts["Chapter 1200: A journey through the changing seasons"].firstMatch
            .waitForExistence(timeout: 15), "Choosing a chapter after scrubbing must navigate to it")
    }

    func testContentsSearchByTitleAndNumber() throws {
        let app = launch(resetReadingState: true, longContents: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "iPhone contents navigation")
        tapTab("Library", in: app)
        let librarySearch = app.textFields["Search library"].firstMatch
        XCTAssertTrue(librarySearch.waitForExistence(timeout: 10))
        librarySearch.tap()
        librarySearch.typeText("Long Contents Test")
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Long Contents Test'")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 60))
        book.tap()
        let contents = app.buttons["Contents, bookmarks and notes"]
        XCTAssertTrue(contents.waitForExistence(timeout: 30))
        contents.tap()
        let field = app.textFields["Search chapters"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("CHAPTER 1199:")
        let result = app.staticTexts["ContentsNumber-1199"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertTrue(result.isHittable)
        XCTAssertFalse(app.staticTexts["ContentsNumber-1"].exists)
        snap("iPhone-ContentsUpdate-02-Search")
        app.buttons["Clear search"].firstMatch.tap()
        field.typeText("no such chapter")
        XCTAssertTrue(app.staticTexts["No matching chapters"].waitForExistence(timeout: 8))
        app.buttons["Clear search"].firstMatch.tap()
        field.typeText("1199")
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        app.buttons.containing(.staticText, identifier: "ContentsNumber-1199").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Chapter 1199: A journey through the changing seasons"].firstMatch
            .waitForExistence(timeout: 15), "Filtering must preserve the original chapter destination")
    }

    /// A serial novel of 1,300 chapters: the reader opens on a chapter at
    /// once, a chapter found with the contents search opens (its keyboard
    /// must not lay the book out again), reading on crosses the chapters
    /// laid out around the reader, and narration starts without a long wait.
    func testSerialNovelOpensNavigatesAndNarrates() throws {
        // A window of two or three chapters on each side, so that a few
        // dozen page turns reach its end.
        let app = launch(resetReadingState: true,
                         extra: ["-NodusSerialNovelSample", "-NodusWindowCharacters", "20000"])
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "iPhone reader")
        tapTab("Library", in: app)
        let librarySearch = app.textFields["Search library"].firstMatch
        XCTAssertTrue(librarySearch.waitForExistence(timeout: 10))
        librarySearch.tap()
        librarySearch.typeText("Serial Novel Test")
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Serial Novel Test'")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 120), "The serial novel fixture was not imported")
        book.tap()

        // Only the chapters around the reader are laid out: pages are
        // numbered within the chapter, with the progress through the book.
        let chapterProgress = app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH 'Page 1 of' AND label CONTAINS 'in this chapter ·'")).firstMatch
        XCTAssertTrue(chapterProgress.waitForExistence(timeout: 30), "A very long book must open on its chapter at once")
        XCTAssertTrue(chapterProgress.label.hasSuffix("0%"), chapterProgress.label)

        let contents = app.buttons["Contents, bookmarks and notes"]
        XCTAssertTrue(contents.waitForExistence(timeout: 10))
        contents.tap()
        let field = app.textFields["Search chapters"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("282")
        // The position, the title and a longer number all match.
        XCTAssertTrue(app.staticTexts["ContentsNumber-282"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["ContentsNumber-1284"].exists)
        let result = app.buttons.containing(.staticText, identifier: "ContentsNumber-284").firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        result.tap()
        XCTAssertTrue(app.staticTexts["Chapter 282: The Lantern"].firstMatch.waitForExistence(timeout: 15),
                      "A chapter chosen from the contents search must open")
        let arrived = app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH 'Page 1 of' AND label ENDSWITH 'in this chapter · 22%'")).firstMatch
        XCTAssertTrue(arrived.waitForExistence(timeout: 15))
        let pagesInChapter = arrived.label
        snap("iPhone-SerialNovel-01-Chapter")

        // The search keyboard covers the reader; it must not resize the page
        // (the whole book was laid out again, twice, for every search).
        app.buttons["Search in book"].tap()
        let bookSearch = app.textFields["ReaderSearchField"]
        XCTAssertTrue(bookSearch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts[pagesInChapter].firstMatch.waitForExistence(timeout: 10),
                      "The keyboard must not change the number of pages in the chapter")

        // Reading on leaves the chapters first laid out around this one.
        let next = app.buttons["Next page"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        let farChapter = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Chapter 287: '")).firstMatch
        var turns = 0
        while !farChapter.exists, turns < 140 {
            XCTAssertTrue(next.isEnabled, "The reader stopped at the end of the chapters laid out (turn \(turns))")
            next.tap()
            turns += 1
        }
        XCTAssertTrue(farChapter.exists, "Reading on must cross into chapters that were not laid out at first")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'in this chapter ·'")).firstMatch.exists)
        snap("iPhone-SerialNovel-02-ReadOn")

        // Narration starts from this page without parsing the book again.
        app.buttons["Play narration"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Pause narration"].firstMatch.waitForExistence(timeout: 30),
                      "Narration of a very long book must start promptly")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Chapter 287: '")).firstMatch
            .waitForExistence(timeout: 10), "Narration must stay on the chapter the reader was on")
        app.buttons["Pause narration"].firstMatch.tap()
    }

    func testPadScreens() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60),
                      "The sample library did not finish importing")

        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width < 700, "This test captures the iPad layout")

        snap("iPad-01-Library")

        app.staticTexts["Home"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Reading now"].firstMatch.waitForExistence(timeout: 10))
        snap("iPad-02-Home")

        app.staticTexts["All Books"].firstMatch.tap()
        let moby = app.staticTexts["Moby-Dick"].firstMatch
        XCTAssertTrue(moby.waitForExistence(timeout: 10))
        moby.tap()
        XCTAssertTrue(app.staticTexts["Loomings"].firstMatch.waitForExistence(timeout: 15))
        snap("iPad-03-Reader")
        app.buttons["Back to library"].tap()

        app.staticTexts["History"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["In History"].firstMatch.waitForExistence(timeout: 10))
        snap("iPad-04-Collection")

        app.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["Settings"].firstMatch.waitForExistence(timeout: 10))
        snap("iPad-05-Settings")
    }

    func testVoiceSetupThreePaths() throws {
        for language in ["en", "es"] {
            let app = XCUIApplication()
            app.launchArguments = ["-NodusResetVoiceSetup", "-AppleLanguages", "(\(language))", "-AppleLocale", language == "es" ? "es_ES" : "en_US"]
            app.launch()
            XCTAssertTrue(app.buttons["VoiceSetupSystem"].waitForExistence(timeout: 20))
            XCTAssertTrue(app.buttons["VoiceSetupReadOnly"].exists)
            XCTAssertTrue(app.buttons["VoiceSetupChooseModel"].exists)
            for id in ["VoiceSetupSystem", "VoiceSetupChooseModel", "VoiceSetupReadOnly"] {
                XCTAssertTrue(app.buttons[id].isHittable, "All welcome choices must be visible without scrolling")
                XCTAssertTrue(app.windows.firstMatch.frame.contains(app.buttons[id].frame), "Welcome choice is outside the viewport")
            }
            snap("Welcome-\(language)")
            app.buttons["VoiceSetupChooseModel"].tap()
            XCTAssertTrue(app.staticTexts[language == "es" ? "Voces de iOS" : "iOS voices"].firstMatch.waitForExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts["Qwen3-TTS"].exists)
            snap("VoiceModels-\(language)")
            app.terminate()
            app.launch()
            app.buttons["VoiceSetupReadOnly"].tap()
            XCTAssertFalse(app.buttons["VoiceSetupSystem"].waitForExistence(timeout: 2))
            app.terminate()
            app.launch()
            app.buttons["VoiceSetupSystem"].tap()
            XCTAssertFalse(app.buttons["VoiceSetupReadOnly"].waitForExistence(timeout: 2))
            app.terminate()
        }
    }

    /// Capture the welcome on the active display, including Duo posture changes.
    func testDuoWelcomeScreenshots() throws {
        guard let language = ProcessInfo.processInfo.environment["NODUS_APPSTORE_LANG"] else {
            throw XCTSkip("Set TEST_RUNNER_NODUS_APPSTORE_LANG to capture Duo")
        }
        let app = XCUIApplication()
        app.launchArguments = ["-NodusResetVoiceSetup", "-AppleLanguages", "(\(language))",
                               "-AppleLocale", language == "es" ? "es_ES" : "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["VoiceSetupSystem"].waitForExistence(timeout: 30))
        for id in ["VoiceSetupSystem", "VoiceSetupChooseModel", "VoiceSetupReadOnly"] {
            XCTAssertTrue(app.buttons[id].isHittable, "All welcome choices must fit without scrolling")
            XCTAssertTrue(app.windows.firstMatch.frame.contains(app.buttons[id].frame))
        }
        snap("Duo-Choices-\(language)-Welcome")
    }

    func testModelLanguageFiltersPersist() throws {
        let app = launch()
        func assertSelected(_ code: String) {
            let selected = expectation(for: NSPredicate(format: "value == 'Selected'"), evaluatedWith: app.buttons["ModelLanguage-\(code)"])
            wait(for: [selected], timeout: 5)
        }
        func openFilter() {
            XCTAssertTrue(app.buttons["Settings"].firstMatch.waitForExistence(timeout: 30))
            app.buttons["Settings"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Voices & Models"].firstMatch.waitForExistence(timeout: 10))
            app.staticTexts["Voices & Models"].firstMatch.tap()
            let filter = app.buttons["ModelLanguageFilter"]
            XCTAssertTrue(filter.waitForExistence(timeout: 15))
            for _ in 0..<4 where !filter.isHittable { app.swipeUp() }
            filter.tap()
            XCTAssertTrue(app.textFields["ModelLanguageSearch"].waitForExistence(timeout: 8))
        }
        openFilter()
        app.buttons["All languages"].tap()
        let search = app.textFields["ModelLanguageSearch"]
        search.tap()
        search.typeText("English\n")
        app.buttons["ModelLanguage-en"].tap()
        assertSelected("en")
        search.tap()
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 7) + "Spanish\n")
        app.buttons["ModelLanguage-es"].tap()
        assertSelected("es")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue((app.buttons["ModelLanguageFilter"].value as? String ?? "").contains("English"))
        XCTAssertTrue((app.buttons["ModelLanguageFilter"].value as? String ?? "").contains("Spanish"))
        app.terminate()
        app.launch()
        openFilter()
        let restoredSearch = app.textFields["ModelLanguageSearch"]
        restoredSearch.tap()
        restoredSearch.typeText("English\n")
        assertSelected("en")
        restoredSearch.tap()
        restoredSearch.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 7) + "Spanish\n")
        assertSelected("es")
        app.buttons["All languages"].tap()
        app.buttons["Done"].firstMatch.tap()
        XCTAssertEqual(app.buttons["ModelLanguageFilter"].value as? String, "All languages")
        let disclosure = app.buttons["ModelLanguagesToggle-ios-system"]
        XCTAssertTrue(disclosure.waitForExistence(timeout: 10))
        for _ in 0..<4 where !disclosure.isHittable { app.swipeUp() }
        XCTAssertEqual(disclosure.value as? String, "Collapsed")
        disclosure.tap()
        let expanded = expectation(for: NSPredicate(format: "value == 'Expanded'"), evaluatedWith: disclosure)
        wait(for: [expanded], timeout: 5)
        for _ in 0..<4 where !disclosure.isHittable { app.swipeUp() }
        disclosure.tap()
        let collapsed = expectation(for: NSPredicate(format: "value == 'Collapsed'"), evaluatedWith: disclosure)
        wait(for: [collapsed], timeout: 5)
    }

    /// App Store screenshots of the sample library in English or Spanish, on
    /// whichever simulator runs it (6.9" iPhone, 13" iPad). Opt in with
    /// `TEST_RUNNER_NODUS_APPSTORE_LANG=en` or `es`; the images are attached to
    /// the test result as "AppStore-…".
    func testAppStoreScreenshots() throws {
        guard let language = ProcessInfo.processInfo.environment["NODUS_APPSTORE_LANG"] else {
            throw XCTSkip("Set TEST_RUNNER_NODUS_APPSTORE_LANG to en or es")
        }
        let spanish = language == "es"
        func label(_ english: String, _ spanishText: String) -> String { spanish ? spanishText : english }
        let app = XCUIApplication()
        app.launchArguments = ["-NodusSampleLibrary", "-NodusResetReadingState", "-NodusSkipVoiceSetup", "-NodusSilentAudioTests",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", spanish ? "es_ES" : "en_US",
                               "-nodus.narration.preciseWordTiming", "NO"]
        app.launch()
        let isPad = app.windows.firstMatch.frame.width >= 700
        let device = isPad ? "iPad" : "iPhone"
        func shot(_ name: String) {
            sleep(2)
            XCTAssertFalse(app.staticTexts["Narration unavailable"].exists, "Do not publish a failed narration screenshot")
            XCTAssertFalse(app.staticTexts["Narración no disponible"].exists, "Do not publish a failed narration screenshot")
            if name != "04-Search" {
                XCTAssertFalse(app.keyboards.firstMatch.exists, "Close the keyboard before capturing the screen")
            }
            snap("AppStore-\(device)-\(language)-\(name)")
        }

        // The Spanish listing reads a Spanish book: opening it makes it the
        // book to continue on Home.
        if spanish {
            if isPad {
                XCTAssertTrue(app.staticTexts["Todos los libros"].firstMatch.waitForExistence(timeout: 60))
                app.staticTexts["Todos los libros"].firstMatch.tap()
            } else {
                XCTAssertTrue(app.buttons["Leer"].firstMatch.waitForExistence(timeout: 60))
                tapTab("Biblioteca", in: app)
            }
            let quijote = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don Quijote de la Mancha'"))
                .firstMatch
            XCTAssertTrue(quijote.waitForExistence(timeout: 10))
            quijote.tap()
            XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 20))
            app.buttons["Volver a la biblioteca"].firstMatch.tap()
            if !isPad { tapTab("Inicio", in: app) }
        }

        // Home and library.
        if isPad {
            let home = app.staticTexts[label("Home", "Inicio")].firstMatch
            XCTAssertTrue(home.waitForExistence(timeout: 60))
            sleep(4)
            if !spanish { shot("02-Library") }
            home.tap()
        }
        let read = app.buttons[label("Read", "Leer")].firstMatch
        XCTAssertTrue(read.waitForExistence(timeout: 60))
        sleep(3)
        shot("01-Home")
        if isPad, spanish {
            app.staticTexts["Todos los libros"].firstMatch.tap()
            app.swipeDown()
            app.swipeDown()
            shot("02-Library")
            app.staticTexts["Inicio"].firstMatch.tap()
        }
        if !isPad {
            tapTab(label("Library", "Biblioteca"), in: app)
            // Back at the top after opening a book from the list.
            app.swipeDown()
            app.swipeDown()
            shot("02-Library")
            tapTab(label("Home", "Inicio"), in: app)
        }

        // Reading, search, Read & Listen and the player.
        XCTAssertTrue(read.waitForExistence(timeout: 10))
        read.tap()
        let page = app.textViews.firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 20))
        shot("03-Reader")

        app.buttons[label("Search in book", "Buscar en el libro")].firstMatch.tap()
        let field = app.textFields["ReaderSearchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(spanish ? "hidalgo" : "whenever")
        let counter = app.staticTexts["ReaderSearchCounter"]
        let found = expectation(for: NSPredicate(format: "label CONTAINS %@", label(" of ", " de ")),
                                evaluatedWith: counter)
        wait(for: [found], timeout: 15)
        // The keyboard's first-use tip, then the Search key hides the keyboard.
        let tip = app.buttons[label("Continue", "Continuar")].firstMatch
        if tip.waitForExistence(timeout: 2) { tip.tap() }
        let searchKey = app.keyboards.buttons[label("Search", "Buscar")].firstMatch
        if searchKey.exists { searchKey.tap() } else { field.typeText("\n") }
        shot("04-Search")
        app.buttons["ReaderSearchClose"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Reader search must release the keyboard when closed")

        page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
        XCTAssertTrue(app.staticTexts[label("READ & LISTEN", "LEER Y ESCUCHAR")].waitForExistence(timeout: 25))
        sleep(3)
        shot("05-ReadAndListen")
        let openPlayer = app.buttons[label("Open player", "Abrir reproductor")].firstMatch
        if openPlayer.waitForExistence(timeout: 5) {
            openPlayer.tap()
            XCTAssertTrue(app.buttons[label("Playback speed", "Velocidad de reproducción")].firstMatch.waitForExistence(timeout: 10))
            XCTAssertTrue(app.buttons[label("Playback speed", "Velocidad de reproducción")].firstMatch.isHittable, "Playback controls must fit without scrolling")
            XCTAssertTrue(app.buttons[label("Voice for this book", "Voz para este libro")].firstMatch.isHittable, "Voice controls must fit without scrolling")
            for id in ["PlayerSleepTimer", "PlayerReadingMode"] {
                XCTAssertTrue(app.buttons[id].firstMatch.isHittable, "All player controls must fit without scrolling")
            }
            XCTAssertTrue(app.windows.firstMatch.frame.contains(app.buttons["PlayerReturnToNarration"].firstMatch.frame))
            shot("06-Player")
            app.buttons[label("Close player", "Cerrar reproductor")].firstMatch.tap()
        }
        app.buttons[label("Back to library", "Volver a la biblioteca")].firstMatch.tap()

        // A PDF in Intelligent Reading.
        if isPad {
            app.staticTexts[label("All Books", "Todos los libros")].firstMatch.tap()
        } else {
            tapTab(label("Library", "Biblioteca"), in: app)
        }
        let pdf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@",
                                                   "Experiments in Plant Hybridization")).firstMatch
        if !pdf.waitForExistence(timeout: 5) {
            app.swipeUp()
        }
        XCTAssertTrue(pdf.waitForExistence(timeout: 10))
        // An element can be hittable while its centre is covered by the
        // floating player. Move the PDF's tap point above that accessory.
        for _ in 0..<5 {
            let player = app.buttons["MiniPlayerOpen"].firstMatch
            let safeBottom = player.exists ? player.frame.minY - 12 : app.windows.firstMatch.frame.maxY - 100
            if pdf.isHittable, pdf.frame.midY < safeBottom { break }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)),
                       withVelocity: .slow, thenHoldForDuration: 0.25)
        }
        XCTAssertTrue(pdf.isHittable)
        let playerBeforePDF = app.buttons["MiniPlayerOpen"].firstMatch
        if playerBeforePDF.exists { XCTAssertLessThan(pdf.frame.midY, playerBeforePDF.frame.minY - 12) }
        pdf.tap()
        let intelligent = app.segmentedControls.buttons[label("Intelligent Reading", "Lectura inteligente")].firstMatch
        XCTAssertTrue(intelligent.waitForExistence(timeout: 15))
        intelligent.tap()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 60))
        shot("07-PDF")
        app.buttons[label("Back to library", "Volver a la biblioteca")].firstMatch.tap()

        // Settings: themes, voices, iCloud.
        if isPad {
            app.buttons[label("Settings", "Ajustes")].firstMatch.tap()
        } else {
            tapTab(label("Settings", "Ajustes"), in: app)
        }
        XCTAssertTrue(app.staticTexts[label("Voices & Models", "Voces y modelos")].firstMatch
            .waitForExistence(timeout: 10))
        let miniPlayer = app.buttons["MiniPlayerOpen"].firstMatch
        XCTAssertTrue(miniPlayer.exists)
        XCTAssertGreaterThan(miniPlayer.frame.midY, app.windows.firstMatch.frame.midY, "Mini player belongs at the bottom")
        XCTAssertLessThan(app.windows.firstMatch.frame.maxY - miniPlayer.frame.maxY, 120, "Mini player must stay near the bottom safe area")
        shot("08-Settings")
        app.staticTexts[label("Voices & Models", "Voces y modelos")].firstMatch.tap()
        XCTAssertTrue(app.staticTexts[label("iOS voices", "Voces de iOS")].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons[label("Settings", "Ajustes")].exists, "App navigation must remain visible in voice settings")
        XCTAssertTrue(app.buttons[label("Settings", "Ajustes")].firstMatch.isHittable, "App navigation must remain usable in voice settings")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.70))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)),
                   withVelocity: .slow, thenHoldForDuration: 0.25)
        XCTAssertTrue(app.buttons[label("Settings", "Ajustes")].firstMatch.isHittable)
        shot("09-VoiceModels")
    }

    func testListenStartsNarration() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        app.buttons["Listen"].tap()
        let mode = app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", "FROM CHAPTER")).firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 25))
        sleep(3)
        snap("iPhone-12-Player")

        let speed = app.buttons["Playback speed"]
        XCTAssertTrue(speed.waitForExistence(timeout: 8))
        speed.tap()
        let intermediateSpeed = app.buttons["1.35×"].firstMatch
        XCTAssertTrue(intermediateSpeed.waitForExistence(timeout: 5))
        snap("iPhone-SpeedUpdate-01-Options")
        intermediateSpeed.tap()
        XCTAssertEqual(speed.value as? String, "1.35×")
        snap("iPhone-SpeedUpdate-02-Selected")

        app.buttons["Close player"].tap()
        let miniPlayer = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Open player'")
        ).firstMatch
        XCTAssertTrue(miniPlayer.waitForExistence(timeout: 8))
        sleep(1)
        snap("iPhone-14-MiniPlayer")
    }

    func testReaderWordTapStartsReadAndListen() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        app.buttons["Read"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Loomings"].firstMatch.waitForExistence(timeout: 15))

        let body = app.textViews.firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 8))
        body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()

        let capsule = app.staticTexts["READ & LISTEN"]
        XCTAssertTrue(capsule.waitForExistence(timeout: 25))
        sleep(3)
        snap("iPhone-13-ReadAndListen")
    }

    /// Deleting a book asks beside that book, not at the bottom of the screen.
    func testDeleteConfirmationOpensBesideTheBook() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        tapTab("Library", in: app)
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don Quijote'")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 10))
        book.press(forDuration: 1.2)
        let delete = app.buttons["Delete from Library…"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()

        let confirm = app.buttons["Delete from Library"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        // The bubble points at the cover from above, below or the side (a
        // real iPhone put it to the right). Anchored to the screen it opened
        // at the top, more than 100 pt from the cover.
        let a = confirm.frame, b = book.frame
        let horizontalGap = max(0, max(a.minX - b.maxX, b.minX - a.maxX))
        let verticalGap = max(0, max(a.minY - b.maxY, b.minY - a.maxY))
        // The button sits below the bubble's title and message.
        let besideOrAbove = horizontalGap < 60 && verticalGap < 60
        let below = horizontalGap < 60 && (0..<260).contains(a.minY - b.maxY)
        XCTAssertTrue(besideOrAbove || below,
                      "The confirmation did not open beside the book (\(a) vs \(b))")
        snap("iPhone-DeleteBesideBook")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        XCTAssertTrue(book.waitForExistence(timeout: 5), "Dismissing must not delete the book")
    }

    /// Narration updates the text on every word; a long press must still
    /// select a passage and the text must not move away from it.
    func testSelectingTextWhileNarrating() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        app.buttons["Read"].firstMatch.tap()
        let body = app.textViews.firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 15))
        body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 25)
                      || app.staticTexts["READ & LISTEN"].firstMatch.exists)
        sleep(3)

        let screen = app.windows.firstMatch
        screen.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.40))
            .press(forDuration: 1.2, thenDragTo: screen.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.55)))
        let highlight = app.menuItems["Highlight"].firstMatch
        let highlightButton = app.buttons["Highlight"].firstMatch
        XCTAssertTrue(highlight.waitForExistence(timeout: 4) || highlightButton.exists,
                      "No passage was selected while narration played")
        sleep(3)
        XCTAssertTrue(highlight.exists || highlightButton.exists,
                      "The selection was lost while narration kept playing")
    }

    func testPagedReaderTurnsPagesAndBookmarks() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        app.buttons["Read"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Loomings"].firstMatch.waitForExistence(timeout: 15))
        let firstPage = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Page 1 of'")).firstMatch
        XCTAssertTrue(firstPage.waitForExistence(timeout: 15))

        app.swipeLeft()
        let secondPage = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Page 2 of'")).firstMatch
        XCTAssertTrue(secondPage.waitForExistence(timeout: 15))

        if app.buttons["Remove bookmark from this page"].waitForExistence(timeout: 2) {
            // The simulator keeps the sample library between runs and this page
            // may already carry a bookmark from an earlier test.
        } else {
            let addBookmark = app.buttons["Bookmark this page"]
            XCTAssertTrue(addBookmark.waitForExistence(timeout: 5))
            addBookmark.tap()
        }
        app.buttons["Contents, bookmarks and notes"].tap()
        let bookmarksTab = app.buttons["Bookmarks"].firstMatch
        if bookmarksTab.waitForExistence(timeout: 3) {
            bookmarksTab.tap()
        } else {
            app.segmentedControls.buttons["Bookmarks"].firstMatch.tap()
        }
        XCTAssertTrue(app.staticTexts["Page 2"].firstMatch.waitForExistence(timeout: 8))
        snap("iPhone-15-Bookmarks")
    }

    func testReaderSearchStepsThroughMatches() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        app.buttons["Read"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Loomings"].firstMatch.waitForExistence(timeout: 15))
        let page = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Page 1 of'")).firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 15))

        app.buttons["Search in book"].tap()
        let field = app.textFields["ReaderSearchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        // Three times in the sample's first chapter.
        field.typeText("whenever")

        let counter = app.staticTexts["ReaderSearchCounter"]
        func waitForCounter(_ format: String, _ argument: String) {
            let matched = expectation(for: NSPredicate(format: format, argument), evaluatedWith: counter)
            wait(for: [matched], timeout: 15)
        }
        waitForCounter("label BEGINSWITH %@", "1 of ")
        let total = counter.label.components(separatedBy: " of ").last ?? ""
        XCTAssertGreaterThanOrEqual(Int(total) ?? 0, 3)

        app.buttons["Next match"].tap()
        waitForCounter("label BEGINSWITH %@", "2 of ")
        app.buttons["Previous match"].tap()
        waitForCounter("label BEGINSWITH %@", "1 of ")
        // Before the first match comes the last one.
        app.buttons["Previous match"].tap()
        waitForCounter("label == %@", "\(total) of \(total)")
        snap("iPhone-21-ReaderSearch")

        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Search in book"].waitForExistence(timeout: 5))
        XCTAssertFalse(field.exists)
    }

    func testNeuralVoiceNarration() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        tapTab("Settings", in: app)
        app.staticTexts["Voices & Models"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Voices"].firstMatch.waitForExistence(timeout: 10))
        app.segmentedControls.buttons["Models"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Kokoro 82M"].waitForExistence(timeout: 10))

        // Phonon's own button: iOS voices come first in the list and offer one too.
        let useModel = app.buttons["UseModel-phonon-31m-en"].firstMatch
        if useModel.waitForExistence(timeout: 5) {
            useModel.tap()
        } else if !app.staticTexts["Voice engine selected"].waitForExistence(timeout: 3) {
            throw XCTSkip("No neural model is installed in this simulator; install Phonon from Models to run this test.")
        }

        app.segmentedControls.buttons["Voices"].firstMatch.tap()
        // iOS voices can be the selected engine: then Phonon must be installed to go on.
        guard app.staticTexts["Phonon 31M"].firstMatch.waitForExistence(timeout: 8) else {
            throw XCTSkip("Phonon is not installed in this simulator; install it from Models to run this test.")
        }
        let systemVoice = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS 'System · English'")
        ).firstMatch
        XCTAssertFalse(systemVoice.waitForExistence(timeout: 2),
                       "The voice list still shows voices from a non-selected engine")

        tapTab("Home", in: app)
        let listen = app.buttons["Listen"].firstMatch
        XCTAssertTrue(listen.waitForExistence(timeout: 10))
        listen.tap()

        let pause = app.buttons["Pause narration"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 180),
                      "Neural narration never started")
        // The player names the voice's model ("Phonon 31M").
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Phonon'"))
            .firstMatch.waitForExistence(timeout: 10))
        snap("iPhone-18-NeuralNarration")

        let progressed = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Sentence 3 '")
        ).firstMatch
        XCTAssertTrue(progressed.waitForExistence(timeout: 90),
                      "Phonon audio never advanced past the second sentence")
        sleep(2)
        snap("iPhone-19-NeuralProgress")
    }

    func testVoicePickerStartsWithBookLanguage() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        // This picker only makes sense once a neural voice is installed; the
        // system catalogue is intentionally gone.
        tapTab("Settings", in: app)
        app.staticTexts["Voices & Models"].firstMatch.tap()
        let noModelInSettings = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS 'No voice model is installed'")
        ).firstMatch
        if noModelInSettings.waitForExistence(timeout: 3) {
            throw XCTSkip("No neural model is installed in this simulator.")
        }
        app.navigationBars.buttons.firstMatch.tap()

        tapTab("Library", in: app)
        let spanishBook = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Don Quijote de la Mancha'")
        ).firstMatch
        XCTAssertTrue(spanishBook.waitForExistence(timeout: 10))
        spanishBook.tap()

        let page = app.textViews.firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 20))
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()

        let openPlayer = app.buttons["Open player"].firstMatch
        XCTAssertTrue(openPlayer.waitForExistence(timeout: 30))
        openPlayer.tap()

        // The model narrating is always credited, with its licence.
        XCTAssertTrue(app.staticTexts["Powered by"].firstMatch.waitForExistence(timeout: 10))
        snap("Player-ModelCredit")
        let voiceControl = app.buttons["Voice for this book"].firstMatch
        XCTAssertTrue(voiceControl.waitForExistence(timeout: 10))
        voiceControl.tap()

        // There are no system voices in the picker any more.
        XCTAssertFalse(app.buttons["System"].waitForExistence(timeout: 2))

        let noModel = app.staticTexts["No voice model"].firstMatch
        if noModel.waitForExistence(timeout: 3) {
            throw XCTSkip("No neural model is installed in this simulator; system voices are intentionally absent.")
        }

        let spanishSection = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Spanish'")
        ).firstMatch
        XCTAssertTrue(spanishSection.waitForExistence(timeout: 8),
                      "The voice picker did not start on the book's language")

        let englishNeural = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Phonon'")
        )
        XCTAssertTrue(englishNeural.allElementsBoundByIndex.allSatisfy { !$0.isHittable },
                      "English neural voices were shown before the Spanish book voices")

        // Each voice can be heard before choosing it: the sample button spins
        // while the model loads, and playing it does not choose the voice.
        let sample = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Play sample'")
        ).firstMatch
        XCTAssertTrue(sample.waitForExistence(timeout: 5), "The voice picker has no sample button")
        sample.tap()
        let activeSample = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Loading sample' OR label BEGINSWITH 'Stop sample'")
        ).firstMatch
        XCTAssertTrue(activeSample.waitForExistence(timeout: 10), "The sample did not start loading")
        snap("Player-VoicePickerSample")
        XCTAssertTrue(app.navigationBars["Voice for this book"].exists,
                      "Playing a sample closed the voice picker")
        if activeSample.exists { activeSample.tap() }

        // The model filter sits next to the language filter and contains only
        // installed neural models.
        let modelFilter = app.buttons["Filter by Model"].firstMatch
        XCTAssertTrue(modelFilter.waitForExistence(timeout: 5))
        modelFilter.tap()
        XCTAssertFalse(app.buttons["System"].waitForExistence(timeout: 2))
    }

    func testICloudAndStorage() throws {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        tapTab("Settings", in: app)
        let storage = app.staticTexts["iCloud & Storage"].firstMatch
        XCTAssertTrue(storage.waitForExistence(timeout: 10))
        storage.tap()
        XCTAssertTrue(app.staticTexts["iCloud"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Sync with iCloud"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Sync is off"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Troubleshooting"].waitForExistence(timeout: 5))
        snap("iPhone-20-ICloudStorage")
    }

    func testPDFIntelligentReading() throws {
        // Earlier runs reorder Home; start from the sample's reading state.
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        let pdf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@",
                                                    "Experiments in Plant Hybridization")).firstMatch
        XCTAssertTrue(pdf.waitForExistence(timeout: 10))
        pdf.tap()

        let intelligent = app.segmentedControls.buttons["Intelligent Reading"].firstMatch
        XCTAssertTrue(intelligent.waitForExistence(timeout: 15))
        intelligent.tap()

        let pageMarker = app.buttons.matching(NSPredicate(format: "label == 'Page 1'")).firstMatch
        XCTAssertTrue(pageMarker.waitForExistence(timeout: 60))
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 20))
        snap("iPhone-16-PDFReflow")

        app.buttons["Original page panel"].tap()
        XCTAssertTrue(app.staticTexts["Original page"].firstMatch.waitForExistence(timeout: 10))
        snap("iPhone-17-PDFSource")

        // The panel's arrows turn the reflow too, and the panel follows it.
        let pageCounter = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '1 / '")).firstMatch
        XCTAssertTrue(pageCounter.waitForExistence(timeout: 5))
        let nextSourcePage = app.buttons.matching(identifier: "PDFSourceNextPage").firstMatch
        XCTAssertTrue(nextSourcePage.isHittable)
        nextSourcePage.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let secondPage = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '2 / '")).firstMatch
        XCTAssertTrue(secondPage.waitForExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        let readerPage = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Page 2 of'")).firstMatch
        XCTAssertTrue(readerPage.waitForExistence(timeout: 5), "The reflow did not move to page 2")

        // Tapping a word of the reflowed text starts Read & Listen.
        let visibleText = try XCTUnwrap(app.textViews.allElementsBoundByIndex.first { $0.isHittable })
        visibleText.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["READ & LISTEN"].waitForExistence(timeout: 25),
                      "Read & Listen did not start from Intelligent Reading")
    }

    /// On a wide reader the original page sits beside Intelligent Reading and
    /// the mode bar's button hides and shows it.
    func testPDFOriginalPagePanelHidesAndShows() throws {
        let app = launch(resetReadingState: true)
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width < 700, "This test runs on iPad")
        app.staticTexts["All Books"].firstMatch.tap()
        let pdf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@",
                                                    "Experiments in Plant Hybridization")).firstMatch
        XCTAssertTrue(pdf.waitForExistence(timeout: 30))
        pdf.tap()
        let intelligent = app.segmentedControls.buttons["Intelligent Reading"].firstMatch
        XCTAssertTrue(intelligent.waitForExistence(timeout: 15))
        intelligent.tap()

        let panelNote = app.staticTexts["Regions are detected locally. Nothing is uploaded."].firstMatch
        XCTAssertTrue(panelNote.waitForExistence(timeout: 60), "The original page is beside the text")
        let toggle = app.buttons["PDFSourcePanelToggle"].firstMatch
        XCTAssertEqual(toggle.value as? String, "Shown")
        toggle.tap()
        XCTAssertFalse(panelNote.waitForExistence(timeout: 2), "The panel hides")
        XCTAssertEqual(toggle.value as? String, "Hidden")
        toggle.tap()
        XCTAssertTrue(panelNote.waitForExistence(timeout: 5), "The panel comes back")
    }

    func testPDFReflowHighlightAndNote() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        let pdf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@",
                                                    "Experiments in Plant Hybridization")).firstMatch
        XCTAssertTrue(pdf.waitForExistence(timeout: 10))
        pdf.tap()
        let intelligent = app.segmentedControls.buttons["Intelligent Reading"].firstMatch
        XCTAssertTrue(intelligent.waitForExistence(timeout: 15))
        intelligent.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Page 1'")).firstMatch
            .waitForExistence(timeout: 60))

        // Select a word in a reflowed paragraph and highlight it.
        let paragraphs = app.textViews
        XCTAssertTrue(paragraphs.firstMatch.waitForExistence(timeout: 20))
        let target = paragraphs.count > 1 ? paragraphs.element(boundBy: 1) : paragraphs.firstMatch
        target.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).press(forDuration: 1.2)
        let highlight = app.menuItems["Highlight"].firstMatch.exists
            ? app.menuItems["Highlight"].firstMatch : app.buttons["Highlight"].firstMatch
        XCTAssertTrue(highlight.waitForExistence(timeout: 8), "The selection menu offers Highlight")
        highlight.tap()
        let yellow = app.menuItems["Yellow"].firstMatch.waitForExistence(timeout: 3)
            ? app.menuItems["Yellow"].firstMatch : app.buttons["Yellow"].firstMatch
        XCTAssertTrue(yellow.waitForExistence(timeout: 5))
        yellow.tap()

        XCTAssertTrue(app.navigationBars["Add Highlight"].waitForExistence(timeout: 8))
        // The sheet's note field, not a reflow paragraph behind the sheet.
        let noteEditor = app.textViews["annotationNoteEditor"].firstMatch
        XCTAssertTrue(noteEditor.waitForExistence(timeout: 5))
        noteEditor.tap()
        noteEditor.typeText("Mendel's ratio")
        app.buttons["Save"].firstMatch.tap()
        sleep(1)
        snap("iPhone-24-PDFHighlight")

        // The note is listed by page in the contents sheet.
        app.buttons["Contents, bookmarks and notes"].tap()
        let notes = app.segmentedControls.buttons["Notes"].firstMatch
        XCTAssertTrue(notes.waitForExistence(timeout: 8))
        notes.tap()
        let noteRow = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Page '")).firstMatch
        XCTAssertTrue(noteRow.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Mendel's ratio"].firstMatch.waitForExistence(timeout: 3))
        snap("iPhone-25-PDFNotes")
    }

    func testReaderAppearancePopoverAndContinuousScroll() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let isPad = app.windows.firstMatch.frame.width >= 700

        if isPad {
            // iPad opens on the library grid; Home has no Read button.
            app.staticTexts["All Books"].firstMatch.tap()
            let moby = app.staticTexts["Moby-Dick"].firstMatch
            XCTAssertTrue(moby.waitForExistence(timeout: 10))
            moby.tap()
        } else {
            app.buttons["Read"].firstMatch.tap()
        }
        XCTAssertTrue(app.staticTexts["Loomings"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(pageLabel(in: app, beginningWith: "Page 1 of").waitForExistence(timeout: 15))

        // The "Aa" button opens a popover, not a full-screen sheet.
        openAppearance(in: app)
        XCTAssertTrue(app.switches["This book only"].firstMatch.waitForExistence(timeout: 5))
        let sepia = app.buttons["Sepia theme"].firstMatch
        XCTAssertTrue(sepia.waitForExistence(timeout: 5))
        sepia.tap()
        snap(isPad ? "iPad-06-AppearancePopover" : "iPhone-21-AppearancePopover")
        // Reading modes are offered only with auto-scroll while listening off; another
        // test may have left it on in this shared simulator.
        let follow = app.switches["AutoScrollNarrationToggle"].firstMatch
        if follow.waitForExistence(timeout: 3), follow.value as? String == "1" {
            if !follow.isHittable {
                app.scrollViews.containing(.switch, identifier: "AutoScrollNarrationToggle").firstMatch.swipeUp()
            }
            follow.tap()
            // Back to the top of the popover by dragging from the row's label:
            // on a large iPhone the scroll view itself reports an empty visible frame.
            let start = follow.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 400)))
        }

        if isPad {
            // The sample book fits on about one iPad screen; larger text gives
            // the continuous column something to scroll through.
            let larger = app.buttons["Larger text"].firstMatch
            XCTAssertTrue(larger.waitForExistence(timeout: 5))
            for _ in 0..<12 where larger.isEnabled { larger.tap() }
        }

        // Continuous vertical scroll.
        chooseFlow("Scroll down", in: app)
        dismissPopover(in: app)
        XCTAssertTrue(app.staticTexts["Loomings"].firstMatch.waitForExistence(timeout: 15))
        app.swipeUp(velocity: .fast)
        app.swipeUp(velocity: .fast)
        XCTAssertTrue(pageLabel(in: app, notBeginningWith: "Page 1 of").waitForExistence(timeout: 10),
                      "Scrolling down should advance the reading position")
        snap(isPad ? "iPad-07-ScrollVertical" : "iPhone-22-ScrollVertical")

        // Continuous horizontal strip of columns.
        openAppearance(in: app)
        chooseFlow("Scroll across", in: app)
        dismissPopover(in: app)
        app.swipeLeft(velocity: .fast)
        app.swipeLeft(velocity: .fast)
        XCTAssertTrue(pageLabel(in: app, notBeginningWith: "Page 1 of").waitForExistence(timeout: 10))
        snap(isPad ? "iPad-08-ScrollHorizontal" : "iPhone-23-ScrollHorizontal")

        // Restore the shared defaults for the other tests.
        openAppearance(in: app)
        chooseFlow("Paged", in: app)
        app.buttons["Dark theme"].firstMatch.tap()
        dismissPopover(in: app)
    }

    func testReaderFeedbackAppearanceAndCenteredTransport() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        if app.windows.firstMatch.frame.width >= 700 {
            app.staticTexts["All Books"].firstMatch.tap()
            app.staticTexts["Moby-Dick"].firstMatch.tap()
        } else {
            app.buttons["Read"].firstMatch.tap()
        }
        let play = app.buttons["Play narration"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 20))
        XCTAssertEqual(play.frame.midX, app.windows.firstMatch.frame.midX, accuracy: 2,
                       "Play/Pause must be centred, independently of the voice label")
        openAppearance(in: app)
        let toggle = app.switches["AutoScrollNarrationToggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if !toggle.isHittable { app.scrollViews.containing(.switch, identifier: "AutoScrollNarrationToggle").firstMatch.swipeUp() }
        XCTAssertTrue(toggle.isHittable)
        let initialValue = toggle.value as? String
        toggle.tap()
        XCTAssertNotEqual(toggle.value as? String, initialValue)
        let picker = app.descendants(matching: .any).matching(identifier: "NarrationHighlightPicker").firstMatch
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        app.buttons["Sentence only"].firstMatch.tap()
        snap("Build29-Reader-HighlightSettings")
        dismissPopover(in: app)
        openAppearance(in: app)
        XCTAssertEqual(toggle.value as? String, initialValue == "1" ? "0" : "1")
        // Restore the shared defaults for the remaining tests.
        if !toggle.isHittable { app.scrollViews.containing(.switch, identifier: "AutoScrollNarrationToggle").firstMatch.swipeUp() }
        if (toggle.value as? String) != "1" { toggle.tap() }
        picker.tap()
        app.buttons["Sentence and word"].firstMatch.tap()
        dismissPopover(in: app)
    }

    func testPausedNarrationResumesAfterRelaunch() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        if app.windows.firstMatch.frame.width >= 700 { app.staticTexts["Home"].firstMatch.tap() }
        app.buttons["Listen"].firstMatch.tap()
        let pause = app.buttons["Pause"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 90))
        pause.tap()
        let next = app.buttons["Next sentence"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        // Move well away from the chapter opener while staying paused.
        for _ in 0..<3 { next.tap() }
        let scrubber = app.descendants(matching: .any).matching(identifier: "Position in chapter").firstMatch
        let saved = try XCTUnwrap(scrubber.value as? String)
        app.terminate()
        app.launchArguments.removeAll { $0 == "-NodusResetReadingState" }
        app.launch()
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        if app.windows.firstMatch.frame.width >= 700 { app.staticTexts["Home"].firstMatch.tap() }
        app.buttons["Listen"].firstMatch.tap()
        XCTAssertTrue(scrubber.waitForExistence(timeout: 30))
        XCTAssertEqual(scrubber.value as? String, saved,
                       "Closing and reopening must restore the paused sentence rather than the chapter opener")
        if pause.exists { pause.tap() }
        snap("Build29-PausedPositionRestored")
    }

    // MARK: - Helpers

    private func pageLabel(in app: XCUIApplication, beginningWith prefix: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func pageLabel(in app: XCUIApplication, notBeginningWith prefix: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(
            format: "label BEGINSWITH 'Page ' AND label CONTAINS ' of ' AND NOT (label BEGINSWITH %@)", prefix
        )).firstMatch
    }

    private func openAppearance(in app: XCUIApplication) {
        let button = app.buttons["Appearance and typography"]
        XCTAssertTrue(button.waitForExistence(timeout: 8))
        button.tap()
    }

    private func chooseFlow(_ label: String, in app: XCUIApplication) {
        let segment = app.buttons[label].firstMatch
        if segment.waitForExistence(timeout: 3) {
            segment.tap()
            return
        }
        let fallback = label == "Paged" ? app.buttons["Paged"].firstMatch
            : (label == "Scroll down" ? app.buttons["Continuous vertical scroll"].firstMatch
                                      : app.buttons["Continuous horizontal scroll"].firstMatch)
        XCTAssertTrue(fallback.waitForExistence(timeout: 3), "Reading mode \(label) was not found")
        fallback.tap()
    }

    private func dismissPopover(in app: XCUIApplication) {
        let region = app.otherElements["PopoverDismissRegion"].firstMatch
        if region.waitForExistence(timeout: 2) {
            region.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()
        }
        XCTAssertFalse(app.switches["This book only"].firstMatch.waitForExistence(timeout: 1))
    }

    func testVoiceSetupOpensModelCatalog() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-NodusResetVoiceSetup", "-NodusSilentAudioTests",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let title = app.staticTexts["A voice for every book."]
        XCTAssertTrue(title.waitForExistence(timeout: 15),
                      "The first-run voice setup did not appear")
        let choose = app.buttons["VoiceSetupChooseModel"]
        XCTAssertTrue(choose.exists)
        XCTAssertFalse(app.buttons["VoiceSetupNotNow"].exists,
                       "The mandatory voice setup must not be dismissible")
        choose.tap()

        XCTAssertTrue(app.staticTexts["Kokoro 82M"].waitForExistence(timeout: 15),
                      "The voice setup button did not open the model catalogue")
        XCTAssertFalse(app.buttons["System"].exists,
                       "The model catalogue still offers system voices")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Speed")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Naturalness")).firstMatch.exists)
        let top = XCTAttachment(screenshot: app.screenshot())
        top.name = "Model catalogue metrics"; top.lifetime = .keepAlways
        add(top)
        let linnet = app.staticTexts["LinnetTTS"].firstMatch
        for _ in 0..<12 where !linnet.isHittable { app.swipeUp() }
        XCTAssertTrue(linnet.isHittable, "Linnet must be discoverable in the same catalogue")
        let bottom = XCTAttachment(screenshot: app.screenshot())
        bottom.name = "Linnet catalogue card"; bottom.lifetime = .keepAlways
        add(bottom)
    }

    func testReaderNarrationChapterModeScrubberAndSavedSpeed() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        if app.windows.firstMatch.frame.width >= 700 {
            app.staticTexts["Home"].firstMatch.tap()
        }
        app.buttons["Read"].firstMatch.tap()
        let play = app.buttons["Play narration"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 20), "Narration must be available before tapping the book text")
        XCTAssertTrue(play.isHittable)
        play.tap()
        XCTAssertTrue(app.buttons["Pause narration"].firstMatch.waitForExistence(timeout: 90))
        app.buttons["Contents, bookmarks and notes"].tap()
        let chapter = app.buttons.containing(.staticText, identifier: "ContentsNumber-2").firstMatch
        XCTAssertTrue(chapter.waitForExistence(timeout: 10))
        chapter.tap()
        app.buttons["Open player"].tap()
        XCTAssertTrue(app.staticTexts["Chapter 2 of 3"].waitForExistence(timeout: 30),
                      "Changing chapters must also move narration")
        let pause = app.buttons["Pause"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 30))
        pause.tap()
        let scrubber = app.descendants(matching: .any).matching(identifier: "Position in chapter").firstMatch
        XCTAssertTrue(scrubber.waitForExistence(timeout: 10))
        let position = scrubber.value as? String
        scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        XCTAssertEqual(scrubber.value as? String, position, "A tap on the track must not seek")
        if !app.buttons["Playback speed"].exists || !app.buttons["Playback speed"].isHittable {
            // iPad presents a shorter sheet: reveal the controls below transport.
            app.scrollViews.containing(.button, identifier: "Close player").firstMatch.swipeUp()
        }
        app.buttons["Playback speed"].tap()
        app.buttons["1.35×"].firstMatch.tap()
        app.buttons["Reading mode"].tap()
        app.buttons["Read & Listen"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Back to library"].waitForExistence(timeout: 10),
                      "Read & Listen must return to the reader")
        app.buttons["Back to library"].tap()
        let mini = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Read, Moby-Dick'")).firstMatch
        XCTAssertTrue(mini.waitForExistence(timeout: 10))
        mini.tap()
        XCTAssertTrue(app.buttons["Contents, bookmarks and notes"].waitForExistence(timeout: 15),
                      "The read-along mini player must open the reader")
        app.terminate()
        app.launch()
        if app.windows.firstMatch.frame.width >= 700 {
            // A relaunch restores the tablet library rather than the Home tab;
            // select Home so the book exposes its Read/Listen actions again.
            let home = app.staticTexts["Home"].firstMatch
            XCTAssertTrue(home.waitForExistence(timeout: 30),
                          "The tablet sidebar must be usable after a relaunch")
            home.tap()
        }
        XCTAssertTrue(app.buttons["Listen"].firstMatch.waitForExistence(timeout: 45))
        app.buttons["Listen"].firstMatch.tap()
        let speed = app.buttons["Playback speed"]
        XCTAssertTrue(speed.waitForExistence(timeout: 30))
        XCTAssertEqual(speed.value as? String, "1.35×", "Speed must survive a full app relaunch")
        snap("iPhone-Build28-NarrationRegression")
    }

    func testImmersiveAudioSettingsAndReaderControls() throws {
        let app = launch(resetReadingState: true, immersive: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let pad = app.windows.firstMatch.frame.width >= 700

        // Settings › Immersive Audio: off by default, then on with a profile.
        if pad {
            app.buttons["Settings"].firstMatch.tap()
        } else {
            tapTab("Settings", in: app)
        }
        let row = app.buttons["ImmersiveAudioSettingsRow"].firstMatch
        if !row.waitForExistence(timeout: 10) { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let toggle = app.switches["immersive.enable"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertEqual(toggle.value as? String, "0", "Immersive Audio must be off until the reader turns it on")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        snap(pad ? "iPad-ImmersiveAudio-Settings" : "iPhone-ImmersiveAudio-Settings")
        // Profiles and credits live in More options.
        let more = app.buttons["soundscapes.moreOptions"].firstMatch
        if !more.waitForExistence(timeout: 5) { app.swipeUp() }
        more.tap()
        let rain = app.buttons["Rain"].firstMatch
        XCTAssertTrue(rain.waitForExistence(timeout: 5))
        rain.tap()
        let credits = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Credits and licences")).firstMatch
        if !credits.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(credits.waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Manual"].firstMatch.waitForExistence(timeout: 5))

        // In the reader: the atmosphere button appears and shows the choice.
        if pad {
            app.staticTexts["All Books"].firstMatch.tap()
            app.staticTexts["Moby-Dick"].firstMatch.tap()
        } else {
            tapTab("Home", in: app)
            app.buttons["Read"].firstMatch.tap()
        }
        let atmosphere = app.buttons["ImmersiveAtmosphereButton"].firstMatch
        XCTAssertTrue(atmosphere.waitForExistence(timeout: 20))
        atmosphere.tap()
        let nowPlaying = app.staticTexts["immersive.nowPlaying"].firstMatch
        XCTAssertTrue(nowPlaying.waitForExistence(timeout: 10))
        let started = NSPredicate(format: "label CONTAINS %@", "Rain")
        expectation(for: started, evaluatedWith: nowPlaying)
        waitForExpectations(timeout: 10)
        let lock = app.buttons["immersive.lock"].firstMatch
        XCTAssertTrue(lock.waitForExistence(timeout: 5))
        lock.tap()
        XCTAssertEqual(lock.value as? String, "Locked")
        XCTAssertTrue(app.buttons["immersive.automatic"].firstMatch.waitForExistence(timeout: 5))
        snap(pad ? "iPad-ImmersiveAudio-Reader" : "iPhone-ImmersiveAudio-Reader")
        lock.tap()
        XCTAssertEqual(lock.value as? String, "Unlocked")

        // The narrating voice has its own level beside music and ambience,
        // at full volume until the reader lowers it.
        let voice = app.sliders["Voice"].firstMatch
        if !voice.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(voice.waitForExistence(timeout: 5))
        voice.adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertNotEqual(voice.value as? String, "100 %")
    }

    func testSoundscapesSettings() throws {
        let app = launch(resetReadingState: true, immersive: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "This test runs on iPhone")
        tapTab("Settings", in: app)
        let row = app.buttons["ImmersiveAudioSettingsRow"].firstMatch
        if !row.waitForExistence(timeout: 10) { app.swipeUp() }
        XCTAssertTrue(row.label.contains("Soundscapes"))
        row.tap()
        app.switches["immersive.enable"].firstMatch.tap()
        // Choosing AI the first time explains it: the Simulator cannot run the
        // models and says so; a device that can offers the downloads.
        let ai = app.buttons["AI"].firstMatch
        XCTAssertTrue(ai.waitForExistence(timeout: 5))
        ai.tap()
        let unavailable = app.staticTexts["soundscapes.unavailable"].firstMatch
        let download = app.buttons["soundscapes.downloadMusic"].firstMatch
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5) || download.exists
                      || app.otherElements["soundscapes.unavailable"].firstMatch.exists)
        snap("iPhone-Soundscapes-AIIntro")
        app.buttons["soundscapes.notNow"].firstMatch.tap()
        let models = app.buttons["soundscapes.models"].firstMatch
        XCTAssertTrue(models.waitForExistence(timeout: 5))
        snap("iPhone-Soundscapes-Settings")
        models.tap()
        XCTAssertTrue(app.staticTexts["Powered by Stability AI"].firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Downloaded"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Sound packs")).firstMatch.waitForExistence(timeout: 5))
    }

    /// The whole AI path in the Simulator with the fixture generator (MLX cannot run
    /// there): prepare a book's pack from the reader, then a composed piece plays and can
    /// be kept as a favorite.
    func testSoundscapesPrepareAndPlayWithFixtureGenerator() throws {
        let app = launch(resetReadingState: true, immersive: true, extra: ["-NodusSoundscapeFixtureGenerator"])
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "This test runs on iPhone")
        tapTab("Settings", in: app)
        let row = app.buttons["ImmersiveAudioSettingsRow"].firstMatch
        if !row.waitForExistence(timeout: 10) { app.swipeUp() }
        row.tap()
        app.switches["immersive.enable"].firstMatch.tap()
        app.buttons["AI"].firstMatch.tap()
        let notNow = app.buttons["soundscapes.notNow"].firstMatch
        if notNow.waitForExistence(timeout: 5) { notNow.tap() }
        tapTab("Home", in: app)
        app.buttons["Read"].firstMatch.tap()
        let atmosphere = app.buttons["ImmersiveAtmosphereButton"].firstMatch
        XCTAssertTrue(atmosphere.waitForExistence(timeout: 20))
        atmosphere.tap()
        // The style list scrolls and picks (a long menu in the popover could not scroll).
        let style = app.buttons["soundscapes.style"].firstMatch
        XCTAssertTrue(style.waitForExistence(timeout: 10))
        style.tap()
        XCTAssertTrue(app.navigationBars["Book style"].waitForExistence(timeout: 5))
        app.swipeUp()
        let neutral = app.buttons["Neutral"].firstMatch
        XCTAssertTrue(neutral.waitForExistence(timeout: 5))
        neutral.tap()
        XCTAssertFalse(app.navigationBars["Book style"].waitForExistence(timeout: 2))
        XCTAssertEqual(style.value as? String, "Neutral")
        // A chosen ambience with nothing composed yet is composed first and then plays.
        app.buttons["immersive.chooseAmbience"].firstMatch.tap()
        let fireplace = app.buttons["Fireplace"].firstMatch
        XCTAssertTrue(fireplace.waitForExistence(timeout: 5))
        fireplace.tap()
        let nowPlaying = app.staticTexts["immersive.nowPlaying"].firstMatch
        XCTAssertTrue(nowPlaying.waitForExistence(timeout: 5))
        XCTAssertTrue((nowPlaying.label).contains("Fireplace"))
        XCTAssertTrue(app.buttons["soundscapes.favorite"].firstMatch.waitForExistence(timeout: 60),
                      "The chosen ambience should be composed and play")
        snap("iPhone-Soundscapes-ChosenAmbience")
        let prepare = app.buttons["soundscapes.prepare"].firstMatch
        XCTAssertTrue(prepare.waitForExistence(timeout: 10))
        prepare.tap()
        let preparing = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Preparing soundscapes")).firstMatch
        XCTAssertTrue(preparing.waitForExistence(timeout: 20))
        snap("iPhone-Soundscapes-Preparing")
        let favorite = app.buttons["soundscapes.favorite"].firstMatch
        XCTAssertTrue(favorite.waitForExistence(timeout: 180), "A composed piece should play once the pack is ready")
        favorite.tap()
        // The heart follows the piece playing (music first); a new piece may start meanwhile.
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'soundscapes.favorite' AND value == 'Favorite'"))
            .firstMatch.waitForExistence(timeout: 3))
        snap("iPhone-Soundscapes-Reader")
    }

    /// Pressing play with AI soundscapes offers to compose the session's music first:
    /// progress shows, and the voice starts when the pieces are ready.
    func testSoundscapesSessionOfferComposesThenStartsTheVoice() throws {
        let app = launch(resetReadingState: true, immersive: true, extra: ["-NodusSoundscapeFixtureGenerator"])
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "This test runs on iPhone")
        tapTab("Settings", in: app)
        let row = app.buttons["ImmersiveAudioSettingsRow"].firstMatch
        if !row.waitForExistence(timeout: 10) { app.swipeUp() }
        row.tap()
        app.switches["immersive.enable"].firstMatch.tap()
        app.buttons["AI"].firstMatch.tap()
        let notNow = app.buttons["soundscapes.notNow"].firstMatch
        if notNow.waitForExistence(timeout: 5) { notNow.tap() }
        tapTab("Home", in: app)
        app.buttons["Read"].firstMatch.tap()
        let play = app.buttons["Play narration"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 20))
        play.tap()
        let compose = app.buttons["soundscapes.session.compose3"].firstMatch
        XCTAssertTrue(compose.waitForExistence(timeout: 10), "Play should offer the session's music")
        XCTAssertTrue(app.buttons["soundscapes.session.compose1"].exists && app.buttons["soundscapes.session.compose6"].exists)
        snap("iPhone-Soundscapes-SessionOffer")
        compose.tap()
        XCTAssertTrue(app.buttons["Pause narration"].firstMatch.waitForExistence(timeout: 60),
                      "The voice should start once the session's pieces are composed")
        // The sheet closes (its dismissal animation may still be running).
        XCTAssertTrue(compose.waitForNonExistence(timeout: 5))
    }

    /// Listening from Home asks too; "Don't ask for this book" stops it for that book,
    /// and the atmosphere panel turns it back on.
    func testSoundscapesSessionOfferFromHomeAndPerBookChoice() throws {
        let app = launch(resetReadingState: true, immersive: true, extra: ["-NodusSoundscapeFixtureGenerator"])
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "This test runs on iPhone")
        tapTab("Settings", in: app)
        let row = app.buttons["ImmersiveAudioSettingsRow"].firstMatch
        if !row.waitForExistence(timeout: 10) { app.swipeUp() }
        row.tap()
        app.switches["immersive.enable"].firstMatch.tap()
        app.buttons["AI"].firstMatch.tap()
        let notNow = app.buttons["soundscapes.notNow"].firstMatch
        if notNow.waitForExistence(timeout: 5) { notNow.tap() }
        tapTab("Home", in: app)
        app.buttons["Listen"].firstMatch.tap()
        let one = app.buttons["soundscapes.session.compose1"].firstMatch
        XCTAssertTrue(one.waitForExistence(timeout: 10), "Listen from Home should offer the session's music")
        let dontAskBook = app.switches["soundscapes.session.dontAskBook"].firstMatch
        XCTAssertTrue(dontAskBook.exists)
        dontAskBook.tap()
        XCTAssertEqual(dontAskBook.value as? String, "1")
        one.tap()
        XCTAssertTrue(app.buttons["Pause narration"].firstMatch.waitForExistence(timeout: 60),
                      "The voice should start after the piece is composed")
    }

    func testImmersiveAudioManualWithoutAppleIntelligence() throws {
        let app = launch(resetReadingState: true, immersive: true, extra: ["-NodusImmersiveForceNoAppleIntelligence"])
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "This test runs on iPhone")
        tapTab("Settings", in: app)
        let row = app.buttons["ImmersiveAudioSettingsRow"].firstMatch
        if !row.waitForExistence(timeout: 10) { app.swipeUp() }
        row.tap()
        app.switches["immersive.enable"].firstMatch.tap()
        // Automatic is not offered; manual and study are, with an explanation.
        XCTAssertFalse(app.buttons["Automatic"].firstMatch.exists)
        XCTAssertTrue(app.buttons["Study"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Manual"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Apple Intelligence")).firstMatch.exists)
    }

    private func launch(resetReadingState: Bool = false, longContents: Bool = false, immersive: Bool = false,
                        extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        // The tests read English labels; the app follows the device language
        // (Spanish or English), so pin it to English whatever the simulator uses.
        app.launchArguments = ["-NodusSampleLibrary", "-NodusSkipVoiceSetup", "-NodusSilentAudioTests", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        // Word timing from speech recognition may first download the system's
        // speech model; the tests use the estimate unless asked to check that
        // narration still starts with it on (TEST_RUNNER_NODUS_PRECISE_TIMING=1).
        if ProcessInfo.processInfo.environment["NODUS_PRECISE_TIMING"] != "1" {
            app.launchArguments += ["-nodus.narration.preciseWordTiming", "NO"]
        }
        if resetReadingState {
            app.launchArguments.append("-NodusResetReadingState")
        }
        if longContents { app.launchArguments.append("-NodusLongContentsSample") }
        // Every test starts with Soundscapes off: the simulator keeps preferences between tests.
        app.launchArguments.append("-NodusResetImmersive")
        if immersive { app.launchArguments.append("-NodusImmersiveTestPack") }
        app.launchArguments += extra
        app.launch()
        return app
    }

    private func tapTab(_ name: String, in app: XCUIApplication) {
        let tab = app.tabBars.buttons[name]
        if tab.waitForExistence(timeout: 3) {
            tab.tap()
            return
        }
        let button = app.buttons[name]
        if button.waitForExistence(timeout: 3) {
            button.tap()
            return
        }
        XCTFail("Tab \(name) was not found")
    }

    private func snap(_ name: String) {
        if ProcessInfo.processInfo.environment["NODUS_EXTERNAL_CAPTURE"] == "1" {
            // XCUIScreen.main always captures Duo's outer screen, even when the inner screen is active.
            // The host captures the explicitly selected native display and acknowledges this frame.
            let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let token = UUID().uuidString
            let data = try! JSONEncoder().encode(["name": name, "token": token])
            try! data.write(to: root.appendingPathComponent("nodus-capture-request.json"), options: .atomic)
            let deadline = Date().addingTimeInterval(40)
            while Date() < deadline {
                if (try? String(contentsOf: root.appendingPathComponent("nodus-capture-ack.txt"), encoding: .utf8)) == token { return }
                Thread.sleep(forTimeInterval: 0.05)
            }
            XCTFail("Host did not acknowledge native-display screenshot")
            return
        }
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testPDFContentsSearchAndReturnToPausedNarration() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "iPhone PDF navigation")
        let pdf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@",
                                                    "Experiments in Plant Hybridization")).firstMatch
        XCTAssertTrue(pdf.waitForExistence(timeout: 10))
        pdf.tap()
        let contents = app.buttons["Contents, bookmarks and notes"]
        XCTAssertTrue(contents.waitForExistence(timeout: 20))
        contents.tap()
        let field = app.textFields["Search chapters"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "PDF uses the same searchable contents as EPUB")
        field.tap()
        field.typeText("no such chapter")
        XCTAssertTrue(app.staticTexts["No matching chapters"].waitForExistence(timeout: 5))
        app.buttons["Clear search"].firstMatch.tap()
        field.typeText("3")
        let third = app.buttons.containing(.staticText, identifier: "ContentsNumber-3").firstMatch
        XCTAssertTrue(third.waitForExistence(timeout: 5))
        snap("PDF-Contents-Search")
        third.tap()
        let progress = app.staticTexts.matching(NSPredicate(format:
            "label BEGINSWITH 'Page ' AND label CONTAINS ' of '")).firstMatch
        let pageThree = expectation(for: NSPredicate(format: "label BEGINSWITH 'Page 3 of'"), evaluatedWith: progress)
        wait(for: [pageThree], timeout: 15)
        XCTAssertTrue(app.buttons["Play narration"].exists, "Contents preserves the paused state, as EPUB does")

        // Start at the selected page, pause, then browse without seeking audio.
        app.buttons["Play narration"].tap()
        let pause = app.buttons["Pause narration"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 45))
        pause.tap()
        openAppearance(in: app)
        let follow = app.switches["AutoScrollNarrationToggle"].firstMatch
        XCTAssertTrue(follow.waitForExistence(timeout: 5))
        if !follow.isHittable { app.scrollViews.containing(.switch, identifier: "AutoScrollNarrationToggle").firstMatch.swipeUp() }
        if follow.value as? String == "1" { follow.tap() }
        dismissPopover(in: app)
        let bar = app.otherElements["PDFReflowScrollbar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).press(forDuration: 0.1,
            thenDragTo: bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        let browsed = expectation(for: NSPredicate(format: "NOT (label BEGINSWITH 'Page 3 of')"), evaluatedWith: progress)
        wait(for: [browsed], timeout: 10)
        let returnButton = app.buttons["ReturnToNarration"].firstMatch
        XCTAssertTrue(returnButton.isEnabled)
        let moon = app.buttons["Sleep timer"].firstMatch
        XCTAssertLessThanOrEqual(abs(moon.frame.midX - returnButton.frame.midX), 46)
        returnButton.tap()
        let returned = expectation(for: NSPredicate(format: "label BEGINSWITH 'Page 3 of'"), evaluatedWith: progress)
        wait(for: [returned], timeout: 10)
        XCTAssertTrue(app.buttons["Play narration"].exists, "Returning must not resume paused audio")
        snap("PDF-Return-To-Narration")
        openAppearance(in: app)
        XCTAssertEqual(follow.value as? String, "0", "Returning must not change the automatic-follow preference")
        follow.tap() // restore the shared default
        dismissPopover(in: app)
    }

    func testHomeFormatShelvesAndAppThemeDefault() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        try XCTSkipIf(app.windows.firstMatch.frame.width >= 700, "iPhone home and settings navigation")
        let epubs = app.buttons["HomeShelfSeeAll-epub"].firstMatch
        XCTAssertTrue(epubs.waitForExistence(timeout: 10))
        epubs.tap()
        XCTAssertTrue(app.navigationBars["EPUB"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@",
                                                       "Experiments in Plant Hybridization")).firstMatch.exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tapTab("Settings", in: app)
        let appTheme = app.buttons["App"].firstMatch
        let readerTheme = app.buttons["Reader"].firstMatch
        XCTAssertTrue(appTheme.waitForExistence(timeout: 10))
        XCTAssertTrue(appTheme.isSelected)
        readerTheme.tap()
        XCTAssertTrue(readerTheme.isSelected)
        tapTab("Home", in: app)
        tapTab("Settings", in: app)
        XCTAssertTrue(appTheme.isSelected, "Returning to Settings starts on the app theme again")
    }

    func testPDFSearchAndReflowScrollbar() throws {
        let app = launch(resetReadingState: true)
        XCTAssertTrue(app.staticTexts["Moby-Dick"].firstMatch.waitForExistence(timeout: 60))
        let width = app.windows.firstMatch.frame.width
        try XCTSkipIf(width >= 700, "This test runs on iPhone")

        let pdf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@",
                                                    "Experiments in Plant Hybridization")).firstMatch
        XCTAssertTrue(pdf.waitForExistence(timeout: 10))
        pdf.tap()

        // Search in the original PDF. The sample has a readable text layer, but
        // the app deliberately uses the same reflow page text for both modes.
        app.buttons["Search in book"].tap()
        let field = app.textFields["ReaderSearchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("experiments")
        let counter = app.staticTexts["ReaderSearchCounter"]
        let found = expectation(for: NSPredicate(format: "label CONTAINS %@", " of "),
                                evaluatedWith: counter)
        wait(for: [found], timeout: 60)
        XCTAssertTrue(counter.label.contains(" of "))
        app.buttons["Done"].tap()

        // Search in Intelligent Reading.
        let intelligent = app.segmentedControls.buttons["Intelligent Reading"].firstMatch
        XCTAssertTrue(intelligent.waitForExistence(timeout: 15))
        intelligent.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Page 1'")).firstMatch
            .waitForExistence(timeout: 60))

        app.buttons["Search in book"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("experiments")
        let foundAgain = expectation(for: NSPredicate(format: "label CONTAINS %@", " of "),
                                    evaluatedWith: counter)
        wait(for: [foundAgain], timeout: 60)
        app.buttons["Done"].tap()

        // Drag the custom page scrollbar to the end and verify the page moved.
        let bar = app.otherElements["PDFReflowScrollbar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        let start = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let end = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        start.press(forDuration: 0.1, thenDragTo: end)
        let pageLabel = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Page ' AND label CONTAINS ' of '")
        ).firstMatch
        XCTAssertTrue(pageLabel.waitForExistence(timeout: 5))
        XCTAssertFalse(pageLabel.label.hasPrefix("Page 1 of"),
                       "The scrollbar did not move the reflow")
    }
}
