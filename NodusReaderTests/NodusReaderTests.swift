// SPDX-License-Identifier: AGPL-3.0-only
import AVFoundation
import CoreText
import KokoroTTS
import PDFKit
import DesignSystem
import Foundation
import SwiftData
import PhononTTS
import SwiftUI
import Testing
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
@testable import Nodus_Reader

// MARK: - Fixtures

@MainActor
private struct Fixture {
    let container: ModelContainer
    let fileStore: FileStore
    let service: LibraryService
    let root: URL

    init() throws {
        container = try Persistence.makeContainer(inMemory: true)
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("NodusReaderTests-\(UUID().uuidString)", isDirectory: true)
        fileStore = FileStore(root: root)
        service = LibraryService(context: container.mainContext, fileStore: fileStore)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }
}

@MainActor
private func sampleSpec(asPDF: Bool = false) -> SampleLibrary.Spec {
    SampleLibrary.Spec(
        title: "The Test Book",
        author: "Ada Lovelace",
        language: "en",
        description: "A deterministic fixture for Nodus Reader tests.",
        asPDF: asPDF,
        chapters: [
            SampleLibrary.Chapter(title: "First Chapter", paragraphs: [
                "This is the first paragraph of the test document.",
                "A second paragraph follows with a semicolon; and a full stop."
            ]),
            SampleLibrary.Chapter(title: "Second Chapter", paragraphs: [
                "The second chapter contains one more sentence."
            ])
        ]
    )
}

// MARK: - Shared PDF contents

@Test @MainActor
func pdfContentsResolveDestinationsActionsAndNestedHeadings() throws {
    let url = try SampleLibrary.makePDF(sampleSpec(asPDF: true))
    defer { try? FileManager.default.removeItem(at: url) }
    let document = try #require(PDFDocument(url: url))
    let root = PDFOutline()
    let first = PDFOutline()
    first.label = "Opening"
    first.destination = PDFDestination(page: try #require(document.page(at: 0)), at: .zero)
    root.insertChild(first, at: 0)
    let heading = PDFOutline()
    heading.label = "Heading without a destination"
    let last = PDFOutline()
    last.label = "Nested chapter"
    last.action = PDFActionGoTo(destination: PDFDestination(page: try #require(document.page(at: 2)), at: .zero))
    heading.insertChild(last, at: 0)
    root.insertChild(heading, at: 1)
    document.outlineRoot = root
    let entries = PDFContents.entries(in: document)
    #expect(entries.map(\.title) == ["Opening", "Nested chapter"])
    #expect(entries.map(\.chapterIndex) == [0, 2])
    #expect(entries.map(\.id) == [0, 1])
    #expect(PDFContents.entries(in: document) == entries, "Repeated reads retain stable row identities")
}

@Test @MainActor
func pdfContentsWithoutAnOutlineKeepEveryPageNavigable() throws {
    let url = try SampleLibrary.makePDF(sampleSpec(asPDF: true))
    defer { try? FileManager.default.removeItem(at: url) }
    let document = try #require(PDFDocument(url: url))
    let entries = PDFContents.entries(in: document)
    #expect(entries.count == document.pageCount)
    #expect(entries.map(\.chapterIndex) == Array(0..<document.pageCount))
}

// MARK: - EPUB and import

// MARK: - Clean macOS library and test isolation

@Test
func developmentLibrariesHaveSeparateFilesAndDefaults() {
    #expect(LibraryStorageScope.isIsolated(arguments: ["app", "-NodusSampleLibrary"], environment: [:]))
    #expect(LibraryStorageScope.isIsolated(arguments: ["app", "-NodusLongContentsSample"], environment: [:]))
    #expect(LibraryStorageScope.isIsolated(arguments: ["app"], environment: ["XCTestBundlePath": "tests"]))
    #expect(!LibraryStorageScope.isIsolated(arguments: ["app"], environment: [:]))
    #expect(LibraryStorageScope.isIsolated, "The XCTest host must not open the personal library")
    #expect(Persistence.configuration().url.deletingLastPathComponent() == LibraryStorageScope.fileRoot(isolated: true))
    #expect(LibraryStorageScope.fileRoot(isolated: true) != LibraryStorageScope.fileRoot(isolated: false))
    #expect(LibraryStorageScope.fileRoot(isolated: false).lastPathComponent == "NodusReader")
}

@Test @MainActor
func legacySampleCleanupPreservesPersonalImportsAndBacksUpNotes() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    await SampleLibrary.seedIfNeeded(library: fixture.service)
    let samples = fixture.service.allBooks()
    #expect(samples.count == 12)
    for book in samples {
        #expect(LegacySampleLibraryCleanup.isLegacySample(at: fixture.fileStore.documentURL(for: book)),
                "Every shipped development fixture must be recognized by content")
    }
    let sample = try #require(samples.first { $0.title == "Moby-Dick" })
    let note = Annotation(book: sample, chapterIndex: 0, startOffset: 0, endOffset: 5,
                          quote: "Call me", note: "Keep this note in the backup")
    fixture.container.mainContext.insert(note)
    fixture.service.save()
    // The same title is not sufficient: this is a separate personal edition.
    var spec = sampleSpec()
    spec.title = "Moby-Dick"
    let url = try SampleLibrary.makeEPUB(spec)
    defer { try? FileManager.default.removeItem(at: url) }
    let result = await fixture.service.importFiles([url], into: nil) { _ in }
    let personal = try #require(result.imported.first)
    #expect(!LegacySampleLibraryCleanup.isLegacySample(at: fixture.fileStore.documentURL(for: personal)))
    let novels = try #require(fixture.service.allCollections().first { $0.name == "Novels" })
    fixture.service.add(personal, to: novels)
    let custom = try #require(fixture.service.createCollection(name: "My research"))
    let removed = try LegacySampleLibraryCleanup.run(library: fixture.service)
    #expect(removed == 12)
    #expect(fixture.service.allBooks().map(\.id) == [personal.id])
    #expect(FileManager.default.fileExists(atPath: fixture.fileStore.documentURL(for: personal).path))
    #expect(Set(fixture.service.allCollections().map(\.name)) == ["Literature", "Novels", custom.name])
    let backups = try FileManager.default.contentsOfDirectory(
        at: fixture.root.appendingPathComponent("LegacySamplesBackup"), includingPropertiesForKeys: nil)
    #expect(backups.count == 1)
    let data = try Data(contentsOf: backups[0].appendingPathComponent("manifest.json"))
    #expect(String(decoding: data, as: UTF8.self).contains("Keep this note in the backup"))
    #expect(FileManager.default.fileExists(atPath: backups[0].appendingPathComponent(sample.id.uuidString)
        .appendingPathComponent(sample.fileName).path))
    #expect(try LegacySampleLibraryCleanup.run(library: fixture.service) == 0)
}

@Test @MainActor
func legacyCleanupLeavesLibraryUntouchedWhenBackupFails() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let spec = try #require(SampleLibrary.sampleSpecs().first { !$0.asPDF })
    let url = try SampleLibrary.makeEPUB(spec)
    defer { try? FileManager.default.removeItem(at: url) }
    let result = await fixture.service.importFiles([url], into: nil) { _ in }
    let book = try #require(result.imported.first)
    try Data("A file blocks the backup directory".utf8)
        .write(to: fixture.root.appendingPathComponent("LegacySamplesBackup"))
    #expect(throws: (any Error).self) { try LegacySampleLibraryCleanup.run(library: fixture.service) }
    #expect(fixture.service.allBooks().map(\.id) == [book.id])
    #expect(FileManager.default.fileExists(atPath: fixture.fileStore.documentURL(for: book).path))
}

// MARK: - Reader feedback regressions

#if canImport(UIKit)
@MainActor @Observable
private final class PDFReflowScrollTestState {
    var page = 0
    var jump: Int?
    var target: ReaderNavigationTarget?
}

@Test @MainActor
func pdfReflowKeepsTheFollowedLineAcrossLayoutUpdates() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let suite = "nodus.tests.pdf-scroll.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = ReaderPreferences(defaults: defaults)
    let voices = VoiceCatalog(defaults: defaults)
    let playback = PlaybackController(library: fixture.service, voices: voices,
                                      models: ModelManager(voices: voices, defaults: defaults, discoverSystemVoices: false), defaults: defaults)
    let book = Book(title: "Reflow scrolling", author: "Test", format: .pdf,
                    fileName: "test.pdf", relativePath: "test.pdf", fileSize: 0, contentHash: "scroll-test")
    fixture.container.mainContext.insert(book)
    // Long pages with several independently sized text blocks reproduce the
    // lazy reflow layout. Page IDs are deliberately sparse, as in scanned PDFs.
    let pages = [0, 2, 5].map { page in
        PDFReflowPage(pageIndex: page, width: 600, height: 800,
                      blocks: (0..<4).map { block in
            PDFReflowBlock(id: UUID(), kind: .body,
                           text: (0..<20).map { "Page \(page), block \(block), line \($0)." }.joined(separator: "\n"),
                           rect: CGRect(x: 0, y: 0, width: 1, height: 1), pageIndex: page,
                           isHeaderFooter: false, usedOCR: false)
        }, regions: [])
    }
    try PDFReflowStore(fileStore: fixture.fileStore).save(
        PDFReflowDocument(contentHash: book.contentHash, pageCount: 6, totalPageCount: 6,
                          pages: pages, usedOCR: false, generatedAt: Date()), bookID: book.id)
    let state = PDFReflowScrollTestState()
    let reader = PDFReflowView(
        book: book, url: fixture.fileStore.documentURL(for: book), theme: .resolve(.light, colorScheme: .light),
        pdfPageIndex: Binding(get: { state.page }, set: { state.page = $0 }),
        jumpToPage: Binding(get: { state.jump }, set: { state.jump = $0 }),
        narrationReturnTarget: Binding(get: { state.target }, set: { state.target = $0 }),
        showSourceSheet: .constant(false), sourceAvailable: .constant(false))
        .frame(width: 360, height: 640)
        .environment(fixture.service).environment(preferences).environment(playback)
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let previous = scene.windows.first { $0.isKeyWindow }
    let window = UIWindow(windowScene: scene)
    let host = UIHostingController(rootView: reader)
    window.rootViewController = host
    window.makeKeyAndVisible()
    defer { window.isHidden = true; previous?.makeKey() }

    func descendants<T: UIView>(_ view: UIView, of type: T.Type) -> [T] {
        (view as? T).map { [$0] } ?? view.subviews.flatMap { descendants($0, of: type) }
    }
    // Wait for the cached reflow and SwiftUI's first lazy layout.
    for _ in 0..<100 {
        host.view.layoutIfNeeded()
        if !descendants(host.view, of: ReaderSelectableTextView.self).isEmpty { break }
        try await Task.sleep(for: .milliseconds(20))
    }
    let scroll = try #require(descendants(host.view, of: UIScrollView.self).first)
    let text = pages[0].canonicalLayout.text as NSString
    for line in [15, 17, 19] {
        let range = text.range(of: "Page 0, block 0, line \(line).")
        state.target = ReaderNavigationTarget(chapterIndex: 0, characterOffset: range.location)
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(20))
            if state.target == nil { break }
        }
        #expect(state.target == nil)
        let followedOffset = scroll.contentOffset.y
        #expect(followedOffset > 100, "Following must move inside the page")
        // Resizing lazy text blocks used to reassert the page's top anchor,
        // competing with the same native follow used by narration.
        preferences.lineHeight += 0.01
        for _ in 0..<15 {
            try await Task.sleep(for: .milliseconds(20))
            #expect(scroll.contentOffset.y >= followedOffset - 40,
                    "Updating the reflow must not snap the followed line back to the page top")
        }
        #expect(state.page == 0)
    }
    // Explicit jumps still use original page IDs and skip blank pages.
    state.jump = 1
    try await Task.sleep(for: .milliseconds(400))
    #expect(state.jump == nil)
    #expect(state.page == 2)
    #expect(scroll.contentOffset.y > 1_000)
    scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height), animated: false)
    try await Task.sleep(for: .milliseconds(200))
    #expect(state.page == 5, "The end of the reflow must report the final original page")
}

@Test @MainActor
func narrationScrollFollowsTheActualLineAndRespectsSelection() throws {
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let previous = scene.windows.first { $0.isKeyWindow }
    let window = UIWindow(windowScene: scene)
    let root = UIViewController()
    window.rootViewController = root
    window.makeKeyAndVisible()
    defer { window.isHidden = true; previous?.makeKey() }
    let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 360, height: 640))
    root.view.addSubview(scroll)
    let source = String(repeating: "A line of narration to follow comfortably.\n", count: 120) + "Target word."
    let text = NSAttributedString(string: source, attributes: [.font: UIFont.systemFont(ofSize: 18)])
    let view = ReaderSelectableTextView(mapping: .block(base: 0, length: text.length))
    view.setText(text)
    let height = view.fittingHeight(width: 360)
    view.frame = CGRect(x: 0, y: 0, width: 360, height: height)
    scroll.addSubview(view)
    scroll.contentSize = view.bounds.size
    root.view.layoutIfNeeded()
    view.layoutIfNeeded()
    let range = (source as NSString).range(of: "Target")
    view.textView.selectedRange = NSRange(location: 0, length: 4)
    let selectedOffset = scroll.contentOffset
    _ = view.followNarration(range, motion: .instant)
    #expect(scroll.contentOffset == selectedOffset, "Following must not move the viewport while text is selected")
    view.textView.selectedRange = NSRange(location: 0, length: 0)
    // Leave room below the final line, as the reader does while auto-scrolling.
    scroll.contentSize.height += 400
    _ = view.followNarration(range, motion: .instant)
    #expect(scroll.contentOffset.y > 640)
    let glyph = view.textView.layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
    let line = view.textView.layoutManager.lineFragmentRect(forGlyphAt: glyph.location, effectiveRange: nil)
    let displayed = view.textView.convert(line, to: scroll)
    let insets = scroll.adjustedContentInset
    let visibleHeight = scroll.bounds.height - insets.top - insets.bottom
    let relativeY = displayed.midY - scroll.contentOffset.y - insets.top
    #expect(relativeY >= visibleHeight * 0.22 && relativeY <= visibleHeight * 0.55)
}
#else
@MainActor private final class NarrationScrollTestDocument: NSView {
    override var isFlipped: Bool { true }
}

@Test @MainActor
func narrationScrollFollowsTheActualLineOnMac() async throws {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 640),
                          styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 360, height: 640))
    window.contentView = scroll
    let document = NarrationScrollTestDocument(frame: .zero)
    scroll.documentView = document
    let source = String(repeating: "A line of narration to follow comfortably.\n", count: 120) + "Target word."
    let view = ReaderMacSelectableView(frame: .zero)
    view.textView.textStorage?.setAttributedString(NSAttributedString(string: source, attributes: [.font: NSFont.systemFont(ofSize: 18)]))
    let height = view.fittingHeight(width: 360)
    document.frame = NSRect(x: 0, y: 0, width: 360, height: height + 400)
    view.frame = NSRect(x: 0, y: 0, width: 360, height: height)
    document.addSubview(view)
    window.orderFront(nil)
    view.needsLayout = true
    view.layoutSubtreeIfNeeded()
    let range = (source as NSString).range(of: "Target")
    view.textView.setSelectedRange(NSRange(location: 0, length: 0))
    // The concurrent Simulator UI suite can briefly hold a synthesized mouse
    // button. Production correctly suspends following while a button is held.
    for _ in 0..<40 where NSEvent.pressedMouseButtons != 0 {
        try await Task.sleep(for: .milliseconds(50))
    }
    #expect(NSEvent.pressedMouseButtons == 0)
    _ = view.followNarration(range, motion: .instant)
    #expect(scroll.contentView.documentVisibleRect.minY > 640)
    let layout = try #require(view.textView.layoutManager)
    let glyph = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
    let line = layout.lineFragmentRect(forGlyphAt: glyph.location, effectiveRange: nil)
        .offsetBy(dx: view.textView.textContainerOrigin.x, dy: view.textView.textContainerOrigin.y)
    let displayed = view.textView.convert(line, to: document)
    let visible = scroll.contentView.documentVisibleRect
    // AppKit may align a clip-view scroll to a text line. The product
    // contract is the comfortable reading band, not sub-line pixel accuracy.
    let relativeY = displayed.midY - visible.minY
    #expect(relativeY >= visible.height * 0.22 && relativeY <= visible.height * 0.55)
}
#endif

@Test
func narrationSkipsDecorativeRulesAndKeepsOriginalUTF16Offsets() {
    let text = "Antes: café y música.\n________________\nDespués: 72 puntos.\n* * *\nFinal."
    let ns = text as NSString
    let ranges = SentenceTokenizer.ranges(from: text)
    #expect(ranges.map { ns.substring(with: $0) } == ["Antes: café y música.", "Después: 72 puntos.", "Final."])
    #expect(ranges[1].location == ns.range(of: "Después").location)
    #expect(SentenceTokenizer.sentences(from: "___\n---\n* * *\n…").isEmpty)
    // A rule is a boundary even without sentence-ending punctuation.
    #expect(SentenceTokenizer.sentences(from: "Before\n_____\nAfter") == ["Before", "After"])
    #expect(SentenceTokenizer.sentences(from: "Keep snake_case and 00:00:00.").count == 1)
}

@Test @MainActor
func narrationHighlightLayersAreDisjointAndNeverUnderlined() {
    let theme = ReaderTheme.resolve(.dark, colorScheme: .dark)
    let sentence = NSRange(location: 10, length: 30)
    let word = NSRange(location: 18, length: 6)
    let combined = ReaderPageHighlights.narration(sentence: sentence, word: word, style: .sentenceAndWord, theme: theme)
    #expect(combined.map(\.range) == [NSRange(location: 10, length: 8), NSRange(location: 24, length: 16), word])
    for (index, span) in combined.enumerated() {
        #expect(span.underline == nil && span.underlineWidth == 0)
        for other in combined.dropFirst(index + 1) { #expect(NSIntersectionRange(span.range, other.range).length == 0) }
    }
    #expect(ReaderPageHighlights.narration(sentence: sentence, word: word, style: .sentence, theme: theme).map(\.range) == [sentence])
    #expect(ReaderPageHighlights.narration(sentence: sentence, word: word, style: .word, theme: theme).map(\.range) == [word])
    #expect(ReaderPageHighlights.narration(sentence: sentence, word: nil, style: .sentenceAndWord, theme: theme).map(\.range) == [sentence])
}

@Test @MainActor
func narrationPreferencesPersistAndDecodeOlderBooks() throws {
    let suite = "nodus.tests.narration.preferences.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let first = ReaderPreferences(defaults: defaults)
    first.narrationHighlight = .sentence
    first.autoScrollNarration = false
    let restored = ReaderPreferences(defaults: defaults)
    #expect(restored.typography.narrationHighlight == .sentence)
    #expect(!restored.typography.autoScrollNarration)
    let legacy = try JSONDecoder().decode(ReaderTypography.self, from: Data(#"{"fontScale":1.2}"#.utf8))
    #expect(legacy.narrationHighlight == .sentenceAndWord && legacy.autoScrollNarration)
    let encoded = try JSONEncoder().encode(restored.typography)
    #expect(try JSONDecoder().decode(ReaderTypography.self, from: encoded) == restored.typography)
    let snapshot = SyncedPreferences(theme: ThemeManager(defaults: defaults), reading: restored)
    #expect(snapshot.narrationHighlight == "sentence" && snapshot.autoScrollNarration == false)
}

@Test @MainActor
func exactNarrationCursorSurvivesPageSavesCloseAndControllerRecreation() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let suite = "nodus.tests.resume.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let voices = VoiceCatalog(defaults: defaults)
    let models = ModelManager(voices: voices, defaults: defaults, discoverSystemVoices: false)
    let voice = VoiceCatalog.Voice(id: "phonon:Harper", name: "Harper", language: "en-US", languageName: "English", quality: 3, engineRaw: "phonon")
    voices.setNeuralVoices([voice])
    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }
    let book = try #require(await fixture.service.importFiles([url]) { _ in }.imported.first)
    let chapters = try await BookTextLoader.loadChapters(for: book, fileStore: fixture.fileStore)
    let range = try #require(SentenceTokenizer.ranges(from: chapters[1].text).first)
    let cursor = NarrationPosition(chapterIndex: 1, sentenceOffset: range.location,
                                   characterOffset: range.location + 10,
                                   sentenceText: (chapters[1].text as NSString).substring(with: range),
                                   audioTime: 1.375, voiceID: voice.id)
    book.locator = ReadingLocator(chapterIndex: 1, narrationPosition: cursor)
    // A visual page save must not erase the independent audio marker.
    fixture.service.updateProgress(book, locator: ReadingLocator(chapterIndex: 0, pageIndex: 0), progress: 0.1)
    #expect(book.locator.narrationPosition == cursor)
    let playback = PlaybackController(library: fixture.service, voices: voices, models: models, defaults: defaults)
    // Read mode restores the cursor without scheduling or emitting any audio.
    await playback.start(book: book, mode: .read)
    #expect(playback.chapterIndex == 1)
    #expect(playback.currentChapterOffset == cursor.characterOffset)
    playback.pause()
    playback.stopAndClose()
    #expect(book.locator.narrationPosition == cursor)
    let recreated = PlaybackController(library: fixture.service, voices: voices, models: models, defaults: defaults)
    await recreated.start(book: book, mode: .read)
    #expect(recreated.currentChapterOffset == cursor.characterOffset)
    recreated.stopAndClose()
    #expect(book.locator.narrationPosition?.audioTime == 1.375)
    let legacy = try JSONDecoder().decode(ReadingLocator.self, from: Data(#"{"chapterIndex":1,"scrollFraction":0.4}"#.utf8))
    #expect(legacy.narrationPosition == nil)
}

@Test @MainActor
func eachBookResolvesItsSavedVoiceAcrossGlobalModelChanges() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let suite = "nodus.tests.book.voices.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let catalog = VoiceCatalog(defaults: defaults)
    let english = VoiceCatalog.Voice(id: "phonon:Harper", name: "Harper", language: "en-US", languageName: "English", quality: 3, engineRaw: "phonon", modelID: "phonon-31m-en")
    let spanish = VoiceCatalog.Voice(id: "phonon-40m-es:Alba", name: "Alba", language: "es-ES", languageName: "Spanish", quality: 3, engineRaw: "phonon", modelID: "phonon-40m-es")
    let otherAlba = VoiceCatalog.Voice(id: "phonon-40m-multilingual:Alba", name: "Alba", language: "es-ES", languageName: "Spanish", quality: 3, engineRaw: "phonon", modelID: "phonon-40m-multilingual")
    let installed = [english, spanish, otherAlba]
    let first = Book(title: "English book", author: "", format: .epub,
                     fileName: "english.epub", relativePath: "english.epub", fileSize: 0, contentHash: "english")
    let second = Book(title: "Spanish book", author: "", format: .epub,
                      fileName: "spanish.epub", relativePath: "spanish.epub", fileSize: 0, contentHash: "spanish")
    fixture.container.mainContext.insert(first)
    fixture.container.mainContext.insert(second)
    fixture.service.setPreferredVoice(first, voiceID: english.id)
    fixture.service.setPreferredVoice(second, voiceID: otherAlba.id)
    catalog.setNeuralVoices([spanish], installed: installed)
    #expect(catalog.narrationVoice(preferredID: first.preferredVoiceID, language: "en") == english)
    #expect(catalog.narrationVoice(preferredID: second.preferredVoiceID, language: "es") == otherAlba)
    let reopened = VoiceCatalog(defaults: defaults)
    reopened.setNeuralVoices([english], installed: installed)
    #expect(reopened.narrationVoice(preferredID: second.preferredVoiceID, language: "es") == otherAlba)
    #expect(reopened.voice(withID: "phonon:Alba") == spanish)
    // Uninstalling a model permits a temporary fallback without erasing it.
    reopened.setNeuralVoices([english], installed: [english])
    #expect(reopened.narrationVoice(preferredID: second.preferredVoiceID, language: "es") == nil) // Never switch a Spanish book to English silently.
    #expect(second.preferredVoiceID == otherAlba.id)
}

@Test @MainActor
func narrationSpeedSurvivesControllerRecreation() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let suite = "nodus.tests.playback.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let voices = VoiceCatalog(defaults: defaults)
    let models = ModelManager(voices: voices, defaults: defaults, discoverSystemVoices: false)
    let first = PlaybackController(library: fixture.service, voices: voices, models: models, defaults: defaults)
    #expect(first.speedMultiplier == 1)
    first.setSpeed(1.35)
    let restored = PlaybackController(library: fixture.service, voices: voices, models: models, defaults: defaults)
    #expect(restored.speedMultiplier == 1.35)
    #expect(restored.speedLabel == "1.35×")
    restored.setSpeed(.nan)
    #expect(restored.speedMultiplier == 1.35)
}

@Test @MainActor
func pausedReaderChapterSeekMovesNarrationAndTransfersItsPosition() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let suite = "nodus.tests.seek.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let voices = VoiceCatalog(defaults: defaults)
    let models = ModelManager(voices: voices, defaults: defaults, discoverSystemVoices: false)
    let playback = PlaybackController(library: fixture.service, voices: voices, models: models, defaults: defaults)
    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }
    let result = await fixture.service.importFiles([url]) { _ in }
    let book = try #require(result.imported.first)
    await playback.start(book: book, mode: .read)
    #expect(playback.chapterIndex == 0)
    #expect(playback.seek(toChapter: 1, offset: 10))
    #expect(playback.chapterIndex == 1)
    #expect(playback.currentSentence.contains("second chapter"))
    #expect(playback.currentChapterOffset == 10)
    #expect(!playback.isPlaying)
    #expect(book.locator.chapterIndex == 1)
    playback.requestReaderResume()
    let transferred = try #require(playback.consumeReaderResume(for: book))
    #expect(transferred.chapterIndex == 1 && transferred.offset == 10)
    #expect(playback.consumeReaderResume(for: book) == nil)
    #expect(playback.seek(toChapter: 0, fraction: 0.5))
    #expect(playback.chapterIndex == 0)
    #expect(!playback.isPlaying)
    #expect(!playback.seek(toChapter: 999))
    playback.stopAndClose()
}

@Test(arguments: ["toggle", "resume", "start"]) @MainActor
func completedNarrationReplaysTheWholeDocument(action: String) async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let suite = "nodus.tests.replay.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let voices = VoiceCatalog(defaults: defaults)
    let models = ModelManager(voices: voices, defaults: defaults, discoverSystemVoices: false)
    // Exercise transport and saved positions without loading a speech model.
    voices.setNeuralVoices([])
    let playback = PlaybackController(library: fixture.service, voices: voices, models: models, defaults: defaults)
    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }
    let book = try #require(await fixture.service.importFiles([url]) { _ in }.imported.first)
    await playback.start(book: book, mode: .read)
    playback.seek(to: playback.sentenceCount - 1)
    #expect(!playback.narrationFinished)
    #expect(playback.playbackActionSymbol == "play.fill", "Pausing on the final sentence is not completion")
    playback.nextSentence()
    #expect(playback.narrationFinished)
    #expect(playback.playbackActionSymbol == "arrow.counterclockwise")
    #expect(book.status == .finished && book.progress == 1)
    playback.setSpeed(1.5)
    switch action {
    case "toggle": playback.toggle()
    case "resume": playback.resume()
    default: await playback.start(book: book, mode: .readAndListen)
    }
    #expect(!playback.narrationFinished)
    #expect(playback.currentIndex == 0 && playback.chapterIndex == 0)
    #expect(playback.currentChapterOffset == playback.sentences[0].chapterOffset)
    #expect(book.progress == 0 && book.status == .inProgress)
    #expect(book.locator.narrationPosition?.characterOffset == playback.sentences[0].chapterOffset)
    #expect(playback.speedMultiplier == 1.5)
    playback.stopAndClose()
    #expect(!playback.narrationFinished)
}

@Test @MainActor
func homeShelvesAdaptToFormatsAndKeepFinishedTexts() {
    func book(_ format: BookFormat) -> Book {
        Book(title: format.label, author: "Test", format: format, fileName: "book.\(format.rawValue)",
             relativePath: "", fileSize: 1, contentHash: UUID().uuidString)
    }
    let epub = book(.epub), text = book(.txt), pdf = book(.pdf), markdown = book(.markdown)
    text.status = .finished
    text.progress = 1
    #expect(HomeFormatShelf.make(from: []).isEmpty)
    #expect(HomeFormatShelf.make(from: [pdf, markdown]).map(\.format) == [.pdf, .markdown])
    let shelves = HomeFormatShelf.make(from: [markdown, pdf, text, epub])
    #expect(shelves.map(\.format) == [.epub, .txt, .pdf, .markdown])
    #expect(shelves[1].books.map(\.id) == [text.id])
    #expect(HomeFormatShelf.make(from: [pdf, epub]).map(\.format) == [.epub, .pdf])
    #expect(HomeFormatShelf.make(from: (0..<12).map { _ in book(.txt) }).first?.books.count == 12)
}

@Test
func kokoroChunkJoinsRemoveOnlyArtificialBoundaryPadding() {
    let silence = Array(repeating: Float.zero, count: 4_800)
    let speech = Array(repeating: Float(0.2), count: 2_400)
    let padded = silence + speech + silence
    let trimmed = NarrationPCM.kokoroChunk(padded, sampleRate: 24_000,
                                          continuesPrevious: true, continuesNext: true)
    #expect(trimmed.count <= speech.count + 960)
    #expect(trimmed.filter { $0 == 0.2 }.count == speech.count)
    #expect(NarrationPCM.kokoroChunk(padded, sampleRate: 24_000,
                                    continuesPrevious: false, continuesNext: false) == padded)
    #expect(NarrationPCM.endsClause("His shoes,”"))
    #expect(!NarrationPCM.endsClause("rifle and"))
    var joined = Array(repeating: Float(0.2), count: 480)
    NarrationPCM.append(Array(repeating: Float(-0.2), count: 480), to: &joined, sampleRate: 24_000)
    #expect(joined.count == 840)
    #expect(zip(joined, joined.dropFirst()).allSatisfy { abs($0 - $1) < 0.01 })
}

@Test
func phononEdgeFadeKeepsDurationAndSpeechInterior() {
    var samples = Array(repeating: Float(0.3), count: 2_400)
    NarrationPCM.fadeEdges(&samples, sampleRate: 24_000)
    #expect(samples.count == 2_400)
    #expect(samples.first == 0 && samples.last == 0)
    #expect(samples[1_200] == 0.3)
    #expect(samples.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 0.3 })
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["NODUS_MODEL_DOWNLOAD_TESTS"] == "1"),
      .timeLimit(.minutes(5)))
@MainActor
func longNeuralNarrationUsesRealChunksAndCleanPhononEdges() async throws {
    let suite = "nodus.tests.long-narration.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let manager = ModelManager(voices: VoiceCatalog(defaults: defaults), defaults: defaults, discoverSystemVoices: false)
    let text = "He had noticed much earlier that the speed Han Xiao had was from his shoes, so he used his assault rifle and shot with high accuracy. He knew that Han Xiao would not be able to escape if his shoes were broken."
    for engine in [ModelManager.Engine.kokoro, .phonon] {
        let model = try #require(manager.models.first { $0.engine == engine && !$0.requiresAcceptedLicense })
        try #require(manager.isInstalled(model))
        manager.selectModel(model)
        let voice = try #require(model.voices.first)
        let audio = try await manager.synthesize(text, voiceID: voice.id, engine: engine)
        #expect(audio.sampleRate == 24_000)
        #expect(Double(audio.samples.count) / audio.sampleRate > 5)
        #expect(audio.samples.allSatisfy { $0.isFinite })
        #expect(audio.samples.contains { abs($0) > 0.01 })
        if engine == .kokoro {
            let runtime = try #require(manager.kokoroEngine())
            let name = voice.id.split(separator: ":").last.map(String.init) ?? voice.id
            let inputs = try await runtime.prepare(text, voice: KokoroVoiceID(name))
            #expect(inputs.count > 1, "The regression must exercise chunk joins")
        } else {
            #expect(audio.samples.first == 0 && audio.samples.last == 0)
        }
    }
}

@Test @MainActor
func epubParserExtractsMetadataAndChapters() throws {
    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }

    let extraction = try EPUBParser.parse(url: url, fallbackTitle: "Fallback")
    #expect(extraction.title == "The Test Book")
    #expect(extraction.author == "Ada Lovelace")
    #expect(extraction.language == "en")
    #expect(extraction.chapters.count == 2)
    #expect(extraction.chapters[0].title == "First Chapter")
    #expect(extraction.chapters[0].text.contains("first paragraph"))
    #expect(!extraction.chapters[0].text.hasPrefix("First Chapter"))
}

@Test @MainActor
func epubTitlePrefixDoesNotEatBodyText() throws {
    var spec = sampleSpec()
    spec.chapters = [
        SampleLibrary.Chapter(title: "I", paragraphs: ["It was a dark and stormy night."])
    ]
    let url = try SampleLibrary.makeEPUB(spec)
    defer { try? FileManager.default.removeItem(at: url) }

    let extraction = try EPUBParser.parse(url: url, fallbackTitle: "Fallback")
    let chapter = try #require(extraction.chapters.first)
    #expect(chapter.title == "I")
    #expect(chapter.text.hasPrefix("It was a dark and stormy night."))
}

@Test @MainActor
func epubWithEncryptedChaptersIsReportedAsDRM() throws {
    let container = """
    <?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
    <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>
    """
    let fontsOnly = """
    <encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><EncryptedData xmlns="http://www.w3.org/2001/04/xmlenc#">
    <CipherData><CipherReference URI="OEBPS/Fonts/Body.otf"/></CipherData></EncryptedData></encryption>
    """
    #expect(!EPUBParser.encryptsText(Data(fontsOnly.utf8)))
    let url = try SampleLibrary.makeArchive([
        ("mimetype", "application/epub+zip"),
        ("META-INF/container.xml", container),
        ("META-INF/encryption.xml", fontsOnly.replacingOccurrences(of: "Fonts/Body.otf", with: "Text/c1.xhtml")),
        ("OEBPS/content.opf", "<package/>")
    ])
    defer { try? FileManager.default.removeItem(at: url) }
    #expect(throws: ImportError.drmProtected(url.lastPathComponent)) {
        try EPUBParser.parse(url: url, fallbackTitle: "Protected")
    }
}

@Test @MainActor
func importsEPUBFolderPackage() async throws {
    // Apple Books and some Files providers keep an EPUB as a folder package.
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let package = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
        .appendingPathComponent("Folder Book.epub", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: package.deletingLastPathComponent()) }
    let files: [(String, String)] = [
        ("mimetype", "application/epub+zip"),
        ("META-INF/container.xml", """
        <?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
        <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>
        """),
        ("OEBPS/content.opf", """
        <?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Folder Book</dc:title><dc:language>en</dc:language></metadata>
        <manifest><item id="c1" href="c1.xhtml" media-type="application/xhtml+xml"/></manifest>
        <spine><itemref idref="c1"/></spine></package>
        """),
        ("OEBPS/c1.xhtml", "<html><body><h1>Opening</h1><p>Death was a tall figure with a scythe and a horse.</p></body></html>")
    ]
    for (path, contents) in files {
        let url = package.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: url)
    }

    let result = await fixture.service.importFiles([package]) { _ in }
    #expect(result.failures.isEmpty)
    let book = try #require(result.imported.first)
    #expect(book.title == "Folder Book")
    #expect(book.format == .epub)
}

@Test @MainActor
func importsEPUBAndRejectsDuplicateContent() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }

    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }

    let first = await fixture.service.importFiles([url]) { _ in }
    #expect(first.imported.count == 1)
    #expect(first.failures.isEmpty)
    let book = try #require(first.imported.first)
    #expect(book.title == "The Test Book")
    #expect(book.author == "Ada Lovelace")
    #expect(book.format == .epub)
    #expect(book.chapterTitles == ["First Chapter", "Second Chapter"])
    #expect(FileManager.default.fileExists(atPath: fixture.fileStore.documentURL(for: book).path))

    let duplicate = await fixture.service.importFiles([url]) { _ in }
    #expect(duplicate.imported.isEmpty)
    #expect(duplicate.duplicates == ["The Test Book"])
    #expect(fixture.service.allBooks().count == 1)
}

@Test @MainActor
func openingAnEPUBRepairsChapterTitlesStoredByAnOlderParser() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }

    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }

    let result = await fixture.service.importFiles([url]) { _ in }
    let book = try #require(result.imported.first)
    let fullTitles = book.chapterTitles
    #expect(fullTitles.count == 2)

    // Simulate a book imported while the parser stopped at one chapter.
    book.setChapterTitles(Array(fullTitles.prefix(1)))
    fixture.service.save()

    let loaded = try await BookTextLoader.loadChapters(for: book, fileStore: fixture.fileStore)
    fixture.service.refreshChapterTitlesIfNeeded(book, chapters: loaded)

    #expect(book.chapterTitles == fullTitles)
}

@Test @MainActor
func importsPDFWithMetadataAndText() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }

    let url = try SampleLibrary.makePDF(sampleSpec(asPDF: true))
    defer { try? FileManager.default.removeItem(at: url) }

    let result = await fixture.service.importFiles([url]) { _ in }
    #expect(result.imported.count == 1)
    #expect(result.failures.isEmpty)
    let book = try #require(result.imported.first)
    #expect(book.format == .pdf)
    #expect(book.title == "The Test Book")
    #expect(!book.searchText.isEmpty)
}

// MARK: - Collections

@Test @MainActor
func deletingACollectionKeepsItsDocuments() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }

    let book = Book(
        title: "Standalone",
        author: "Test",
        format: .epub,
        fileName: "standalone.epub",
        relativePath: "Library/standalone.epub",
        fileSize: 100,
        contentHash: UUID().uuidString
    )
    fixture.container.mainContext.insert(book)
    try fixture.container.mainContext.save()

    let history = try #require(fixture.service.createCollection(name: "History"))
    let contemporary = try #require(fixture.service.createCollection(name: "Contemporary History", parentID: history.id))
    let travel = try #require(fixture.service.createCollection(name: "Travel Literature", parentID: history.id))
    fixture.service.add(book, to: contemporary)
    fixture.service.add(book, to: travel)

    #expect(book.memberships.count == 2)
    #expect(fixture.service.books(in: history).isEmpty)
    #expect(fixture.service.booksIncludingDescendants(in: history).count == 1)
    #expect(fixture.service.bookCount(in: history) == 1)
    #expect(fixture.service.collectionPath(for: travel).map(\.name) == ["History", "Travel Literature"])

    fixture.service.deleteCollection(history)
    #expect(fixture.service.allCollections().isEmpty)
    #expect(fixture.service.allBooks().count == 1)
    #expect(book.memberships.isEmpty)
}

@Test @MainActor
func manualOrderUpdatesMembershipSortIndices() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }

    let collection = try #require(fixture.service.createCollection(name: "Essays"))
    for index in 0..<3 {
        let book = Book(
            title: "Book \(index)",
            author: "Author",
            format: .txt,
            fileName: "book\(index).txt",
            relativePath: "Library/book\(index).txt",
            fileSize: 10,
            contentHash: UUID().uuidString
        )
        fixture.container.mainContext.insert(book)
        fixture.service.add(book, to: collection)
    }
    try fixture.container.mainContext.save()

    #expect(fixture.service.books(in: collection).map(\.title) == ["Book 0", "Book 1", "Book 2"])
    fixture.service.moveBooks(in: collection, fromOffsets: IndexSet(integer: 2), toOffset: 0)
    #expect(fixture.service.books(in: collection).map(\.title) == ["Book 2", "Book 0", "Book 1"])
}

// MARK: - Themes

@Test @MainActor
func themeManagerPersistsBuiltInAndCustomThemes() throws {
    let suite = "nodus.tests.theme.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    let manager = ThemeManager(defaults: defaults)
    manager.appTheme = .sepia
    manager.selectReaderTheme(.oled)

    let restored = ThemeManager(defaults: defaults)
    #expect(restored.appTheme == .sepia)
    #expect(restored.selectedReaderThemeID == .oled)

    let custom = restored.addCustomTheme(name: "Night Ink", backgroundHex: 0x101018,
                                         textHex: 0xEFEAF2, accentHex: 0xC4B5FD, isDark: true)
    let themed = restored.readerTheme(colorScheme: .light)
    #expect(themed.name == "Night Ink")
    #expect(restored.selectedCustomTheme?.id == custom.id)

    let persisted = ThemeManager(defaults: defaults)
    #expect(persisted.customThemes.count == 1)
    #expect(persisted.readerTheme(colorScheme: .light).name == "Night Ink")
}

@Test @MainActor
func readerThemeFollowsTheAppByDefault() throws {
    let suite = "nodus.tests.theme.follow.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    let manager = ThemeManager(defaults: defaults)
    #expect(manager.readerFollowsApp)
    manager.appTheme = .oled
    #expect(manager.readerTheme(colorScheme: .light).isDark)
    #expect(manager.readerTheme(colorScheme: .light).name == "OLED Black")

    manager.selectReaderTheme(.light)
    #expect(!manager.readerFollowsApp)
    #expect(!manager.readerTheme(colorScheme: .dark).isDark)
}

// MARK: - Narration alignment

@Test
func wordAlignmentMatchesTextRangesAndMonotonicTimes() throws {
    let text = "One two three four."
    let sampleRate = 1_000.0
    var samples = [Float](repeating: 0, count: 1_300)
    for range in [100..<300, 350..<600, 650..<900, 950..<1_200] {
        for index in range { samples[index] = 0.5 }
    }

    let timings = AudioWordAligner.align(text: text, samples: samples, sampleRate: sampleRate)
    #expect(timings.count == 4)
    #expect(timings.map(\.location) == [0, 4, 8, 14])
    // The first word starts with the voice (0.1 s), not in the silence before.
    #expect(abs(timings[0].start - 0.1) < 0.001)
    #expect(abs(timings[3].end - 1.3) < 0.001)
    for index in 1..<timings.count {
        #expect(timings[index].start >= timings[index - 1].start)
    }
    #expect(timings.allSatisfy { $0.end > $0.start })
    // Each word starts where the voice resumes (20 ms analysis frames), not
    // in the middle of the pause before it.
    for (word, onset) in zip(timings.dropFirst(), [0.35, 0.65, 0.95]) {
        #expect(abs(word.start - onset) <= 0.015)
    }
}

@Test
func wordAlignmentHandlesOneWordAndSilence() {
    let one = AudioWordAligner.align(text: "Hello", samples: [0.2, 0.3, 0.1], sampleRate: 100)
    #expect(one.count == 1)
    #expect(one[0].end > 0)

    let silent = AudioWordAligner.align(text: "No signal here", samples: [0, 0, 0], sampleRate: 100)
    #expect(silent.count == 3)
    #expect(silent.allSatisfy { $0.end > $0.start })
}

// MARK: - Sync journal

@Test @MainActor
func syncJournalBuildsDurableOutboxAndTombstones() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let journal = SyncJournal(context: fixture.container.mainContext)
    fixture.service.syncJournal = journal

    let book = Book(
        title: "Synced", author: "Test", format: .txt,
        fileName: "synced.txt", relativePath: "Library/synced.txt",
        fileSize: 12, contentHash: UUID().uuidString
    )
    fixture.container.mainContext.insert(book)
    try fixture.container.mainContext.save()

    journal.enqueueAll()
    let entries = try fixture.container.mainContext.fetch(FetchDescriptor<SyncOutboxEntry>())
    #expect(entries.count == 1)
    #expect(entries.first?.entityType == .book)
    #expect(entries.first?.operation == .upsert)

    journal.recordDelete(.book, id: book.id)
    let tombstones = try fixture.container.mainContext.fetch(FetchDescriptor<SyncTombstone>())
    #expect(tombstones.count == 1)
    #expect(tombstones.first?.entityID == book.id)
    let afterDelete = try fixture.container.mainContext.fetch(FetchDescriptor<SyncOutboxEntry>())
    #expect(afterDelete.count == 1)
    #expect(afterDelete.first?.operation == .delete)

    // Deleting the same entity twice must not duplicate tombstones or outbox rows.
    journal.recordDelete(.book, id: book.id)
    #expect(try fixture.container.mainContext.fetchCount(FetchDescriptor<SyncTombstone>()) == 1)
    #expect(journal.pendingCount() == 1)
}

@Test @MainActor
func voiceCatalogPrefersTheBookLanguage() async throws {
    let suite = "nodus.tests.voices.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    let catalog = VoiceCatalog(defaults: defaults)
    let spanish = VoiceCatalog.Voice(id: "phonon:Alba", name: "Alba", language: "es-ES",
                                     languageName: "Spanish", quality: 3, gender: nil,
                                     engineRaw: "phonon", modelID: "phonon-40m-es", modelName: "Phonon 40M Spanish")
    let english = VoiceCatalog.Voice(id: "phonon:Harper", name: "Harper", language: "en-US",
                                     languageName: "English", quality: 3, gender: nil,
                                     engineRaw: "phonon", modelID: "phonon-31m-en", modelName: "Phonon 31M")
    catalog.setNeuralVoices([english, spanish])

    let resolved = catalog.narrationVoice(preferredID: nil, language: "es")
    #expect(resolved?.id == spanish.id,
            "A Spanish book should resolve a Spanish neural voice instead of the global default")
    #expect(!catalog.voices(matchingLanguage: "es").isEmpty)

    let missingPreferred = catalog.narrationVoice(preferredID: "not.installed.voice", language: "es")
    #expect(missingPreferred?.id == spanish.id)

    let empty = VoiceCatalog(defaults: UserDefaults(suiteName: "nodus.tests.empty.voices")!)
    #expect(empty.narrationVoice(preferredID: nil, language: "es") == nil)
    #expect(empty.allInstalledVoices.isEmpty)
}

@Test @MainActor
func neuralVoicesCarryTheirPublishedGender() throws {
    let suite = "nodus.tests.voice-gender.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let manager = ModelManager(voices: VoiceCatalog(defaults: defaults), defaults: defaults, discoverSystemVoices: false)
    func voices(_ id: String) throws -> [ModelManager.Voice] {
        try #require(manager.models.first { $0.id == id }).voices
    }

    // Kokoro names its gender in the file name: af_heart, em_alex.
    let kokoro = try voices("kokoro-82m")
    #expect(kokoro.first { $0.id == "kokoro:af_heart" }?.gender == .female)
    #expect(kokoro.first { $0.id == "kokoro:bm_george" }?.gender == .male)
    #expect(kokoro.first { $0.id == "kokoro:em_alex" }?.gender == .male)
    #expect(kokoro.allSatisfy { $0.gender != nil })

    // Gradium's voices.jsonl: 48 female, 42 male, and 12 character voices with none.
    let multilingual = try voices(ModelManager.phonon40MultilingualID)
    #expect(multilingual.filter { $0.gender == .female }.count == 48)
    #expect(multilingual.filter { $0.gender == .male }.count == 42)
    #expect(multilingual.filter { $0.gender == nil }.allSatisfy { $0.language == "en" })
    #expect(try voices(ModelManager.phonon40SpanishID).allSatisfy { $0.gender != nil })

    let phonon31 = try voices("phonon-31m-en")
    #expect(phonon31.first { $0.name == "Harper" }?.gender == .female)
    #expect(phonon31.first { $0.name == "Hugh" }?.gender == .male)
    #expect(phonon31.first { $0.id == "phonon:default" }?.gender == nil)

    let female = VoiceCatalog.Voice(id: "a", name: "A", language: "en-US", languageName: "English",
                                    quality: 3, gender: .female, engineRaw: "kokoro")
    let unknown = VoiceCatalog.Voice(id: "b", name: "B", language: "en", languageName: "English",
                                     quality: 3, gender: nil, engineRaw: "phonon")
    #expect(VoiceCatalog.genders(of: [female, unknown]) == [.female])
    #expect(VoiceCatalog.genders(of: [unknown]).isEmpty)
}

// MARK: - Defensive paths

@Test
func fileStoreRejectsEscapedPathsAndUsesCanonicalBookFolders() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("NodusPathTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = FileStore(root: root)
    let outside = root.appendingPathComponent("Outside.txt")
    try Data("sentinel".utf8).write(to: outside)

    let book = Book(
        title: "Unsafe", author: "Test", format: .txt,
        fileName: "../Outside.txt",
        relativePath: "../../Outside.txt",
        fileSize: 1, contentHash: "hash"
    )
    #expect(store.documentURL(for: book).path.hasPrefix(store.libraryDirectory.path))
    #expect(!store.documentURL(for: book).path.contains(".."))
    #expect(store.coverURL(for: "../../Outside.jpg")?.deletingLastPathComponent().path
        == store.coversDirectory.path)

    store.removeBookFiles(book)
    #expect(FileManager.default.fileExists(atPath: outside.path))
}

@Test
func pageHighlightsClipAtPageBoundaries() {
    let page1 = ReaderPage(
        id: 0, chapterIndex: 0, chapterTitle: "One", chapterLength: 100,
        prefixLength: 0, fullRange: NSRange(location: 0, length: 60),
        attributed: NSAttributedString(string: String(repeating: "a", count: 60)),
        pageIndexInChapter: 0, pagesInChapter: 2
    )
    let page2 = ReaderPage(
        id: 1, chapterIndex: 0, chapterTitle: "One", chapterLength: 100,
        prefixLength: 0, fullRange: NSRange(location: 60, length: 40),
        attributed: NSAttributedString(string: String(repeating: "b", count: 40)),
        pageIndexInChapter: 1, pagesInChapter: 2
    )
    let crossing = NSRange(location: 50, length: 20)
    #expect(page1.localRange(forChapterRange: crossing) == NSRange(location: 50, length: 10))
    #expect(page2.localRange(forChapterRange: crossing) == NSRange(location: 0, length: 10))
}

@Test @MainActor
func syncJournalSuspensionIgnoresProgrammaticRemoteSaves() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let journal = SyncJournal(context: fixture.container.mainContext)

    journal.withSuspendedRecording {
        let book = Book(
            title: "Remote", author: "Test", format: .txt,
            fileName: "remote.txt", relativePath: "Library/remote.txt",
            fileSize: 4, contentHash: UUID().uuidString
        )
        fixture.container.mainContext.insert(book)
        try? fixture.container.mainContext.save()
    }

    // Let any queued NotificationCenter block run before asserting; a regression
    // to `queue: .main` must fail here rather than pass immediately.
    await Task.yield()
    await Task.yield()
    #expect(journal.pendingCount() == 0)
}

@Test @MainActor
func pushedTombstonesAreNotRequeuedOnEverySyncEnable() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let journal = SyncJournal(context: fixture.container.mainContext)
    fixture.service.syncJournal = journal

    journal.recordDelete(.book, id: UUID())
    let tombstones = try fixture.container.mainContext.fetch(FetchDescriptor<SyncTombstone>())
    let tombstone = try #require(tombstones.first)
    #expect(!tombstone.isPushed)

    tombstone.isPushed = true
    try fixture.container.mainContext.save()
    let entries = try fixture.container.mainContext.fetch(FetchDescriptor<SyncOutboxEntry>())
    for entry in entries { fixture.container.mainContext.delete(entry) }
    try fixture.container.mainContext.save()

    journal.enqueueAll()
    let requeued = try fixture.container.mainContext.fetch(FetchDescriptor<SyncOutboxEntry>())
    #expect(requeued.isEmpty)
}

// MARK: - Utilities

@Test
func contentHashIsStableAndSensitive() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let first = directory.appendingPathComponent("a.txt")
    let second = directory.appendingPathComponent("b.txt")
    let third = directory.appendingPathComponent("c.txt")
    try Data("same content".utf8).write(to: first)
    try Data("same content".utf8).write(to: second)
    try Data("different content".utf8).write(to: third)

    let firstHash = try ContentHash.sha256(of: first)
    let secondHash = try ContentHash.sha256(of: second)
    let thirdHash = try ContentHash.sha256(of: third)
    #expect(firstHash == secondHash)
    #expect(firstHash != thirdHash)
}

@Test
func htmlTextStripsMarkupAndDecodesEntities() {
    let html = "<html><head><title>A title</title></head><body><h1>Heading</h1><p>Fish &amp; chips<br/>Next line.</p><script>ignored()</script></body></html>"
    let text = HTMLText.plainText(from: html)
    #expect(text.contains("Fish & chips"))
    #expect(text.contains("Next line."))
    #expect(!text.contains("<p>"))
    #expect(!text.contains("ignored"))
    #expect(HTMLText.firstHeading(from: Data(html.utf8)) == "Heading")
}

/// Project Gutenberg's EPUB3 header has an empty `<pre/>`: it must not make the rest
/// of the book preformatted (every wrapped source line became a line break, and
/// narration paused at each one).
@Test
func htmlTextIgnoresSelfClosingPre() {
    let html = """
    <body><header><pre/></header><p>
          La heroica ciudad dormía la siesta. El viento Sur, caliente y
          perezoso, empujaba las nubes.
        </p><pre>a
    b</pre><p>wrapped
    again</p></body>
    """
    let text = HTMLText.convert(html).text
    #expect(text.contains("caliente y perezoso, empujaba"))
    #expect(text.contains("a\nb"))
    #expect(text.contains("wrapped again"))
}

@Test
func htmlTextJoinsWrappedLinesAndSkipsMarkers() {
    // Project Gutenberg wraps every source line; inline tags, footnote calls
    // and page numbers must not break sentences for reading or narration.
    let html = """
    <body><h2 id="c1">CHAPTER 1.</h2>
    <p>Call me Ishmael. Some years
    ago, never mind how long<a class="noteref" href="#n1">1</a> precisely,
    having <i>little</i> or no money.</p><p>Second <em>para</em>.</p>
    <span class="pagenum">[Pg 12]</span><p>Third&nbsp;one &amp; done.</p></body>
    """
    let conversion = HTMLText.convert(html)
    #expect(conversion.text == """
    CHAPTER 1.

    Call me Ishmael. Some years ago, never mind how long precisely, having little or no money.

    Second para.

    Third one & done.
    """)
    #expect(conversion.anchors["c1"] == 0)
    #expect(HTMLText.plainText(from: "a < b and <br/>c") == "a < b and\nc")
}

@Test @MainActor
func epubChaptersFollowContentsAnchors() throws {
    let url = try SampleLibrary.makeArchive([
        ("mimetype", "application/epub+zip"),
        ("META-INF/container.xml", """
        <?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
        <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>
        """),
        ("OEBPS/content.opf", """
        <?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="2.0">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Moby Dick</dc:title><dc:language>en</dc:language></metadata>
        <manifest>
          <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
          <item id="p1" href="text/part1.xhtml" media-type="application/xhtml+xml"/>
          <item id="p2" href="text/part2.xhtml" media-type="application/xhtml+xml"/>
        </manifest>
        <spine toc="ncx"><itemref idref="p1"/><itemref idref="p2"/></spine></package>
        """),
        ("OEBPS/toc.ncx", """
        <?xml version="1.0"?><ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><navMap>
          <navPoint id="a"><navLabel><text>ETYMOLOGY.</text></navLabel><content src="text/part1.xhtml#etym"/></navPoint>
          <navPoint id="b"><navLabel><text>CHAPTER 1. Loomings.</text></navLabel><content src="text/part1.xhtml#ch1"/></navPoint>
          <navPoint id="c"><navLabel><text>CHAPTER 2. The Carpet-Bag.</text></navLabel><content src="text/part1.xhtml#ch2"/></navPoint>
        </navMap><pageList><pageTarget><navLabel><text>12</text></navLabel><content src="text/part2.xhtml"/></pageTarget></pageList></ncx>
        """),
        ("OEBPS/text/part1.xhtml", """
        <html><head><title>Moby Dick</title></head><body>
        <p>The Project Gutenberg edition of this classic novel.</p>
        <h2 id="etym">ETYMOLOGY.</h2><p>Supplied by a Late Consumptive Usher to a Grammar School.</p>
        <div id="ch1"><h2>CHAPTER 1. Loomings.</h2><p>Call me Ishmael. Some years ago, never mind how long precisely.</p></div>
        <h2 id="ch2">CHAPTER 2. The Carpet-Bag.</h2><p>I stuffed a shirt or two into my old carpet-bag.</p>
        </body></html>
        """),
        ("OEBPS/text/part2.xhtml", """
        <html><head><title>Moby Dick</title></head><body>
        <p>It was a very dubious-looking, nay, a very dark and dismal night.</p></body></html>
        """)
    ])
    defer { try? FileManager.default.removeItem(at: url) }

    let extraction = try EPUBParser.parse(url: url, fallbackTitle: "Fallback")
    #expect(extraction.chapters.map(\.title) == [
        "Moby Dick", "ETYMOLOGY.", "CHAPTER 1. Loomings.", "CHAPTER 2. The Carpet-Bag."
    ])
    #expect(extraction.chapters.map(\.id) == [0, 1, 2, 3])
    #expect(extraction.chapters[2].text == "Call me Ishmael. Some years ago, never mind how long precisely.")
    // The untitled continuation file belongs to chapter 2.
    #expect(extraction.chapters[3].text.hasPrefix("I stuffed a shirt"))
    #expect(extraction.chapters[3].text.hasSuffix("dark and dismal night."))
}

@Test
func sentenceTokenizerProducesNonEmptySentences() {
    let sentences = SentenceTokenizer.sentences(from: "One. Two! Three? A final one.")
    #expect(sentences.count == 4)
    #expect(sentences.allSatisfy { !$0.isEmpty })
}

@Test
func fileNamesAreSanitized() {
    #expect(FileStore.sanitizedFileName("A/B:C.epub") == "B-C.epub")
    #expect(FileStore.sanitizedFileName("  ") == "Document")
}

@Test
func readingLocatorRoundTripsThroughJSON() throws {
    let locator = ReadingLocator(chapterIndex: 4, scrollFraction: 0.6, pageIndex: 9)
    let data = try JSONEncoder().encode(locator)
    let decoded = try JSONDecoder().decode(ReadingLocator.self, from: data)
    #expect(decoded == locator)
}

// MARK: - Independent audit regressions

@Test @MainActor
func progressWritesAfterDeletionAreIgnored() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }

    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }
    let book = try #require(await fixture.service.importFiles([url]) { _ in }.imported.first)

    // A reader or narration session can still hold the model when the book is
    // deleted (Mac Reading window, remote tombstone). Its late writes must not
    // touch the destroyed model or resurrect the row.
    fixture.service.delete(book)
    fixture.service.updateProgress(book, locator: ReadingLocator(chapterIndex: 1, scrollFraction: 0.5),
                                   progress: 0.5)
    fixture.service.open(book)
    fixture.service.setReadingMode(book, mode: .listen)
    #expect(fixture.service.allBooks().isEmpty)
}

@Test @MainActor
func concurrentImportRequestsAreQueuedInsteadOfDropped() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let coordinator = ImportCoordinator(library: fixture.service)

    var second = sampleSpec()
    second.title = "Second Book"
    let firstURL = try SampleLibrary.makeEPUB(sampleSpec())
    let secondURL = try SampleLibrary.makeEPUB(second)
    defer {
        try? FileManager.default.removeItem(at: firstURL)
        try? FileManager.default.removeItem(at: secondURL)
    }

    async let a: Void = coordinator.importFiles([firstURL])
    async let b: Void = coordinator.importFiles([secondURL])
    _ = await (a, b)

    #expect(fixture.service.allBooks().count == 2)
    #expect(!coordinator.isImporting)
    #expect(coordinator.bookToOpen != nil,
            "A successful import should request the reader presentation")
}

@Test @MainActor
func pastedTextIsImportedWithTheTitleTheReaderChose() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let coordinator = ImportCoordinator(library: fixture.service)
    let text = """
    The Lighthouse Keeper

    Every night the keeper climbed the ninety steps. The wind pulled at the door, and the sea below kept its own counsel.

    In the morning he wrote the log by the stove.
    """
    // A title with characters a file name cannot carry is kept exactly.
    let book = try #require(await coordinator.importPastedText(text, title: "  Notes: 1/2 — draft-one "))
    #expect(book.title == "Notes: 1/2 — draft-one")
    #expect(book.format == .txt)
    #expect(fixture.service.allBooks().count == 1)
    #expect(coordinator.bookToOpen != nil)
    // Without a title, the first line names it; the same text again is a duplicate.
    let second = try #require(await coordinator.importPastedText(text + "\nMore.", title: ""))
    #expect(second.title == "The Lighthouse Keeper")
    #expect(await coordinator.importPastedText(text, title: "Another title") == nil)
    #expect(coordinator.lastResult?.duplicates.count == 1)
    // Nothing to import, nothing imported.
    #expect(await coordinator.importPastedText("  \n ", title: "Empty") == nil)
    #expect(fixture.service.allBooks().count == 2)
}

@Test func pastedTextTitlesAndFileNames() {
    #expect(ImportCoordinator.suggestedTitle(for: "\n\n  First line here \nSecond") == "First line here")
    let long = String(repeating: "word ", count: 30)
    let suggested = ImportCoordinator.suggestedTitle(for: long)
    #expect(suggested.hasSuffix("…") && suggested.count <= 61)
    #expect(ImportCoordinator.pastedFileName(for: "a/b:c\\d") == "a b c d")
    #expect(ImportCoordinator.pastedFileName(for: " ... ") == "Pasted text")
}

@Test @MainActor
func importingAFolderImportsSupportedFilesRecursively() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let coordinator = ImportCoordinator(library: fixture.service)

    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("NodusFolderImport-\(UUID().uuidString)", isDirectory: true)
    let nested = folder.appendingPathComponent("Nested/Deeper", isDirectory: true)
    try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }

    let epub = try SampleLibrary.makeEPUB(sampleSpec())
    try FileManager.default.moveItem(at: epub, to: folder.appendingPathComponent("book.epub"))
    try "A plain text note.\n\nWith two paragraphs.".write(
        to: nested.appendingPathComponent("note.txt"), atomically: true, encoding: .utf8)
    try Data([0xFF, 0xD8, 0xFF]).write(to: nested.appendingPathComponent("photo.jpg"))
    try "hidden".write(to: folder.appendingPathComponent(".hidden.txt"), atomically: true, encoding: .utf8)

    await coordinator.importFiles([folder])

    #expect(fixture.service.allBooks().count == 2)
    #expect(coordinator.lastResult?.failures.isEmpty == true)
    #expect(coordinator.bookToOpen != nil)
}

@Test @MainActor
func outboxEntryReenqueuedDuringPushIsKept() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let context = fixture.container.mainContext
    let journal = SyncJournal(context: context)
    fixture.service.syncJournal = journal

    let book = Book(title: "In flight", author: "Test", format: .txt,
                    fileName: "flight.txt", relativePath: "Library/flight.txt",
                    fileSize: 4, contentHash: UUID().uuidString)
    context.insert(book)
    try context.save()
    journal.enqueueAll()
    let entry = try #require(try context.fetch(FetchDescriptor<SyncOutboxEntry>()).first)
    let enqueuedAt = entry.createdAt

    // The user edits the book while its upsert is on the network.
    fixture.service.setFavorite(book, isFavorite: true)
    journal.completePush(entry, enqueuedAt: enqueuedAt, operation: .upsert)
    try context.save()
    #expect(journal.pendingCount() == 1, "The newer edit must still be pushed")

    // A delete recorded during the push must not be dropped either.
    let current = try #require(try context.fetch(FetchDescriptor<SyncOutboxEntry>()).first)
    let snapshot = current.createdAt
    journal.recordDelete(.book, id: book.id)
    journal.completePush(current, enqueuedAt: snapshot, operation: .upsert)
    try context.save()
    #expect(journal.pendingCount() == 1)
    #expect(try context.fetch(FetchDescriptor<SyncOutboxEntry>()).first?.operation == .delete)

    // An untouched entry is removed after a successful push.
    let pending = try #require(try context.fetch(FetchDescriptor<SyncOutboxEntry>()).first)
    journal.completePush(pending, enqueuedAt: pending.createdAt, operation: .delete)
    try context.save()
    #expect(journal.pendingCount() == 0)
}

@Test @MainActor
func syncedBooksRebuildSearchTextAndChaptersOnceLocal() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }

    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }
    let book = try #require(await fixture.service.importFiles([url]) { _ in }.imported.first)

    // CloudKit records carry neither field, so a book created from a pull has
    // them empty until its document is downloaded.
    book.searchText = ""
    book.tocJSON = ""
    let updatedAt = book.updatedAt
    await fixture.service.refreshExtractedTextIfNeeded(book)

    #expect(book.chapterTitles == ["First Chapter", "Second Chapter"])
    #expect(book.searchText.contains("first paragraph"))
    #expect(book.updatedAt == updatedAt, "Derived text is not a user edit")
    #expect(fixture.service.search("semicolon", among: fixture.service.allBooks()).count == 1)
}

@Test @MainActor
func syncJournalRecordsInsertsAndEditsFromSaves() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let context = fixture.container.mainContext
    let journal = SyncJournal(context: context)
    fixture.service.syncJournal = journal

    // Ordinary saves (an import, a new collection, a bookmark) must reach the
    // outbox without a manual enqueueAll; otherwise nothing after the first
    // sync enable is ever pushed to iCloud.
    let book = Book(title: "Recorded", author: "Test", format: .txt,
                    fileName: "recorded.txt", relativePath: "Library/recorded.txt",
                    fileSize: 4, contentHash: UUID().uuidString)
    context.insert(book)
    try context.save()
    #expect(journal.pendingCount() == 1)

    let collection = try #require(fixture.service.createCollection(name: "Recorded"))
    fixture.service.add(book, to: collection)
    fixture.service.addBookmark(book, title: "Page 1", chapterTitle: "",
                                locator: ReadingLocator())
    let entries = try context.fetch(FetchDescriptor<SyncOutboxEntry>())
    #expect(Set(entries.map(\.entityType)) == [.book, .collection, .membership, .bookmark])
    #expect(entries.allSatisfy { $0.operation == .upsert })
}

// MARK: - Second independent pass

@Test @MainActor
func syncedPreferencesRoundTripBetweenDevices() throws {
    let suiteA = "nodus.tests.prefsA.\(UUID().uuidString)"
    let suiteB = "nodus.tests.prefsB.\(UUID().uuidString)"
    let defaultsA = try #require(UserDefaults(suiteName: suiteA))
    let defaultsB = try #require(UserDefaults(suiteName: suiteB))
    defer {
        defaultsA.removePersistentDomain(forName: suiteA)
        defaultsB.removePersistentDomain(forName: suiteB)
    }

    let themeA = ThemeManager(defaults: defaultsA)
    let readingA = ReaderPreferences(defaults: defaultsA)
    themeA.appTheme = .sepia
    themeA.addCustomTheme(name: "Night paper", backgroundHex: 0x101010, textHex: 0xEEEEEE,
                          accentHex: 0x7C3AED, isDark: true)
    readingA.fontScale = 1.3
    readingA.pageTurn = .vertical

    let payload = SyncedPreferences(theme: themeA, reading: readingA).encoded
    let decoded = try #require(SyncedPreferences.decode(payload))

    let themeB = ThemeManager(defaults: defaultsB)
    let readingB = ReaderPreferences(defaults: defaultsB)
    decoded.apply(theme: themeB, reading: readingB)

    #expect(SyncedPreferences(theme: themeB, reading: readingB).encoded == payload)
    #expect(themeB.customThemes.map(\.name) == ["Night paper"])
    #expect(readingB.pageTurn == .vertical)
    // Persisted on the receiving device, not only in memory.
    #expect(ReaderPreferences(defaults: defaultsB).fontScale == 1.3)
}

@Test @MainActor
func importingACloudOnlyBookAttachesTheLocalCopy() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }

    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }
    let book = try #require(await fixture.service.importFiles([url]) { _ in }.imported.first)

    // Simulate a book that arrived from iCloud without its document.
    try fixture.fileStore.removeDocument(book)
    book.downloadState = .cloudOnly
    fixture.service.save()

    let result = await fixture.service.importFiles([url]) { _ in }
    #expect(result.duplicates.isEmpty)
    #expect(result.imported.first?.id == book.id)
    #expect(fixture.service.allBooks().count == 1)
    #expect(book.downloadState == .downloaded)
    #expect(FileManager.default.fileExists(atPath: fixture.fileStore.documentURL(for: book).path))
}

@Test @MainActor
func backgroundSearchMatchesTheSameBooksAsSearch() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }
    _ = await fixture.service.importFiles([url]) { _ in }
    let books = fixture.service.allBooks()

    #expect(await fixture.service.matchingBookIDs("  ", among: books) == nil)
    for query in ["semicolon", "lovelace", "nothing-like-this"] {
        let expected = Set(fixture.service.search(query, among: books).map(\.id))
        #expect(await fixture.service.matchingBookIDs(query, among: books) == expected)
    }
}

@Test @MainActor
func paginationRunsOffTheMainThread() async throws {
    let style = ReaderPageStyle(theme: ReaderTheme.resolve(.light, colorScheme: .light),
                                preferences: ReaderPreferences(defaults: UserDefaults(suiteName: "nodus.tests.pages.\(UUID().uuidString)")!))
    let chapters = (0..<3).map {
        ExtractedChapter(id: $0, title: "Chapter \($0 + 1)",
                         text: String(repeating: "A sentence that fills the page. ", count: 400))
    }
    let paginated = await Task.detached {
        #expect(!Thread.isMainThread)
        return TextPaginator.paginate(chapters: chapters, style: style,
                                      pageSize: CGSize(width: 340, height: 600))
    }.value
    #expect(paginated.pages.count > 3)
    #expect(Set(paginated.firstPageByChapter.keys) == [0, 1, 2])
}

// MARK: - Reader appearance, continuous scroll and PDF notes

@Test @MainActor
func bookAppearanceOverridesTheGlobalOneAndSyncs() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let suite = "nodus.tests.appearance.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let theme = ThemeManager(defaults: defaults)
    let preferences = ReaderPreferences(defaults: defaults)
    let journal = SyncJournal(context: fixture.container.mainContext)
    fixture.service.syncJournal = journal

    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }
    let book = try #require(await fixture.service.importFiles([url]) { _ in }.imported.first)

    // No override: the global typography and theme apply.
    preferences.fontScale = 1.2
    #expect(ReaderAppearanceResolver.typography(for: book, preferences: preferences).fontScale == 1.2)

    // "This book only" starts from what is shown, then diverges.
    var own = ReaderAppearanceResolver.snapshot(themeManager: theme, preferences: preferences)
    own.typography?.fontScale = 1.5
    own.typography?.flow = .scrollVertical
    own.readerThemeSelection = ReaderThemeID.sepia.rawValue
    fixture.service.setAppearance(own, for: book)

    #expect(ReaderAppearanceResolver.typography(for: book, preferences: preferences).fontScale == 1.5)
    #expect(ReaderAppearanceResolver.typography(for: book, preferences: preferences).flow == .scrollVertical)
    #expect(ReaderAppearanceResolver.themeSelection(for: book, themeManager: theme) == "sepia")
    #expect(preferences.fontScale == 1.2, "A book's own settings never change the global ones")

    // It is a user edit: the book is queued for sync with its appearance.
    let entries = try fixture.container.mainContext.fetch(FetchDescriptor<SyncOutboxEntry>())
    #expect(entries.contains { $0.entityType == .book && $0.entityID == book.id })
    #expect(book.appearanceJSON.contains("scrollVertical"))

    // Back to the general settings.
    fixture.service.setAppearance(nil, for: book)
    #expect(book.appearanceJSON.isEmpty)
    #expect(ReaderAppearanceResolver.typography(for: book, preferences: preferences).fontScale == 1.2)
}

@Test @MainActor
func readerTypographyDecodesOlderPayloadsAndSyncsFlow() throws {
    // A payload written before `flow` existed keeps the defaults for it.
    let legacy = Data(#"{"fontScale":1.4,"justify":false}"#.utf8)
    let decoded = try JSONDecoder().decode(ReaderTypography.self, from: legacy)
    #expect(decoded.fontScale == 1.4)
    #expect(decoded.justify == false)
    #expect(decoded.flow == .paged)

    let suite = "nodus.tests.flow.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let reading = ReaderPreferences(defaults: defaults)
    reading.flow = .scrollHorizontal
    let payload = SyncedPreferences(theme: ThemeManager(defaults: defaults), reading: reading).encoded
    let otherSuite = "nodus.tests.flowB.\(UUID().uuidString)"
    let other = try #require(UserDefaults(suiteName: otherSuite))
    defer { other.removePersistentDomain(forName: otherSuite) }
    let otherReading = ReaderPreferences(defaults: other)
    try #require(SyncedPreferences.decode(payload)).apply(theme: ThemeManager(defaults: other), reading: otherReading)
    #expect(otherReading.flow == .scrollHorizontal)
}

@Test @MainActor
func continuousSlicesCoverEveryChapterWithoutGaps() async throws {
    let style = ReaderPageStyle(
        theme: ReaderTheme.resolve(.light, colorScheme: .light),
        typography: ReaderTypography()
    )
    let chapters = (0..<2).map {
        ExtractedChapter(id: $0, title: "Chapter \($0 + 1)",
                         text: String(repeating: "Words follow words down the column. ", count: 300))
    }
    let paginated = TextPaginator.paginate(chapters: chapters, style: style,
                                           pageSize: CGSize(width: 320, height: 560))
    for chapter in chapters.indices {
        let slices = paginated.pages.filter { $0.chapterIndex == chapter }
        #expect(!slices.isEmpty)
        // Each slice starts where the previous one ended (only a leading
        // newline may be skipped), so stacking them reads continuously.
        for (previous, next) in zip(slices, slices.dropFirst()) {
            #expect(next.fullRange.location - NSMaxRange(previous.fullRange) <= 1)
        }
        let chapterLength = (chapters[chapter].text as NSString).length
        #expect(slices.last.map { $0.chapterEndOffset } == chapterLength)
        // The shared mapping turns slice-local indexes into chapter offsets.
        let mapping = ReaderTextMapping.page(slices[0])
        #expect(mapping.anchorOffset(slices[0].prefixLength) == 0)
    }
}

@Test
func reflowHighlightsAnchorToCanonicalPageText() {
    func block(_ kind: PDFReflowBlock.Kind, _ text: String, header: Bool = false) -> PDFReflowBlock {
        PDFReflowBlock(id: UUID(), kind: kind, text: text, rect: .zero, pageIndex: 4,
                       imageFileName: nil, isHeaderFooter: header, usedOCR: false)
    }
    let header = block(.body, "Journal of Tests · 12", header: true)
    let title = block(.heading1, "Results")
    let figure = block(.figure, "")
    let body = block(.body, "The yield rose sharply after the second trial.")
    let page = PDFReflowPage(pageIndex: 4, width: 600, height: 800,
                             blocks: [header, title, figure, body], regions: [])
    let layout = page.canonicalLayout

    // Headers count even when hidden; figures do not take text space.
    #expect(layout.text == "Journal of Tests · 12\n\nResults\n\nThe yield rose sharply after the second trial.")
    let bodyBase = try! #require(layout.bases[body.id])
    #expect(layout.bases[figure.id] == nil)

    // A selection of "rose sharply" in the body block maps into page space.
    let local = ("The yield rose sharply after the second trial." as NSString).range(of: "rose sharply")
    let mapping = ReaderTextMapping.block(base: bodyBase, length: (body.text as NSString).length)
    let anchored = try! #require(mapping.anchorRange(for: local))
    #expect((layout.text as NSString).substring(with: anchored) == "rose sharply")
    #expect(mapping.localRange(anchored) == local)

    // Stored offsets still valid: used as is.
    #expect(ReflowAnnotationAnchor.resolve(start: anchored.location, end: NSMaxRange(anchored),
                                           quote: "rose sharply", in: layout.text) == anchored)
    // Shifted by a rebuilt cache: found again by its quote.
    let moved = ReflowAnnotationAnchor.resolve(start: 3, end: 15, quote: "rose sharply", in: layout.text)
    #expect(moved == anchored)
    // Gone from the page: not drawn.
    #expect(ReflowAnnotationAnchor.resolve(start: 0, end: 5, quote: "absent words", in: layout.text) == nil)
}

@Test @MainActor
func exportedPDFNotesNamePages() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let url = try SampleLibrary.makePDF(sampleSpec(asPDF: true))
    defer { try? FileManager.default.removeItem(at: url) }
    let book = try #require(await fixture.service.importFiles([url]) { _ in }.imported.first)
    fixture.service.addAnnotation(book, chapterIndex: 2, startOffset: 0, endOffset: 5,
                                  quote: "First", note: "Check this")
    _ = fixture.service.addBookmark(book, title: "Page 2", chapterTitle: "",
                                    locator: ReadingLocator(chapterIndex: 1, scrollFraction: 0.5, pageIndex: 1))
    let export = fixture.service.exportNotes(for: book)
    #expect(export.contains("— Page 3"))
    #expect(export.contains("- **Page 2**\n"))
    #expect(!export.contains("Chapter"))
}

// MARK: - Reader paragraph layout

@Test @MainActor
func readerParagraphsAreIndentedWithoutBlankLines() throws {
    let style = ReaderPageStyle(theme: ThemeManager().readerTheme(colorScheme: .light), typography: ReaderTypography())
    let text = "Resumen\n\nThe first paragraph after a heading.\n\nA second paragraph, indented."
    let body = style.bodyText(text)
    let ns = text as NSString
    // Offsets never move: annotations and narration use the chapter text.
    #expect(body.string == text)

    func paragraphStyle(at index: Int) -> NSParagraphStyle? {
        body.attribute(.paragraphStyle, at: index, effectiveRange: nil) as? NSParagraphStyle
    }
    // The blank line between paragraphs is drawn with no height.
    let blank = ns.range(of: "\n\n").location + 1
    #expect(try #require(paragraphStyle(at: blank)).maximumLineHeight < 0.1)
    // Heading and the paragraph after it start flush; the next one is indented.
    #expect(try #require(paragraphStyle(at: 0)).firstLineHeadIndent == 0)
    #expect(try #require(paragraphStyle(at: ns.range(of: "The first").location)).firstLineHeadIndent == 0)
    #expect(try #require(paragraphStyle(at: ns.range(of: "A second").location)).firstLineHeadIndent > 0)
    #expect(try #require(paragraphStyle(at: ns.range(of: "A second").location)).paragraphSpacing == 0)
}

// MARK: - Hugging Face sign-in

@Test
func huggingFaceOAuthUsesPKCEAndChecksTheCallback() throws {
    // RFC 7636 appendix B test vector.
    let request = HuggingFaceOAuth.Request(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", state: "s123")
    #expect(request.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")

    let items = URLComponents(url: request.authorizeURL, resolvingAgainstBaseURL: false)?.queryItems ?? []
    func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
    #expect(request.authorizeURL.host == "huggingface.co")
    #expect(value("client_id") == HuggingFaceOAuth.clientID)
    #expect(value("redirect_uri") == "nodusreader://oauth/huggingface")
    #expect(value("code_challenge_method") == "S256")
    #expect(value("code_challenge") == request.challenge)
    #expect(value("state") == "s123")
    #expect(value("scope") == "openid profile gated-repos")
    #expect(value("client_secret") == nil)

    let good = URL(string: "nodusreader://oauth/huggingface?code=abc&state=s123")!
    #expect(try request.code(from: good) == "abc")
    #expect(throws: HuggingFaceOAuthError.stateMismatch) {
        try request.code(from: URL(string: "nodusreader://oauth/huggingface?code=abc&state=other")!)
    }
    #expect(throws: HuggingFaceOAuthError.denied("access_denied")) {
        try request.code(from: URL(string: "nodusreader://oauth/huggingface?error=access_denied&state=s123")!)
    }

    // The token request carries the verifier and no secret.
    let body = String(data: request.tokenRequest(code: "abc").httpBody ?? Data(), encoding: .utf8) ?? ""
    #expect(body.contains("grant_type=authorization_code"))
    #expect(body.contains("code_verifier=dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"))
    #expect(!body.contains("secret"))
}

@Test
func huggingFaceTokenResponseBecomesARefreshableSession() throws {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let json = Data(#"{"access_token":"hf_oauth_x","refresh_token":"r1","expires_in":3600,"token_type":"bearer"}"#.utf8)
    let session = try HuggingFaceOAuth.session(fromTokenResponse: json, now: now)
    #expect(session.accessToken == "hf_oauth_x")
    #expect(session.refreshToken == "r1")
    #expect(!session.isExpired(now: now))
    #expect(session.isExpired(now: now.addingTimeInterval(3_590)))

    // A refresh response without a new refresh token keeps the old one.
    let refreshed = try HuggingFaceOAuth.session(
        fromTokenResponse: Data(#"{"access_token":"hf_oauth_y","expires_in":3600}"#.utf8),
        previous: HuggingFaceOAuth.Session(accessToken: "hf_oauth_x", refreshToken: "r1", expiresAt: now, account: "ada"),
        now: now
    )
    #expect(refreshed.refreshToken == "r1")
    #expect(refreshed.account == "ada")
    #expect(throws: HuggingFaceOAuthError.invalidResponse) {
        try HuggingFaceOAuth.session(fromTokenResponse: Data("{}".utf8))
    }
}

// MARK: - Voices across models

@Test @MainActor
func voicesOfEveryInstalledModelAreListedAndRoutedToTheirModel() throws {
    let suite = "nodus.tests.voice-routing.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let manager = ModelManager(voices: VoiceCatalog(defaults: defaults), defaults: defaults, discoverSystemVoices: false)

    // Each voice ID names its model, so a voice of an unselected model plays with it.
    #expect(manager.model(forVoiceID: "phonon:Harper")?.model.id == "phonon-31m-en")
    #expect(manager.model(forVoiceID: "phonon-40m-es:Alba")?.model.id == "phonon-40m-es")
    #expect(manager.model(forVoiceID: "phonon-40m-multilingual:Alba")?.model.id == "phonon-40m-multilingual")
    #expect(manager.model(forVoiceID: "phonon-40m-multilingual:Alba")?.name == "Alba")
    #expect(manager.model(forVoiceID: "kokoro:bm_george")?.name == "bm_george")
    #expect(manager.model(forVoiceID: "qwen:es-ES")?.model.id == QwenModels.id)
    #expect(manager.model(forVoiceID: "qwen-clone:local-reference")?.model.engine == .qwen)
    // A recording can be reused by both engines without colliding in the
    // narration cache or changing an older book's saved Ming voice ID.
    let recording = StudioVoiceStore.ClonedVoice(id: "local-reference", name: "My voice", language: "es-ES",
        transcript: "Una grabación de referencia.", durationS: 8, createdAt: Date(), origin: .recorded)
    #expect(recording.voiceID == "ming-clone:local-reference")
    #expect(ModelManager.qwenVoice(from: recording).id == "qwen-clone:local-reference")
    #expect(Set(ModelManager.qwenModel.voices.map(\.language)).count == 10)
    // Saved by builds where 40M Spanish voices were "phonon:<name>".
    #expect(manager.model(forVoiceID: "phonon:Lucía-Sol")?.model.id == "phonon-40m-es")
    // The same voice in two checkpoints stays two voices.
    let spanish = try #require(manager.models.first { $0.id == "phonon-40m-es" })
    let multilingual = try #require(manager.models.first { $0.id == "phonon-40m-multilingual" })
    #expect(Set(spanish.voices.map(\.id)).isDisjoint(with: multilingual.voices.map(\.id)))

    // The Voices screen lists every installed model; the reader keeps the selected one.
    let catalog = VoiceCatalog(defaults: defaults)
    func voice(_ id: String, model: String) -> VoiceCatalog.Voice {
        VoiceCatalog.Voice(id: id, name: id, language: "es-ES", languageName: "Spanish", quality: 3,
                           gender: nil, engineRaw: "phonon", modelID: model, modelName: model)
    }
    let selected = voice("phonon-40m-es:Alba", model: "phonon-40m-es")
    let other = voice("phonon-40m-multilingual:Alba", model: "phonon-40m-multilingual")
    catalog.setNeuralVoices([selected], installed: [selected, other])
    #expect(catalog.voices.contains { $0.id == selected.id })
    #expect(!catalog.voices.contains { $0.id == other.id })
    #expect(catalog.allInstalledVoices.contains { $0.id == other.id })
    #expect(catalog.voice(withID: other.id) != nil)
}

// MARK: - Space: compressed narration audio

@Test
func narrationCacheStoresCompressedAudioWithTheSameLength() async throws {
    let cache = NarrationAudioCache(root: FileManager.default.temporaryDirectory
        .appendingPathComponent("nodus-audio-\(UUID().uuidString)", isDirectory: true))
    let book = UUID()
    defer { Task { await cache.deleteBook(bookID: book) } }
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1))
    let frames: AVAudioFrameCount = 24_000 * 10
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
    buffer.frameLength = frames
    let channel = try #require(buffer.floatChannelData?[0])
    for index in 0..<Int(frames) {
        // A voice-like signal: a gliding tone with a syllable envelope.
        let time = Double(index) / 24_000
        channel[index] = Float(0.4 * sin(2 * .pi * (180 + 40 * sin(time)) * time) * abs(sin(.pi * time * 3)))
    }
    let words = [NarrationWordTiming(location: 0, length: 4, start: 0, end: 10)]

    let stored = await cache.save(bookID: book, key: "k", buffer: buffer, words: words)
    let pcmBytes = Int64(frames) * 4
    #expect(stored > 0)
    #expect(stored < pcmBytes / 8, "\(stored) bytes is not compressed (PCM would be \(pcmBytes))")

    let loaded = try #require(await cache.load(bookID: book, key: "k"))
    #expect(loaded.buffer.format.sampleRate == 24_000)
    // Word timings depend on the decoded length matching the original.
    #expect(abs(Int(loaded.buffer.frameLength) - Int(frames)) <= 24, "decoded \(loaded.buffer.frameLength) of \(frames) frames")
    #expect(loaded.words == words)
}

// MARK: - Space: deleting caches, books and models

@Test @MainActor
func deletingCachesBooksAndModelsFreesTheirFiles() async throws {
    // Narration audio: one book's cache goes, another's stays; "delete all" empties it.
    let cache = NarrationAudioCache(root: FileManager.default.temporaryDirectory
        .appendingPathComponent("nodus-audio-\(UUID().uuidString)", isDirectory: true))
    let kept = UUID(), removed = UUID()
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2_400))
    buffer.frameLength = 2_400
    for book in [kept, removed] {
        #expect(await cache.save(bookID: book, key: "k", buffer: buffer, words: []) > 0)
    }
    await cache.deleteBook(bookID: removed)
    #expect(await cache.bytes(for: removed) == 0)
    #expect(await cache.bytes(for: kept) > 0)
    await cache.deleteBook(bookID: kept)
    #expect(await cache.bytes(for: kept) == 0)

    // Deleting a book removes its document, cover and PDF reflow/OCR cache.
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }
    let result = await fixture.service.importFiles([url]) { _ in }
    let book = try #require(result.imported.first)
    let reflow = fixture.root.appendingPathComponent("Reflow/\(book.id.uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: reflow, withIntermediateDirectories: true)
    try Data("ocr".utf8).write(to: reflow.appendingPathComponent("manifest.json"))
    let document = fixture.fileStore.documentURL(for: book)
    let cover = fixture.fileStore.coverURL(for: book.coverFileName)
    #expect(FileManager.default.fileExists(atPath: document.path))
    fixture.service.delete(book)
    #expect(!FileManager.default.fileExists(atPath: document.path))
    #expect(!FileManager.default.fileExists(atPath: reflow.path))
    if let cover { #expect(!FileManager.default.fileExists(atPath: cover.path)) }

    // Deleting a model removes only its own folder.
    let suite = "nodus.tests.space.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let manager = ModelManager(voices: VoiceCatalog(defaults: defaults), defaults: defaults, discoverSystemVoices: false)
    let multilingual = try #require(manager.models.first { $0.id == ModelManager.phonon40MultilingualID })
    let folder = ModelManager.directory(forModelID: multilingual.id, engine: .phonon)
    let english = ModelManager.directory(forModelID: "phonon-31m-en", engine: .phonon)
    let englishExisted = FileManager.default.fileExists(atPath: english.path)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(repeating: 1, count: 1_000).write(to: folder.appendingPathComponent("model.bin"))
    manager.delete(multilingual)
    #expect(!FileManager.default.fileExists(atPath: folder.path))
    #expect(FileManager.default.fileExists(atPath: english.path) == englishExisted)
}

// MARK: - Voice engine memory

@Test @MainActor
func voiceEnginesAreReleasedOnlyWhenNarrationIsIdle() throws {
    let suite = "nodus.tests.engine-memory.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let manager = ModelManager(voices: VoiceCatalog(defaults: defaults), defaults: defaults, discoverSystemVoices: false)

    // Playing narration keeps its engine in memory.
    manager.setNarrationInUse(true)
    #expect(!manager.releaseEnginesIfIdle())
    // Once it stops, nothing holds the engine; it can be released.
    manager.setNarrationInUse(false)
    #expect(manager.releaseEnginesIfIdle())
    #expect(manager.loadedEngines.isEmpty)
    #expect(ModelManager.idleUnloadDelay <= .seconds(300))
}

// MARK: - Model downloads (opt-in: downloads about 500 MB)

/// End-to-end check of every downloadable engine on this machine: the same
/// install path as Settings › Voices & Models (Hugging Face download, hash
/// checks by the SDKs, Core ML load), then a real synthesis and the word
/// alignment that drives the read-along highlight. Opt in with
/// `TEST_RUNNER_NODUS_MODEL_DOWNLOAD_TESTS=1` (and preferably
/// `TEST_RUNNER_CFFIXED_USER_HOME=<scratch>` so models land outside the real
/// app container).
@Test(.enabled(if: ProcessInfo.processInfo.environment["NODUS_MODEL_DOWNLOAD_TESTS"] == "1"),
      .timeLimit(.minutes(40)))
@MainActor
func modelDownloadsSynthesizeAndAlignWithText() async throws {
    let suite = "nodus.tests.models.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let catalog = VoiceCatalog(defaults: defaults)
    let manager = ModelManager(voices: catalog, defaults: defaults, discoverSystemVoices: false)

    let sentence = "Call me Ishmael, and listen closely to every single word."
    var words: [NSRange] = []
    (sentence as NSString).enumerateSubstrings(in: NSRange(location: 0, length: (sentence as NSString).length),
                                               options: .byWords) { _, range, _, _ in words.append(range) }

    // Public models only; the gated 40M checkpoints have their own opt-in test.
    let downloadable = manager.models.filter { $0.isAvailable && !$0.requiresAcceptedLicense }
    #expect(!downloadable.isEmpty)
    for model in downloadable {
        if !manager.isInstalled(model) {
            manager.install(model)
            let deadline = Date().addingTimeInterval(30 * 60)
            while Date() < deadline {
                let state = manager.state(for: model)
                if state == .installed { break }
                if case .failed(let message) = state {
                    Issue.record("\(model.name) failed to install: \(message)")
                    break
                }
                try await Task.sleep(for: .seconds(2))
            }
        }
        #expect(manager.isInstalled(model), "\(model.name) should be installed")
        guard manager.isInstalled(model), let voice = model.voices.first else { continue }

        manager.selectModel(model)
        var voiceIDs = [voice.id]
        if model.engine == .kokoro {
            // The full catalogue, not only the starter voice: a British male
            // voice that is not in the hosted starter bundle.
            voiceIDs.append("kokoro:bm_george")
        }
        for voiceID in voiceIDs {
        let audio = try await manager.synthesize(sentence, voiceID: voiceID, engine: model.engine)
        let duration = Double(audio.samples.count) / audio.sampleRate
        #expect(duration > 1.5, "\(model.name) produced \(duration) s of audio")
        #expect(audio.samples.contains { abs($0) > 0.01 }, "\(model.name) produced silence")

        // The read-along highlight: one timing per word, in text order and in
        // time order, covering the generated audio.
        let timings = AudioWordAligner.align(text: sentence, samples: audio.samples, sampleRate: audio.sampleRate)
        #expect(timings.map { NSRange(location: $0.location, length: $0.length) } == words)
        #expect(zip(timings, timings.dropFirst()).allSatisfy { $0.start <= $1.start && $0.end <= $1.end })
        #expect(timings.first.map { $0.start >= 0 } == true)
        #expect(timings.last.map { abs($0.end - duration) < 0.05 } == true)
        }

        // Memory: idle narration releases the engine, and the next sentence
        // loads it again without user action.
        #expect(manager.loadedEngines.contains(model.engine))
        #expect(manager.releaseEnginesIfIdle())
        #expect(manager.loadedEngines.isEmpty)
        let reloaded = try await manager.synthesize(sentence, voiceID: voice.id, engine: model.engine)
        #expect(reloaded.samples.count > 0)
        #expect(manager.loadedEngines == [model.engine])
    }

    // Any installed model can be tried from the Voices screen, not only the
    // selected one: with one engine selected, a voice of the other still speaks.
    let installed = downloadable.filter { manager.isInstalled($0) }
    if let first = installed.first, let second = installed.dropFirst().first,
       let otherVoice = second.voices.first {
        manager.selectModel(first)
        let audio = try await manager.synthesize(sentence, voiceID: otherVoice.id, engine: second.engine)
        #expect(audio.samples.contains { abs($0) > 0.01 }, "\(second.name) did not speak while \(first.name) was selected")
        #expect(catalog.allInstalledVoices.contains { $0.id == otherVoice.id })
    }
}

/// Kokoro narrating Spanish with its three Spanish voices: the voice files are
/// downloaded and verified into an installed bundle, the text goes through
/// `SpanishG2P`, and the audio aligns with the words for the read-along
/// highlight. With `TEST_RUNNER_NODUS_KOKORO_ES_OUT=<folder>` the audio is also
/// written there as WAV, to be checked with a speech recognizer. Opt in with
/// `TEST_RUNNER_NODUS_MODEL_DOWNLOAD_TESTS=1` and a Kokoro bundle installed under
/// `TEST_RUNNER_CFFIXED_USER_HOME`.
@Test(.enabled(if: ProcessInfo.processInfo.environment["NODUS_MODEL_DOWNLOAD_TESTS"] == "1"),
      .timeLimit(.minutes(20)))
@MainActor
func kokoroNarratesSpanish() async throws {
    let suite = "nodus.tests.kokoro-es.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let catalog = VoiceCatalog(defaults: defaults)
    let manager = ModelManager(voices: catalog, defaults: defaults, discoverSystemVoices: false)
    let kokoro = try #require(manager.models.first { $0.engine == .kokoro })
    try #require(manager.isInstalled(kokoro), "Install Kokoro first (modelDownloadsSynthesizeAndAlignWithText)")
    _ = await ModelManager.installMissingKokoroVoices()
    manager.selectModel(kokoro)

    let spanishVoices = kokoro.voices.filter { $0.language == "es-ES" }
    #expect(spanishVoices.map(\.name) == ["Dora", "Alex", "Santa"])
    let sentences = [
        "En un lugar de la Mancha, de cuyo nombre no quiero acordarme, no ha mucho tiempo que vivía un hidalgo.",
        "La biblioteca abre a las nueve y media; el señor García llegó tarde porque llovía muchísimo.",
        "Cuando era niña, mi abuela me contaba historias sobre el pueblo donde había nacido.",
        "El tren salió de la estación con veinte minutos de retraso y nadie supo explicar por qué.",
        "¿Sabes cuántos libros has leído este año? Yo, sinceramente, he perdido la cuenta."
    ]
    let output = ProcessInfo.processInfo.environment["NODUS_KOKORO_ES_OUT"].map { URL(fileURLWithPath: $0) }
    for voice in spanishVoices {
        for (index, sentence) in sentences.enumerated() {
            let audio = try await manager.synthesize(sentence, voiceID: voice.id, engine: .kokoro)
            let duration = Double(audio.samples.count) / audio.sampleRate
            #expect(duration > 2.5 && duration < 20, "\(voice.name) produced \(duration) s for sentence \(index + 1)")
            #expect(audio.samples.contains { abs($0) > 0.01 }, "\(voice.name) produced silence")
            let timings = AudioWordAligner.align(text: sentence, samples: audio.samples, sampleRate: audio.sampleRate)
            var words = 0
            (sentence as NSString).enumerateSubstrings(in: NSRange(location: 0, length: (sentence as NSString).length),
                                                       options: .byWords) { _, _, _, _ in words += 1 }
            #expect(timings.count == words)
            if let output {
                let format = try #require(AVAudioFormat(standardFormatWithSampleRate: audio.sampleRate, channels: 1))
                let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format,
                                                           frameCapacity: AVAudioFrameCount(audio.samples.count)))
                buffer.frameLength = AVAudioFrameCount(audio.samples.count)
                audio.samples.withUnsafeBufferPointer { source in
                    buffer.floatChannelData![0].update(from: source.baseAddress!, count: audio.samples.count)
                }
                let url = output.appendingPathComponent("kokoro_\(voice.name.lowercased())_\(index + 1).wav")
                let file = try AVAudioFile(forWriting: url, settings: format.settings)
                try file.write(from: buffer)
            }
        }
    }
}

/// A Phonon 40M Spanish bundle converted on a Mac (see docs/MODEL_LICENSES.md):
/// installed through Install from file, selected, and narrating Spanish. Opt in
/// with `TEST_RUNNER_NODUS_PHONON40_ES_BUNDLE=<folder>`.
@Test(.enabled(if: ProcessInfo.processInfo.environment["NODUS_PHONON40_ES_BUNDLE"] != nil),
      .timeLimit(.minutes(10)))
@MainActor
func convertedPhonon40SpanishBundleNarratesSpanish() async throws {
    let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["NODUS_PHONON40_ES_BUNDLE"]))
    let suite = "nodus.tests.phonon40.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let manager = ModelManager(voices: VoiceCatalog(defaults: defaults), defaults: defaults, discoverSystemVoices: false)
    let model = try #require(manager.models.first { $0.id == ModelManager.phonon40SpanishID })
    #expect(!model.downloadable)

    await manager.installFromFolder(folder)
    #expect(manager.errorMessage == nil)
    #expect(manager.isInstalled(model))
    manager.selectModel(model)

    let sentence = "En un lugar de la Mancha, de cuyo nombre no quiero acordarme, vivía un hidalgo."
    let audio = try await manager.synthesize(sentence, voiceID: "phonon:Lucía-Sol", engine: .phonon)
    let duration = Double(audio.samples.count) / audio.sampleRate
    #expect(duration > 2, "produced \(duration) s")
    #expect(audio.samples.contains { abs($0) > 0.01 })
    let timings = AudioWordAligner.align(text: sentence, samples: audio.samples, sampleRate: audio.sampleRate)
    #expect(timings.count == 15)
    #expect(zip(timings, timings.dropFirst()).allSatisfy { $0.start <= $1.start })
    #expect(manager.loadedEngines == [.phonon])
}

/// The on-device path for the gated Phonon 40M checkpoints: download with a Hugging Face token
/// (read from the file named by `NODUS_HF_TOKEN_FILE`, never printed), verify, convert to Core ML
/// with PhononCore's exporter, then load and speak. Opt in with
/// `TEST_RUNNER_NODUS_HF_TOKEN_FILE=<path>`; downloads about 130 MB per model.
@Test(.enabled(if: ProcessInfo.processInfo.environment["NODUS_HF_TOKEN_FILE"] != nil),
      .timeLimit(.minutes(30)), .serialized,
      arguments: PhononOnDeviceConversion.specs.map(\.modelID))
func phonon40ConvertsOnDevice(modelID: String) async throws {
    let spec = try #require(PhononOnDeviceConversion.spec(forModelID: modelID))
    let tokenFile = try #require(ProcessInfo.processInfo.environment["NODUS_HF_TOKEN_FILE"])
    let token = try String(contentsOfFile: tokenFile, encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("phonon40-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let destination = root.appendingPathComponent(modelID)
    let work = root.appendingPathComponent("work")

    try await PhononOnDeviceConversion.run(spec, token: token, workDirectory: work, destination: destination) { _ in }

    #expect(!FileManager.default.fileExists(atPath: work.path), "downloaded weights are removed")
    #expect(PhononModels.isInstalled(at: destination))
    let languages = ModelManager.phononBundleLanguages(at: destination)
    let code = spec.voiceLanguages?.first ?? "es"
    let phonon = try await Phonon.load(models: destination, language: phononLanguage(code))
    #expect((PhononModels.sentenceTokens(at: destination) ?? 0) >= ModelManager.phononSentenceTokens)
    #expect(phonon.voices.count == spec.voices.count)

    // (voice, language, text): every language the bundle speaks gets a sentence.
    var checks: [(String, PhononTTS.Language, String)] = [
        (code == "es" ? "Alba" : try #require(spec.voices.first).name,
         phononLanguage(code), try #require(phononSampleSentences[code]))
    ]
    if spec.voiceLanguages == nil {
        #expect(Set(languages) == ["en", "es", "fr", "de", "pt"])
        let french = try #require(spec.voices.first { $0.language.hasPrefix("fr") })
        let english = try #require(spec.voices.first { $0.language.hasPrefix("en") })
        checks.append((french.name, .french, "Bonjour, ceci est un essai de lecture à voix haute."))
        checks.append((english.name, .english, "Hello, this is a read-aloud test."))
    } else {
        #expect(languages == [code])
    }
    for (voice, language, text) in checks {
        // Accented names (Noémie, Lucía-Sol) may be stored decomposed by the file system.
        let stored = try #require(phonon.voices.first { $0 == voice })
        try await phonon.setVoice(stored)
        try await phonon.setLanguage(language)
        let samples = try await phonon.synthesize(text)
        #expect(Double(samples.count) / Phonon.sampleRate > 1.2, "\(voice) produced too little audio")
        #expect(samples.contains { abs($0) > 0.01 })
    }
}

private func phononLanguage(_ code: String) -> PhononTTS.Language {
    PhononTTS.Language(rawValue: code) ?? .none
}

private let phononSampleSentences = [
    "es": "Hola, esto es una prueba de lectura en voz alta.",
    "fr": "Bonjour, ceci est un essai de lecture à voix haute.",
    "de": "Guten Tag, dies ist ein Test zum Vorlesen eines Buches.",
    "pt": "Bom dia, este é um teste de leitura em voz alta.",
    "it": "Buongiorno, questa è una prova di lettura ad alta voce.",
    "nl": "Goedemorgen, dit is een test om een boek voor te lezen.",
    "pl": "Dzień dobry, to jest próba czytania książki na głos.",
    "sv": "God morgon, det här är ett test av högläsning.",
    "no": "God morgen, dette er en test av høytlesning.",
    "fi": "Hyvää huomenta, tämä on ääneen lukemisen koe.",
    "ar": "صباح الخير، هذا اختبار للقراءة بصوت عال.",
    "hi": "नमस्ते, यह किताब को ज़ोर से पढ़ने की एक परीक्षा है।",
    "ja": "おはようございます。これは本を朗読するテストです。",
    "ko": "안녕하세요, 이것은 책을 소리 내어 읽는 시험입니다.",
]

/// Every language Gradium trained a checkpoint for is offered, pinned, with its own voices
/// and folder, and a bundle from disk goes to the model of its language.
@Test
@MainActor
func phonon40OffersEveryPublishedLanguage() throws {
    let codes = ["fr", "de", "pt", "it", "nl", "pl", "sv", "no", "fi", "ar", "hi", "ja", "ko"]
    #expect(PhononOnDeviceConversion.singleLanguage.map(\.modelID) == codes.map { "phonon-40m-\($0)" })
    let catalog = ModelManager.catalogModels
    var folders: Set<String> = []
    for code in codes + ["es"] {
        let id = "phonon-40m-\(code)"
        let spec = try #require(PhononOnDeviceConversion.spec(forModelID: id))
        #expect(spec.revision.count == 40)
        #expect(spec.checkpointFiles.map(\.path) == ["config.json", "tokenizer.json", "model.safetensors"])
        #expect((spec.checkpointFiles + spec.voices.map { .init(path: $0.file, bytes: $0.bytes, sha256: $0.sha256) })
            .allSatisfy { $0.bytes > 0 && $0.sha256.count == 64 })
        #expect(Set(spec.voices.map(\.name)).count == spec.voices.count)
        let model = try #require(catalog.first { $0.id == id })
        #expect(model.requiresAcceptedLicense)
        #expect(model.phononLanguage.rawValue == code)
        #expect(model.voices.count >= 5)
        #expect(model.voices.allSatisfy { VoiceCatalog.languageCode($0.language) == code })
        #expect(Set(model.metadata.languages.compactMap { VoiceCatalog.languageCode($0) }) == [code])
        #expect(ModelManager.phononModelID(forBundleLanguages: [code]) == id)
        folders.insert(ModelManager.directory(forModelID: id, engine: .phonon).lastPathComponent)
    }
    #expect(folders.count == 14)
    // Models installed by earlier builds stay where they are.
    #expect(ModelManager.directory(forModelID: "phonon-31m-en", engine: .phonon).lastPathComponent == "Phonon")
    #expect(folders.contains("Phonon-40m-es"))
    #expect(ModelManager.directory(forModelID: "phonon-40m-multilingual", engine: .phonon).lastPathComponent == "Phonon-40m-multilingual")
    #expect(ModelManager.phononModelID(forBundleLanguages: ["en"]) == "phonon-31m-en")
    #expect(ModelManager.phononModelID(forBundleLanguages: []) == "phonon-31m-en")
    #expect(ModelManager.phononModelID(forBundleLanguages: ["en", "fr"]) == "phonon-40m-multilingual")
}

/// The system names Norwegian `nb`; Phonon's voices say `no`.
@Test
@MainActor
func norwegianBooksMatchNorwegianVoices() {
    for code in ["no", "nb", "nn", "nb-NO", "no-NO"] { #expect(VoiceCatalog.languageCode(code) == "no") }
    #expect(VoiceCatalog.languageCode("nl-NL") == "nl")
}

/// The new narration languages end sentences with their own marks.
@Test
func sentencesSplitInEveryNarrationLanguage() {
    #expect(SentenceTokenizer.sentences(from: "彼は笑った。彼女は泣いた。本当？") == ["彼は笑った。", "彼女は泣いた。", "本当？"])
    #expect(SentenceTokenizer.sentences(from: "वह हँसा। वह रोई।") == ["वह हँसा।", "वह रोई।"])
    #expect(SentenceTokenizer.sentences(from: "هل جاء؟ نعم جاء.") == ["هل جاء؟", "نعم جاء."])
    #expect(SentenceTokenizer.sentences(from: "그는 웃었다. 그녀는 울었다.") == ["그는 웃었다.", "그녀는 울었다."])
}

@Test
func localStoreNeverUsesSwiftDataCloudKitOrTheAppGroup() {
    // Signed builds carry iCloud and App Group entitlements. With SwiftData's
    // `.automatic` defaults the store would try CloudKit mirroring (this schema
    // is incompatible, so the app could not open its library and crashed at
    // launch) and move into the shared group container.
    let configuration = Persistence.configuration()
    #expect(configuration.cloudKitContainerIdentifier == nil)
    #expect(configuration.groupAppContainerIdentifier == nil)
}

@Test
func storageCleanupFreesOnlyWhatTheRulesAllow() {
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    let day: TimeInterval = 24 * 60 * 60
    let mb: Int64 = 1_000_000
    func book(_ daysAgo: Double?, finished: Bool = false, audio: Int64 = 10 * mb, ocr: Int64 = 0)
        -> StorageJanitor.Candidate {
        StorageJanitor.Candidate(id: UUID(), lastOpened: daysAgo.map { now.addingTimeInterval(-$0 * day) },
                                 finished: finished, audioBytes: audio, ocrBytes: ocr)
    }
    let recent = book(2)
    let stale = book(31, ocr: 5 * mb)
    let finishedLastWeek = book(8, finished: true)
    let finishedYesterday = book(1, finished: true)
    let neverOpened = book(nil)
    let empty = book(400, audio: 0)
    let active = book(60)
    let all = [recent, stale, finishedLastWeek, finishedYesterday, neverOpened, empty, active]
    let policy = StorageJanitor.Policy()

    let freed = Set(StorageJanitor.plan(all, policy: policy, protected: [active.id], now: now))
    #expect(freed == [stale.id, finishedLastWeek.id, neverOpened.id])

    // "Never" and the finished toggle switch their rules off.
    let lenient = StorageJanitor.Policy(unusedDays: 0, deleteFinished: false)
    #expect(StorageJanitor.plan(all, policy: lenient, protected: [active.id], now: now).isEmpty)

    // Over the audio cap, the books opened longest ago go first; the protected
    // book counts towards the cap but is never deleted.
    let capped = StorageJanitor.Policy(unusedDays: 0, deleteFinished: false, audioCapBytes: 25 * mb)
    let older = book(20)
    let newer = book(3)
    let playing = book(90)
    let order = StorageJanitor.plan([newer, older, playing], policy: capped,
                                    protected: [playing.id], now: now)
    #expect(order == [older.id])
}

@Test
func interruptedModelConversionsAreRemoved() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("nodus-models-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let work = root.appendingPathComponent(".phonon-40m-es-conversion/checkpoint", isDirectory: true)
    let installed = root.appendingPathComponent("Phonon-40m-es", isDirectory: true)
    try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: installed, withIntermediateDirectories: true)
    try Data("weights".utf8).write(to: work.appendingPathComponent("model.safetensors"))
    try Data("{}".utf8).write(to: installed.appendingPathComponent("bundle.json"))

    #expect(ModelManager.removeInterruptedConversions(in: root) == 1)
    #expect(!FileManager.default.fileExists(atPath: work.deletingLastPathComponent().path))
    #expect(FileManager.default.fileExists(atPath: installed.appendingPathComponent("bundle.json").path))
}

/// Kokoro's Spanish voices were trained on espeak-ng phonemes (with misaki's
/// tie mapping). Every expected string below is espeak-ng 1.52 output for the
/// same text.
@Test(arguments: [
    ("Hola, ¿qué tal estás?", "ˈola, kˈe tˈal estˈas?"),
    ("En un lugar de la Mancha, de cuyo nombre no quiero acordarme.",
     "en ˈun luɣˈaɾ ðe la mˈanʧa, de kˈuʝo nˈombɾe nˈo kjˈeɾo ˌakoɾðˈaɾme."),
    ("La biblioteca abre a las nueve y media", "la βˌiβliotˈeka ˈaβɾe a las nwˈeβe i mˈeðja"),
    ("Rápidamente, desde el puente, vimos un hielo enorme y un huevo",
     "rˈapiðamˈente, dˌesðe el pwˈɛnte, bˈimos ˈun jˈelo enˈoɾme i ˈun wˈeβo"),
    ("Tengo un perro y una gata", "tˈɛŋɡo ˈum pˈero i ˈuna ɣˈata"),
    ("Muy bien", "mˈuj βjˈen"),
    ("Ruido, patria y lluvia", "ruˈiðo, pˈatɾia i ʎˈuβja"),
    ("Llueve en Gijón; el chico baila con agua, guerra, pingüino y Ximena",
     "ʎuˈeβe eŋ xixˈon; el ʧˈiko βˈIla kon ˈaɣwa, ɡˈera, pˌiŋɡuˈino i simˈena"),
    ("Cuidado con el rey", "kwiðˈaðo kon el rˈA"),
    ("Habéis llegado a Europa", "aβˈeis ʎeɣˈaðo a eʊɾˈopa"),
    ("Verdad", "beɾðˈad")
])
func spanishPhonemesFollowEspeak(text: String, expected: String) {
    #expect(SpanishG2P.phonemize(text) == expected)
}

@Test
func spanishNumbersAbbreviationsAndRomanNumeralsAreSpelledOut() {
    let numbers = SpanishG2P.phonemize("Llegó en 1605 con el 25%.")
    #expect(numbers.contains("mˈil sAsθjˈɛntos θˈinko"))
    #expect(numbers.contains("poɾ θjˈɛnto"))
    #expect(SpanishG2P.phonemize("El Sr. García") == "el seɲˈoɾ ɣaɾθˈia")
    #expect(SpanishG2P.phonemize("Capítulo IV") == "kapˈitulo kwˈatɾo")
    // A word that only looks like a numeral stays a word.
    #expect(SpanishTextNormalizer.romanNumerals(in: "MI casa") == "MI casa")
    #expect(SpanishTextNormalizer.romanValue("XIV") == 14)
    #expect(SpanishTextNormalizer.romanValue("IIII") == nil)
}

@Test
func kokoroSpanishPiecesFitTheModelAndKeepEveryWord() {
    let text = Array(repeating: "Frisaba la edad de nuestro hidalgo con los cincuenta años, era de complexión recia,",
                     count: 6).joined(separator: " ") + " seco de carnes y enjuto de rostro."
    let pieces = KokoroSpanish.pieces(of: text)
    #expect(pieces.count > 1)
    #expect(pieces.allSatisfy { $0.phonemes.count <= KokoroSpanish.maxPhonemes })
    let words = { (string: String) in string.split(whereSeparator: { !$0.isLetter }).map(String.init) }
    #expect(pieces.flatMap { words($0.text) } == words(text))
    #expect(KokoroSpanish.isSpanishVoice("ef_dora") && KokoroSpanish.isSpanishVoice("em_santa"))
    #expect(!KokoroSpanish.isSpanishVoice("af_heart"))
    #expect(ModelManager.kokoroVoices.filter { $0.language == "es-ES" }.map(\.id)
        == ["kokoro:ef_dora", "kokoro:em_alex", "kokoro:em_santa"])
}

@Test
func readerSearchIgnoresCaseAndAccentsAndStartsAtTheReadingPosition() {
    let chapters = ["La acción empieza.", "Otra ACCION aquí y otra acción allí."]
    let matches = ReaderSearch.matches(for: "accion", in: chapters)
    #expect(matches.map(\.chapterIndex) == [0, 1, 1])
    #expect(matches.map(\.range.location) == [3, 5, 24])
    #expect(ReaderSearch.matches(for: "  ", in: chapters).isEmpty)
    #expect(ReaderSearch.firstIndex(in: matches, fromChapter: 1, offset: 10) == 2)
    // Past the last match the search starts again from the first.
    #expect(ReaderSearch.firstIndex(in: matches, fromChapter: 1, offset: 30) == 0)
}

@Test @MainActor
func readerSearchStepsWrapAround() {
    let model = ReaderSearchModel()
    model.setMatches([ReaderSearchMatch(chapterIndex: 0, range: NSRange(location: 0, length: 1)),
                      ReaderSearchMatch(chapterIndex: 2, range: NSRange(location: 4, length: 1))],
                     startingAt: 1)
    #expect(model.rangesByChapter.keys.sorted() == [0, 2])
    model.next()
    #expect(model.current == 0)
    model.previous()
    #expect(model.current == 1)
    model.dismiss()
    #expect(!model.isPresented && model.count == 0 && model.currentMatch == nil)
}

@Test @MainActor
func manualReaderExplorationInvalidatesScrollsUntilExplicitResume() {
    let follow = ReaderFollowState()
    let original = follow.revision
    #expect(!follow.isSuspended)
    follow.suspend()
    #expect(follow.isSuspended && follow.revision != original)
    let searchJump = follow.revision
    // A second manual scroll must cancel even a newer explicit jump while
    // automatic following was already suspended by the search bar.
    follow.suspend()
    #expect(follow.isSuspended && follow.revision != searchJump)
    let cancelled = follow.revision
    follow.resume()
    #expect(!follow.isSuspended && follow.revision != cancelled)
}

@Test @MainActor
func delayedSearchCannotNavigateAfterManualExplorationOrReopening() {
    let search = ReaderSearchModel()
    search.isPresented = true
    search.query = "whale"
    let firstRun = search.navigationRevision
    #expect(search.canApplyResults(query: "whale", revision: firstRun))
    search.setMatches([ReaderSearchMatch(chapterIndex: 2, range: NSRange(location: 10, length: 5))], startingAt: 0)
    search.cancelPendingNavigation()
    #expect(!search.canApplyResults(query: "whale", revision: firstRun))
    #expect(search.currentMatch?.chapterIndex == 2) // Existing results stay usable.
    let secondRun = search.navigationRevision
    search.query = "Ishmael"
    #expect(!search.canApplyResults(query: "whale", revision: secondRun))
    search.dismiss()
    search.isPresented = true
    search.query = "whale"
    #expect(!search.canApplyResults(query: "whale", revision: secondRun))
    #expect(search.canApplyResults(query: "whale", revision: search.navigationRevision))
}

@Test @MainActor
func searchCanRevisitItsOnlyResultAfterManualScrolling() {
    let search = ReaderSearchModel()
    search.isPresented = true
    search.query = "whale"
    search.setMatches([ReaderSearchMatch(chapterIndex: 2, range: NSRange(location: 10, length: 5))], startingAt: 0)
    let request = search.resultNavigationID
    search.cancelPendingNavigation()
    #expect(!search.permitsResultNavigation)
    search.next()
    #expect(search.permitsResultNavigation && search.current == 0)
    #expect(search.resultNavigationID != request)
}

@Test
func sheetsOverTheReaderUseTheReaderThemeColours() {
    let dark = ReaderTheme.resolve(.dark, colorScheme: .dark)
    let palette = NodusPalette.reader(dark)
    #expect(palette.background == dark.background)
    #expect(palette.text == dark.text)
    #expect(palette.isDark)
    let sepia = NodusPalette.reader(ReaderTheme.resolve(.sepia, colorScheme: .light))
    #expect(sepia.background == NodusPalette.sepia.background)
    #expect(!sepia.isDark)
}

@Test(arguments: [
    "6ïQkq_’QXKXnXqnNK’%Q»»KMfKnóKï5¿K 2K5;»%KXnXqn7;jKïQXKXq’nXqn4—»qX— Nqï%_—nXqn,’%;XQ—’nXqnNK’%Q»»KMfK-nóKï5¿Kn",
    "ab202SyuóáuGsV aa if5(5df5396 Gᵒᵒᵒ S1 zy+0,n( +,9nI6+06,üy y°S1 +V2V,fn—3ff,gVn,.(3gy.V 4—»qX—LnHFHJ ,’%Kn%q’Q’nX—5%—_K»n’qn¿Kn_qK»Q”KX"
])
func garbledPDFTextLayersAreRecognised(text: String) {
    #expect(PDFPageText.isGarbled(text))
}

@Test(arguments: [
    "En un lugar de la Mancha, de cuyo nombre no quiero acordarme, no ha mucho tiempo que vivía un hidalgo.",
    "Table 3. Results (n = 120): 45.2% ± 3.1, p < 0.05; see Smith et al. (2019), pp. 12–14, and the NASA report.",
    "La tesis doctoral analiza el período 1936–1939 en el marco de la historiografía española contemporánea.",
    "Short"
])
func readablePDFTextLayersAreKept(text: String) {
    #expect(!PDFPageText.isGarbled(text))
}

/// A page that shows Spanish text drawn as an image, with a text layer of
/// garbage on top: what a PDF whose fonts have no Unicode map looks like to
/// PDFKit. Import, narration and Intelligent Reading must read the page.
@Test @MainActor
func pdfWithAGarbledTextLayerIsReadWithOCR() throws {
    let lines = ["En un lugar de la Mancha, de cuyo nombre",
                 "no quiero acordarme, no ha mucho tiempo",
                 "que vivía un hidalgo de los de lanza en",
                 "astillero, adarga antigua y galgo corredor."]
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("garbled-\(UUID().uuidString).pdf")
    defer { try? FileManager.default.removeItem(at: url) }
    try writeGarbledPDF(lines: lines, to: url)

    let pdf = try #require(PDFDocument(url: url))
    let page = try #require(pdf.page(at: 0))
    let layer = page.string ?? ""
    #expect(PDFPageText.isGarbled(layer), "The fixture's text layer should be garbage: \(layer)")
    let readable = PDFPageText.readableText(page: page, allowOCR: true) ?? ""
    #expect(readable.contains("Mancha") && readable.contains("hidalgo"), "OCR read: \(readable)")

    let extraction = try DocumentExtractor.extract(url: url, format: .pdf, completeText: true)
    let text = extraction.chapters.map(\.text).joined(separator: " ")
    #expect(text.contains("Mancha") && !text.contains("QXKX"))
    #expect(extraction.language.hasPrefix("es"))

    let root = FileManager.default.temporaryDirectory.appendingPathComponent("reflow-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = PDFReflowStore(fileStore: FileStore(root: root))
    let reflow = try PDFReflowExtractor.extract(url: url, bookID: UUID(), contentHash: "test", store: store)
    let reflowText = reflow.pages.flatMap(\.blocks).map(\.text).joined(separator: " ")
    #expect(reflow.usedOCR)
    #expect(reflowText.contains("Mancha") && !reflowText.contains("QXKX"), "Reflow read: \(reflowText)")
}

private func writeGarbledPDF(lines: [String], to url: URL) throws {
    var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
    // The visible text, rasterised so that it is not in the text layer.
    let scale: CGFloat = 2
    let bitmap = try #require(CGContext(data: nil, width: Int(mediaBox.width * scale),
                                        height: Int(mediaBox.height * scale), bitsPerComponent: 8,
                                        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    bitmap.setFillColor(CGColor(gray: 1, alpha: 1))
    bitmap.fill(CGRect(x: 0, y: 0, width: mediaBox.width * scale, height: mediaBox.height * scale))
    bitmap.scaleBy(x: scale, y: scale)
    let font = CTFontCreateWithName("Times New Roman" as CFString, 22, nil)
    for (index, line) in lines.enumerated() {
        let attributed = NSAttributedString(string: line, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
        ])
        bitmap.textPosition = CGPoint(x: 60, y: 700 - CGFloat(index) * 34)
        CTLineDraw(CTLineCreateWithAttributedString(attributed), bitmap)
    }
    let image = try #require(bitmap.makeImage())

    let pdf = try #require(CGContext(url as CFURL, mediaBox: &mediaBox, nil))
    pdf.beginPDFPage(nil)
    pdf.draw(image, in: mediaBox)
    // The text layer: invisible garbage where the words are drawn.
    pdf.setTextDrawingMode(.invisible)
    let garbage = ["6ïQkq_’QXKXnXqnNK’%Q»»KMfKnóKï5¿K", "2K5;»%KXnXqn7;jKïQXKXq’nXqn4—»qX—",
                   "Nqï%_—nXqn,’%;XQ—’nXqnNK’%Q»»KMfK", "nóKï5¿Kn ab202SyuóáuGsV if5(5df5396"]
    for (index, line) in garbage.enumerated() {
        let attributed = NSAttributedString(string: line, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font
        ])
        pdf.textPosition = CGPoint(x: 60, y: 700 - CGFloat(index) * 34)
        CTLineDraw(CTLineCreateWithAttributedString(attributed), pdf)
    }
    pdf.endPDFPage()
    pdf.closePDF()
}

/// How fast Kokoro runs on the CPU only, the only placement iOS allows while a
/// locked phone narrates in the background (no Metal). Opt in with
/// `TEST_RUNNER_NODUS_KOKORO_CPU_BENCH=1` and a Kokoro bundle installed under
/// `TEST_RUNNER_CFFIXED_USER_HOME`.
@Test(.enabled(if: ProcessInfo.processInfo.environment["NODUS_KOKORO_CPU_BENCH"] == "1"),
      .timeLimit(.minutes(10)))
func kokoroCPUOnlySpeed() async throws {
    let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("NodusReader/Models/Kokoro", isDirectory: true)
    let text = "It is a way I have of driving off the spleen and regulating the circulation, whenever I find myself growing grim about the mouth."
    for (name, policy) in [("default", KokoroComputePolicy.gistDefault), ("cpuOnly", KokoroComputePolicy.cpuOnly)] {
        let engine = try await KokoroTTS.load(resources: .directory(directory), computePolicy: policy)
        _ = try await engine.synthesize("Warm up.", voice: KokoroVoiceID("af_heart"))
        let start = Date()
        let audio = try await engine.synthesize(text, voice: KokoroVoiceID("af_heart"))
        let elapsed = Date().timeIntervalSince(start)
        print("KOKORO \(name): \(String(format: "%.2f", elapsed)) s for \(String(format: "%.2f", audio.durationSeconds)) s, RTF \(String(format: "%.2f", elapsed / audio.durationSeconds))")
        #expect(audio.durationSeconds > 3)
    }
}

/// Light text over a pastel highlight is unreadable; dark themes use each
/// colour's deep tone, translucent, instead.
@Test(arguments: AnnotationColor.allCases)
func highlightsStayReadableInDarkThemes(color: AnnotationColor) {
    let dark = color.pageFill(isDark: true)
    let light = color.pageFill(isDark: false)
    #expect(dark.hex == color.underlineHex && dark.alpha < 0.5)
    #expect(light.hex == color.fillHex)
    // Relative luminance of the deep tone stays well below the pastel's.
    func luminance(_ hex: UInt32) -> Double {
        let channels = [(hex >> 16) & 0xFF, (hex >> 8) & 0xFF, hex & 0xFF].map { Double($0) / 255 }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }
    #expect(luminance(dark.hex) < luminance(light.hex) - 0.2)
}

/// Recognised words carry the measured times; words heard differently ("9"
/// for "nueve") are placed between their matched neighbours.
@Test
func recognisedWordsTimeTheReadAlongHighlight() throws {
    let text = "La biblioteca abre a las nueve y media."
    let words = AudioWordAligner.words(in: text)
    let heard: [SpeechWordAligner.RecognizedWord] = [
        .init(text: "La", start: 0.20, end: 0.32), .init(text: "biblioteca", start: 0.32, end: 0.95),
        .init(text: "abre", start: 0.95, end: 1.25), .init(text: "a", start: 1.25, end: 1.32),
        .init(text: "las", start: 1.32, end: 1.50), .init(text: "9", start: 1.50, end: 1.80),
        .init(text: "y", start: 1.80, end: 1.88), .init(text: "media.", start: 1.88, end: 2.30)
    ]
    let timings = try #require(SpeechWordAligner.place(words: words, recognized: heard, duration: 2.5))
    #expect(timings.map(\.location) == words.map(\.range.location))
    #expect(timings[1].start == 0.32)            // biblioteca, matched
    #expect(timings[5].start == 1.50)            // nueve: between "las" and "y"
    #expect(timings[6].start == 1.80)            // y, matched
    #expect(timings.last?.end == 2.5)
    #expect(zip(timings, timings.dropFirst()).allSatisfy { $0.start <= $1.start })
    #expect(SpeechWordAligner.normalize("Acción,") == "accion")

    // Recognition that matches too little is not trusted.
    let wrong: [SpeechWordAligner.RecognizedWord] = [.init(text: "otra", start: 0, end: 1),
                                                      .init(text: "cosa", start: 1, end: 2)]
    #expect(SpeechWordAligner.place(words: words, recognized: wrong, duration: 2.5) == nil)
}

/// Words missing from Kokoro's English dictionary go through MisakiSwift's
/// fallback network, which runs on MLX — on the CPU since the background fix.
/// Opt in with `TEST_RUNNER_NODUS_MODEL_DOWNLOAD_TESTS=1` and Kokoro installed.
@Test(.enabled(if: ProcessInfo.processInfo.environment["NODUS_MODEL_DOWNLOAD_TESTS"] == "1"),
      .timeLimit(.minutes(5)))
@MainActor
func kokoroSpeaksWordsOutsideItsDictionary() async throws {
    let suite = "nodus.tests.kokoro-oov.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let manager = ModelManager(voices: VoiceCatalog(defaults: defaults), defaults: defaults, discoverSystemVoices: false)
    let kokoro = try #require(manager.models.first { $0.engine == .kokoro })
    try #require(manager.isInstalled(kokoro))
    manager.selectModel(kokoro)
    let audio = try await manager.synthesize("The glorptastic snarfblats zibbled past Vexmoor and Quindarel.",
                                             voiceID: "kokoro:af_heart", engine: .kokoro)
    #expect(Double(audio.samples.count) / audio.sampleRate > 2)
    #expect(audio.samples.contains { abs($0) > 0.01 })
}

/// Footnote reference marks, footnotes and a table of contents in a PDF with
/// a real text layer: the reflow keeps the body clean, sets the footnote
/// apart and keeps one contents entry per line; narration skips the footnote.
@Test @MainActor
func reflowKeepsFootnotesAndContentsApart() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("footnotes-\(UUID().uuidString).pdf")
    defer { try? FileManager.default.removeItem(at: url) }
    var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
    let pdf = try #require(CGContext(url as CFURL, mediaBox: &mediaBox, nil))
    func draw(_ runs: [(String, CGFloat)], at point: CGPoint) {
        let line = NSMutableAttributedString()
        for (text, size) in runs {
            line.append(NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Times New Roman" as CFString, size, nil)
            ]))
        }
        pdf.textPosition = point
        CTLineDraw(CTLineCreateWithAttributedString(line), pdf)
    }
    // Page 1: contents.
    pdf.beginPDFPage(nil)
    let entries = ["Introduction", "The early years", "Method and sources", "Results", "Discussion", "Conclusions"]
    for (index, entry) in entries.enumerated() {
        draw([("\(entry) .................................... \(index * 12 + 3)", 14)],
             at: CGPoint(x: 72, y: 700 - CGFloat(index) * 30))
    }
    pdf.endPDFPage()
    // Page 2: body with reference marks, and a footnote at the bottom.
    pdf.beginPDFPage(nil)
    let body = ["The archive was reorganised in the spring of that year,", "when the society moved to its new building",
                "and the collection was catalogued again by hand.", "Several boxes were lost during the move,",
                "although most letters survived in good condition."]
    for (index, text) in body.enumerated() {
        var runs: [(String, CGFloat)] = [(text, 14)]
        if index == 1 { runs = [("when the society", 14), ("12", 8), (" moved to its new building", 14)] }
        draw(runs, at: CGPoint(x: 72, y: 700 - CGFloat(index) * 22))
    }
    draw([("12 See the annual report of the society for that year, page 4.", 9)], at: CGPoint(x: 72, y: 90))
    pdf.endPDFPage()
    pdf.closePDF()

    let root = FileManager.default.temporaryDirectory.appendingPathComponent("reflow-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = PDFReflowStore(fileStore: FileStore(root: root))
    let reflow = try PDFReflowExtractor.extract(url: url, bookID: UUID(), contentHash: "test", store: store)

    let contents = reflow.pages[0].blocks
    #expect(contents.filter { $0.kind == .list }.count == entries.count)
    #expect(contents.first?.text == "Introduction · 3")

    let page = reflow.pages[1]
    let bodyText = page.blocks.filter { !$0.isHeaderFooter }.map(\.text).joined(separator: " ")
    #expect(bodyText.contains("when the society moved"), "Body: \(bodyText)")
    #expect(!bodyText.contains("annual report"))
    let footnote = try #require(page.blocks.first { $0.text.contains("annual report") })
    #expect(footnote.isHeaderFooter)
    // Narration reads the body, not the footnote, at the same offsets.
    let narration = page.narrationText
    #expect((narration as NSString).length == (page.canonicalLayout.text as NSString).length)
    #expect(narration.contains("moved to its new building") && !narration.contains("annual report"))

    #expect(PDFReflowExtractor.contentsEntry("Chapter 2. Sources .......... 41", onContentsPage: false)
        == "Chapter 2. Sources · 41")
    #expect(PDFReflowExtractor.contentsEntry("It happened in 1936", onContentsPage: false) == nil)
}

@Test("A Studio voice needs a clip of 3 to 30 seconds, its words and consent")
@MainActor
func mingVoiceStoreValidatesAndRoundTripsClips() throws {
    // About three characters a second, never fewer than twelve.
    #expect(StudioVoiceStore.minimumTranscriptCharacters(forDuration: 2) == 12)
    #expect(StudioVoiceStore.minimumTranscriptCharacters(forDuration: 10) == 30)

    // A 5 s tone at 22.05 kHz with half a second of silence on each side,
    // written as a file, comes back mono at 44.1 kHz with the silence trimmed.
    let rate = 22_050.0
    let silence = [Float](repeating: 0, count: Int(rate * 0.5))
    let tone = (0..<Int(rate * 5)).map { Float(sin(Double($0) * 2 * .pi * 220 / rate)) * 0.3 }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ming-test-\(UUID().uuidString).wav")
    defer { try? FileManager.default.removeItem(at: url) }
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
    let samples = silence + tone + silence
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)))
    buffer.frameLength = AVAudioFrameCount(samples.count)
    samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
    try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)

    let clip = try StudioVoiceStore.prepare(url: url)
    #expect(abs(clip.durationS - 5.3) < 0.1)
    #expect(abs(clip.samples.map(abs).max()! - 0.89) < 0.01)

    // Saving checks consent, then length, then the transcript.
    #expect(throws: StudioVoiceStore.StoreError.missingConsent) {
        try StudioVoiceStore.save(clip, name: "Test", language: "es-ES", transcript: String(repeating: "a", count: 40),
                                origin: .imported, consent: false)
    }
    #expect(throws: StudioVoiceStore.StoreError.tooShort) {
        try StudioVoiceStore.save(StudioVoiceStore.PreparedClip(samples: Array(clip.samples.prefix(44_100))), name: "Test",
                                language: "es-ES", transcript: String(repeating: "a", count: 40),
                                origin: .imported, consent: true)
    }
    #expect(throws: StudioVoiceStore.StoreError.transcriptTooShort(16)) {
        try StudioVoiceStore.save(clip, name: "Test", language: "es-ES", transcript: "test.wav",
                                origin: .imported, consent: true)
    }

    let saved = try StudioVoiceStore.save(clip, name: " Test voice ", language: "es-ES",
                                        transcript: "Una frase leída despacio, palabra por palabra.",
                                        origin: .recorded, consent: true)
    defer { StudioVoiceStore.delete(id: saved.id) }
    #expect(saved.name == "Test voice")
    #expect(saved.voiceID == "ming-clone:\(saved.id)")
    #expect(StudioVoiceStore.voices().contains { $0.id == saved.id && $0.origin == .recorded })
    let italian = try StudioVoiceStore.save(clip, name: "Italian test", language: "it-IT",
        transcript: String(repeating: "a", count: 40), origin: .imported, consent: true)
    defer { StudioVoiceStore.delete(id: italian.id) }
    let suite = "nodus.tests.studio-languages.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let manager = ModelManager(voices: VoiceCatalog(defaults: defaults), defaults: defaults, discoverSystemVoices: false)
    #expect(manager.studioReferences(for: .qwen).contains { $0.id == italian.id })
    #expect(!manager.studioReferences(for: .ming).contains { $0.id == italian.id })
    let reference = try StudioVoiceStore.reference(id: saved.id)
    #expect(reference.transcript == saved.transcript)
    #expect(abs(Double(reference.samples.count) / 44_100 - clip.durationS) < 0.05)

    StudioVoiceStore.delete(id: saved.id)
    #expect(!StudioVoiceStore.voices().contains { $0.id == saved.id })
    // The bundled CC0 voice cannot be deleted.
    StudioVoiceStore.delete(id: "es-dave")
    #expect(StudioVoiceStore.voices().contains { $0.id == "es-dave" && $0.isBundled })
}

@Test("Ming's built-in voices: 5 English and 101 Mandarin, each invocable and with a gender")
func mingBuiltinVoicesAreInvocable() {
    let voices = ModelManager.mingBuiltinVoices
    #expect(voices.count == 106)
    #expect(voices.filter { $0.language.hasPrefix("en") }.count == 5)
    #expect(voices.filter { $0.language == "zh-CN" }.count == 101)
    #expect(Set(voices.map(\.id)).count == voices.count)
    #expect(voices.allSatisfy { $0.id.hasPrefix("ming:") && $0.gender != nil && $0.engine == .ming })
    // A voice recorded with emotions answers only to a variant: the neutral one.
    #expect(voices.first { $0.name == "灵信远" }?.id == "ming:灵信远_中性")
    #expect(voices.first { $0.name == "灵小柔" }?.id == "ming:灵小柔")
}

// MARK: - Recaps and characters

@Test("The story starts at the first chapter heading followed by prose, after the licence and contents")
func storyTextSkipsFrontMatter() {
    let prose = String(repeating: "Ishmael walked along the quay and looked at the ships waiting in the harbour. ", count: 4)
    let front = """
    The Project Gutenberg eBook of Moby-Dick

    *** START OF THE PROJECT GUTENBERG EBOOK MOBY-DICK ***

    CONTENTS
    CHAPTER 1. Loomings.
    CHAPTER 2. The Carpet-Bag.
    CHAPTER 3. The Spouter-Inn.
    CHAPTER 4. The Counterpane.

    ETYMOLOGY. A pale usher, threadbare in coat, heart, body and brain, loved to dust his old grammars.
    """
    let body = "CHAPTER 1. Loomings.\n\n\(prose)\n\n\(prose)"
    let story = StoryText(chapters: [front, body])
    let start = story.text.substring(from: story.storyStart)
    #expect(start.hasPrefix("CHAPTER 1. Loomings.\n\nIshmael"))

    // Spanish and roman-numeral headings, and no heading at all.
    let spanish = StoryText(chapters: ["Índice\n\n-I-,\n\n-II-,\n\n-III-\n\n-I-\nPerdido\n\n\(prose)"])
    #expect(spanish.text.substring(from: spanish.storyStart).hasPrefix("-I-\nPerdido"))
    let plain = StoryText(chapters: [prose])
    #expect(plain.storyStart == 0)

    // The reader keeps headings as titles: the first chapter is found by its title.
    let titled = StoryText(chapters: ["Tasa. Testimonio de las erratas. El Rey.", "Sancho Panza y Rocinante, versos.", prose],
                           titles: ["por Miguel de Cervantes Saavedra", "Al libro", "Capítulo primero. Que trata de la condición del hidalgo"])
    #expect(titled.storyStart == titled.chapterStarts[2])
}

@Test("Passages cover the story in order, end at paragraph breaks and map back to chapters")
func storyTextPassagesAndOffsets() {
    let paragraph = String(repeating: "word ", count: 300)  // 1,500 characters
    let chapters = (0..<3).map { _ in Array(repeating: paragraph, count: 6).joined(separator: "\n") }
    let story = StoryText(chapters: chapters)
    #expect(story.passageStarts.first == story.storyStart)
    #expect(zip(story.passageStarts, story.passageStarts.dropFirst()).allSatisfy { $0 < $1 })
    for start in story.passageStarts.dropFirst() {
        #expect(story.text.character(at: start - 1) == 10)  // "\n"
        #expect(start - story.storyStart <= story.passageStarts.count * StoryText.passageLength)
    }
    let offset = story.offset(chapter: 2, characterOffset: 10)
    #expect(story.location(of: offset) == (2, 10))
    #expect(story.completePassages(before: 0) == 0)
    #expect(story.completePassages(before: story.length) == story.passageStarts.count)
}

@Test("Spellings of one character are grouped; titles alone and shared surnames are not characters")
func storyCharacterGrouping() {
    let found: [String: [Int]] = [
        "Starbuck": [10, 20, 30, 40], "Mr. Starbuck": [50, 60],
        "Don Quijote": [1, 2, 3], "don Quijote": [4, 5],
        "Queequeg": Array(100..<140), "Queequeg Pip": [150],
        "Mrs": [7, 8, 9],
        "Bennet": [11, 12], "Mr. Bennet": [13, 14, 15], "Mrs. Bennet": [16, 17, 18],
    ]
    let characters = StoryCharacterFinder.group(found)
    let byName = Dictionary(uniqueKeysWithValues: characters.map { ($0.name, $0) })
    #expect(byName["Starbuck"]?.mentions == 6)
    #expect(byName["Starbuck"]?.variants.contains("Mr. Starbuck") == true)
    #expect(byName["Don Quijote"]?.mentions == 5)
    // A one-off join of two names does not swallow a main character.
    #expect(byName["Queequeg"]?.mentions == 40)
    #expect(byName["Mrs"] == nil)
    #expect(byName["Bennet"] == nil)
    #expect(byName["Mr. Bennet"]?.mentions == 3 && byName["Mrs. Bennet"]?.mentions == 3)
    #expect(characters.first?.name == "Queequeg")
}

@Test("Background summaries spread out over the book before filling it in")
func storyRefinementOrder() {
    #expect(StoryAnswers.refinementOrder(0).isEmpty)
    let order = StoryAnswers.refinementOrder(10)
    #expect(order.sorted() == Array(0..<10))
    #expect(order.prefix(3) == [5, 2, 7])
    #expect(StoryAnswers.refinementOrder(1) == [0])
}

@Test("Saved summaries survive a language change but not a different text")
func storyCompanionCacheAdapts() {
    var cache = StoryCompanionCache(contentKey: "abc-100", language: "es")
    cache.digests = [0: "Ishmael went to sea.", 1: ""]
    cache.whereYouLeftOff = StoryRecapPart(position: 50, text: "Ishmael se embarcó.", createdAt: Date())
    #expect(cache.adapted(contentKey: "abc-100", language: "es") == cache)
    let english = cache.adapted(contentKey: "abc-100", language: "en")
    #expect(english.digests == cache.digests)
    #expect(english.whereYouLeftOff == nil)
    #expect(cache.adapted(contentKey: "other-100", language: "es").digests.isEmpty)
}

@Test("Model answers are cut to plain prose and to the sentences asked for")
func storyCompanionCleansAnswers() {
    let answer = "**Ahab** wanted revenge. He said so on deck.\n\n**Excerpts:**\n- one\n- two"
    #expect(StoryAnswers.plainText(answer) == "Ahab wanted revenge. He said so on deck.")
    #expect(StoryAnswers.plainText("They read *Don Quijote* aloud.") == "They read Don Quijote aloud.")
    #expect(StoryAnswers.plainText("Mr. Darcy arrived at Rosings. He was proud and") ==
            "Mr. Darcy arrived at Rosings.")
    #expect(StoryAnswers.firstSentences("Mr. Bennet laughed. Jane smiled. Lydia ran off.", 2) ==
            "Mr. Bennet laughed. Jane smiled.")
}

@Test("The reader learns how long a book went unread, once, ignoring the reader reopening it")
@MainActor
func libraryReportsReadingBreak() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let library = fixture.service
    let book = Book(title: "Break", author: "", format: .txt, fileName: "b.txt", relativePath: "b.txt", fileSize: 1, contentHash: "h")
    library.context.insert(book)
    book.lastPositionDate = Date().addingTimeInterval(-3 * 86_400)
    library.open(book)
    library.open(book)
    let gap = try #require(library.takeReadingBreak(for: book))
    #expect(gap > 2.9 * 86_400)
    #expect(library.takeReadingBreak(for: book) == nil)
}

@Test("Characters are found in English and Spanish text, only before the position")
func storyCharacterFinderFindsNames() {
    let english = Array(repeating: "Captain Ahab spoke to Starbuck on deck. Starbuck answered Ahab quietly while Stubb watched.", count: 4)
        .joined(separator: " ")
    let spanish = Array(repeating: "Don Quijote habló con Sancho Panza junto al camino. Sancho respondió a don Quijote con prudencia.", count: 4)
        .joined(separator: " ")
    let story = StoryText(chapters: [english, spanish])
    let all = StoryCharacterFinder.characters(in: story, upTo: story.length).map(\.name)
    #expect(all.contains { $0.contains("Starbuck") })
    #expect(all.contains { $0.contains("Sancho") })
    let early = StoryCharacterFinder.characters(in: story, upTo: (english as NSString).length).map(\.name)
    #expect(!early.contains { $0.contains("Sancho") })
}

// MARK: - Per-book pronunciation

@Test func pronunciationMatchesWholeNamesAndLongestPhrase() {
    let rules = [PronunciationRule(written: "Paul", spoken: "Pol"),
                 PronunciationRule(written: "Paul Smith", spoken: "Pol Smit"),
                 PronunciationRule(written: "Pol", spoken: "WRONG")]
    let result = PronunciationTransformer.prepare("Paul Smith met Paula, Paul and paul.", rules: rules)
    #expect(result.spoken == "Pol Smit met Paula, Pol and paul.")
    #expect(result.original == "Paul Smith met Paula, Paul and paul.")
}

@Test func pronunciationPreservesUnicodeAndAccents() {
    let result = PronunciationTransformer.prepare("😀 José y Jose y Jose\u{301}.", rules: [.init(written: "José", spoken: "Jo sé")])
    #expect(result.spoken == "😀 Jo sé y Jose y Jo sé.")
    #expect(result.spans.filter(\.replaced).map(\.original) == [NSRange(location: 3, length: 4), NSRange(location: 17, length: 5)])
}

@Test func pronunciationMapsSeveralSpokenWordsToOriginalName() throws {
    let prepared = PronunciationTransformer.prepare("Hi Hermione now", rules: [.init(written: "Hermione", spoken: "Her my oh nee")])
    let words = AudioWordAligner.words(in: prepared.spoken).enumerated().map { index, word in
        NarrationWordTiming(location: word.range.location, length: word.range.length, start: Double(index), end: Double(index + 1))
    }
    let projected = prepared.project(words)
    #expect(projected.count == 3)
    let name = try #require(projected.dropFirst().first)
    #expect(name.location == 3 && name.length == 8 && name.start == 1 && name.end == 5)
    #expect(projected.last?.location == 12)
    #expect(projected.last?.start == 5)
}

@Test func pronunciationCacheChangesOnlyForAffectedSentences() {
    let rules = [PronunciationRule(written: "Paul", spoken: "Pol")]
    #expect(PronunciationTransformer.prepare("Nothing changes.", rules: rules).signature.isEmpty)
    let a = PronunciationTransformer.prepare("Paul arrived.", rules: rules)
    let b = PronunciationTransformer.prepare("Paul arrived.", rules: [.init(written: "Paul", spoken: "Pohl")])
    #expect(!a.signature.isEmpty && a.signature != b.signature)
    // Equal spoken text with different source groupings must not share timing metadata.
    let combined = PronunciationTransformer.prepare("Paul Smith", rules: [.init(written: "Paul Smith", spoken: "Pol Smit")])
    let separate = PronunciationTransformer.prepare("Paul Smith", rules: rules + [.init(written: "Smith", spoken: "Smit")])
    #expect(combined.spoken == separate.spoken && combined.signature != separate.signature)
}

@Test @MainActor func pronunciationPersistsPerBookAndRemovesCleanly() throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let book = Book(title: "One", author: "", format: .txt, fileName: "one.txt", relativePath: "one.txt", fileSize: 1, contentHash: "one")
    let other = Book(title: "Two", author: "", format: .txt, fileName: "two.txt", relativePath: "two.txt", fileSize: 1, contentHash: "two")
    fixture.service.context.insert(book)
    fixture.service.context.insert(other)
    let rule = PronunciationRule(written: "Paul", spoken: "Pol")
    fixture.service.setPronunciations([rule], for: book)
    #expect(book.pronunciations == [rule])
    #expect(other.pronunciations.isEmpty)
    let decoded = try JSONDecoder().decode([PronunciationRule].self, from: Data(book.pronunciationsJSON.utf8))
    #expect(decoded == [rule])
    fixture.service.setPronunciations([], for: book)
    #expect(book.pronunciations.isEmpty)
    #expect(fixture.service.saveError == nil)
}

@Test func pronunciationLegacyLocatorStillDecodes() throws {
    let data = Data(#"{"chapterIndex":0,"sentenceOffset":0,"characterOffset":3,"sentenceText":"Paul arrived.","audioTime":1.5,"voiceID":"kokoro:af_heart"}"#.utf8)
    let position = try JSONDecoder().decode(NarrationPosition.self, from: data)
    #expect(position.audioKey == nil)
    #expect(position.characterOffset == 3)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["NODUS_PRONUNCIATION_AUDIO_TESTS"] == "1"), .timeLimit(.minutes(5)))
@MainActor
func pronunciationSynthesizesWithInstalledEngines() async throws {
    let suite = "nodus.tests.pronunciation.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let catalog = VoiceCatalog(defaults: defaults)
    let manager = ModelManager(voices: catalog, defaults: defaults, discoverSystemVoices: false)
    let installed = manager.models.filter { manager.isInstalled($0) }
    #expect(!installed.isEmpty, "This opt-in test needs preinstalled models; it never downloads them.")
    for model in installed {
        let voice = try #require(model.voices.first(where: { $0.language.hasPrefix("es") }) ?? model.voices.first)
        let source = voice.language.hasPrefix("es") ? "Hermione llegó a la biblioteca." : "Hermione arrived at the library."
        let prepared = PronunciationTransformer.prepare(source, rules: [.init(written: "Hermione", spoken: "Her my oh nee")])
        let audio = try await manager.synthesize(prepared.spoken, voiceID: voice.id, engine: model.engine)
        #expect(audio.samples.count > Int(audio.sampleRate))
        #expect(audio.samples.contains { abs($0) > 0.01 })
        let words = prepared.project(AudioWordAligner.align(text: prepared.spoken, samples: audio.samples, sampleRate: audio.sampleRate))
        #expect(words.first?.location == 0 && words.first?.length == 8)
        #expect(words.last.map { $0.location + $0.length <= (source as NSString).length } == true)
        print("PRONUNCIATION AUDIO: \(model.id), \(voice.id), \(Double(audio.samples.count) / audio.sampleRate) seconds")
        _ = manager.releaseEnginesIfIdle()
    }
}

#if os(macOS)
@Test @MainActor
func macReaderResolvesSuccessiveWordTargetsWithAnExistingSelection() throws {
    let view = ReaderMacTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 300))
    view.isEditable = false
    view.isSelectable = true
    view.textContainerInset = NSSize(width: 12, height: 8)
    let string = "📖 Call me Ishmael. Some years ago—never mind how long precisely—having little. The watery part of the world."
    let text = NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: 24)])
    view.textStorage?.setAttributedString(text)
    view.mapping = .block(base: 400, length: text.length)
    let layout = try #require(view.layoutManager)
    let container = try #require(view.textContainer)
    container.containerSize = NSSize(width: 580, height: 300)
    layout.ensureLayout(for: container)

    // Later clicks must resolve independently of a previous native selection,
    // across line wrapping, punctuation and UTF-16 surrogate pairs.
    for word in ["Ishmael", "precisely", "watery"] {
        view.setSelectedRange(NSRange(location: 0, length: text.length))
        let range = (string as NSString).range(of: word)
        let glyph = layout.glyphIndexForCharacter(at: range.location + 1)
        let bounds = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        let point = NSPoint(x: bounds.midX + view.textContainerOrigin.x,
                            y: bounds.midY + view.textContainerOrigin.y)
        #expect(view.narrationOffset(at: point) == 400 + range.location)
    }
    #expect(view.narrationOffset(at: NSPoint(x: 590, y: 290)) == nil)
}
#endif

#if os(macOS)
@Test @MainActor
func macReaderClicksSeekRepeatedlyWhileDragOnlySelects() async throws {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let view = ReaderMacTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 300))
    window.contentView = view // Hidden test window; never ordered on screen.
    view.isEditable = false
    view.isSelectable = true
    let text = NSAttributedString(string: "First second third.", attributes: [.font: NSFont.systemFont(ofSize: 24)])
    view.textStorage?.setAttributedString(text)
    view.mapping = .block(base: 0, length: text.length)
    let layout = try #require(view.layoutManager)
    let container = try #require(view.textContainer)
    container.containerSize = NSSize(width: 600, height: 300)
    layout.ensureLayout(for: container)
    var seeks: [Int] = []
    view.onWordTap = { seeks.append($0) }
    func point(_ index: Int) -> NSPoint {
        let glyph = layout.glyphIndexForCharacter(at: index)
        let rect = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        return view.convert(NSPoint(x: rect.midX + view.textContainerOrigin.x,
                                    y: rect.midY + view.textContainerOrigin.y), to: nil)
    }
    func event(_ type: NSEvent.EventType, _ point: NSPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                       timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: window.windowNumber, context: nil,
                                       eventNumber: 1, clickCount: 1, pressure: 1))
    }
    for index in [1, 7] {
        let location = point(index)
        view.mouseDown(with: try event(.leftMouseDown, location))
        view.mouseUp(with: try event(.leftMouseUp, location))
        try await Task.sleep(for: .seconds(NSEvent.doubleClickInterval + 0.1))
    }
    #expect(seeks == [0, 6], "A second click must seek again in the same text view")
    view.mouseDown(with: try event(.leftMouseDown, point(1)))
    view.mouseDragged(with: try event(.leftMouseDragged, point(14)))
    view.mouseUp(with: try event(.leftMouseUp, point(14)))
    try await Task.sleep(for: .seconds(NSEvent.doubleClickInterval + 0.1))
    #expect(seeks == [0, 6], "Dragging must not trigger another seek")
    #expect(view.selectedRange().length > 0)
}
#endif

@Test @MainActor
func immersiveSoundtrackStaysWithNarrationWhileAnotherReaderOpens() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let suite = "nodus.tests.immersive-owner.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let voices = VoiceCatalog(defaults: defaults)
    let models = ModelManager(voices: voices, defaults: defaults, discoverSystemVoices: false)
    let playback = PlaybackController(library: fixture.service, voices: voices, models: models, defaults: defaults)
    let controller = ImmersiveAudioController(
        preferences: ImmersiveAudioPreferences(defaults: defaults),
        library: ImmersiveAudioLibrary(catalog: nil, fileStore: fixture.fileStore),
        playback: playback, models: models,
        store: SceneMapStore(root: fixture.root.appendingPathComponent("scenes")))
    let firstURL = try SampleLibrary.makeEPUB(sampleSpec())
    var otherSpec = sampleSpec()
    otherSpec.title = "Another Book"
    let otherURL = try SampleLibrary.makeEPUB(otherSpec)
    defer {
        playback.stopAndClose()
        try? FileManager.default.removeItem(at: firstURL)
        try? FileManager.default.removeItem(at: otherURL)
    }
    let first = try #require(await fixture.service.importFiles([firstURL]) { _ in }.imported.first)
    let other = try #require(await fixture.service.importFiles([otherURL]) { _ in }.imported.first)
    controller.readerOpened(book: first, chapters: [])
    #expect(controller.bookID == first.id)
    // Prepare a narration session without starting an audio engine/model.
    // Even its paused/loading state must retain ownership of the soundtrack.
    await playback.start(book: first, mode: .read)
    playback.mode = .readAndListen
    controller.readerClosed(book: first)
    controller.readerOpened(book: other, chapters: [])
    controller.readerPosition(book: other, chapter: 1, offset: 50)
    #expect(controller.bookID == first.id, "Browsing must not replace the narrated book's soundtrack")
    controller.readerClosed(book: other)
    #expect(controller.bookID == first.id)
    controller.readerOpened(book: other, chapters: [])
    playback.stopAndClose()
    for _ in 0..<100 where controller.bookID != other.id { await Task.yield() }
    #expect(controller.bookID == other.id, "Closing narration returns atmosphere ownership to the open reader")
    controller.readerOpened(book: first, chapters: [])
    #expect(controller.bookID == first.id, "Without narration, silent reading still follows the open book")
    controller.readerClosed(book: first)
}

#if os(macOS)
@Test @MainActor
func macPlayerOpensTheNarratedBookAtItsExactCursorWithoutChangingTransport() async throws {
    let fixture = try Fixture()
    defer { fixture.cleanUp() }
    let suite = "nodus.tests.mac-player-open.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let voices = VoiceCatalog(defaults: defaults)
    let models = ModelManager(voices: voices, defaults: defaults, discoverSystemVoices: false)
    let playback = PlaybackController(library: fixture.service, voices: voices, models: models, defaults: defaults)
    let url = try SampleLibrary.makeEPUB(sampleSpec())
    defer { try? FileManager.default.removeItem(at: url) }
    let book = try #require(await fixture.service.importFiles([url]) { _ in }.imported.first)
    await playback.start(book: book, mode: .read)
    defer { playback.stopAndClose() }
    #expect(playback.seek(toChapter: 1, offset: 10))
    let navigation = NavigationModel()
    navigation.macReaderBookID = UUID() // Another document was open previously.
    let index = playback.currentIndex
    let mode = playback.mode
    navigation.openNarratedBook(using: playback)
    #expect(navigation.macReaderBookID == book.id)
    let cursor = try #require(playback.consumeReaderResume(for: book))
    #expect(cursor.chapterIndex == 1 && cursor.offset == 10)
    #expect(playback.currentIndex == index && playback.mode == mode && !playback.isPlaying)
    #expect(playback.consumeReaderResume(for: book) == nil, "The reader consumes the transfer only once")
}
#endif

/// A narrated "sentence" that is not one makes the voice close its intonation and
/// pause mid-sentence: abbreviations, initials and dialogue tags stay attached.
@Test
func sentencesKeepAbbreviationsInitialsAndDialogueTags() {
    #expect(SentenceTokenizer.sentences(from: "El Sr. García y el Dr. Pérez llegaron con D. Quijote a la venta.")
            == ["El Sr. García y el Dr. Pérez llegaron con D. Quijote a la venta."])
    #expect(SentenceTokenizer.sentences(from: "Mr. Harker met Dr. Seward at St. Mary's. It was late.")
            == ["Mr. Harker met Dr. Seward at St. Mary's.", "It was late."])
    #expect(SentenceTokenizer.sentences(from: "J. R. R. Tolkien wrote it. Then he left.")
            == ["J. R. R. Tolkien wrote it.", "Then he left."])
    #expect(SentenceTokenizer.sentences(from: "\"Is it you?\" he asked. \"Yes,\" said Mrs. Westenra.")
            == ["\"Is it you?\" he asked.", "\"Yes,\" said Mrs. Westenra."])
    #expect(SentenceTokenizer.sentences(from: "\"I don't know!\" cried Lucy. She wept.")
            == ["\"I don't know!\" cried Lucy.", "She wept."])
    // A name or "I" starts the tag with a capital (TestFlight, build 80).
    #expect(SentenceTokenizer.sentences(from: "“Wait!” Harry said. “Is it true?” I asked.")
            == ["“Wait!” Harry said.", "“Is it true?” I asked."])
    #expect(SentenceTokenizer.sentences(from: "\"Why?\" Mr. Smith asked. \"Who?\" the man said.")
            == ["\"Why?\" Mr. Smith asked.", "\"Who?\" the man said."])
    // A line break inside a sentence.
    #expect(SentenceTokenizer.sentences(from: "He walked down the long road\nand never looked back.")
            == ["He walked down the long road and never looked back."])
    // Real boundaries stay.
    #expect(SentenceTokenizer.sentences(from: "“Is it true?” Harry looked up.") == ["“Is it true?”", "Harry looked up."])
    #expect(SentenceTokenizer.sentences(from: "He walked down the road.\nand then\n\nnothing").count == 3)
    #expect(SentenceTokenizer.sentences(from: "The Boy Who\nLived").count == 2)
    // Real boundaries stay.
    #expect(SentenceTokenizer.sentences(from: "Chapter 1. The End") == ["Chapter 1.", "The End"])
    #expect(SentenceTokenizer.sentences(from: "—¡Válgame Dios! —dijo Sancho—. ¿No le dije yo?").count == 2)
}

@Test
func narratedSentencesSpeakLineBreaksAsSpaces() {
    let text = "He walked down the long road\nand never looked back. Then it rained."
    let sentences = PlaybackController.buildSentences(from: [ExtractedChapter(id: 0, title: "One", text: text)])
    #expect(sentences.map(\.text) == ["He walked down the long road and never looked back.", "Then it rained."])
    #expect(sentences[0].chapterLength == (sentences[0].text as NSString).length)
}


/// Phonon bundles exported for 48 tokens cut long sentences and pause where nothing asks for
/// it (TestFlight, build 80): they are offered an update; the current export is not.
@Test
func phononBundlesThatCutLongSentencesAreOfferedAnUpdate() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("phonon-bundle-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    func write(_ tokens: Int) throws {
        try Data(#"{"built": 1, "files": [], "prefill_len": \#(tokens)}"#.utf8)
            .write(to: folder.appendingPathComponent("bundle.json"))
    }
    #expect(!ModelManager.cutsLongSentences(at: folder), "Nothing installed")
    try write(48)
    #expect(ModelManager.cutsLongSentences(at: folder))
    try write(200)
    #expect(!ModelManager.cutsLongSentences(at: folder))
}
