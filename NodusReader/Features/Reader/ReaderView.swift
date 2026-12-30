// SPDX-License-Identifier: AGPL-3.0-only
import DesignSystem
import PDFKit
import SwiftData
import SwiftUI
#if os(macOS)
import AppKit
#endif

private enum ReaderContent {
    case loading
    case chapters([ExtractedChapter])
    case pdf(URL)
    case failed(String)
}

struct ReaderView: View {
    @Environment(LibraryService.self) private var library
    @Environment(ReaderPreferences.self) private var preferences
    @Environment(ThemeManager.self) private var themeManager
    @Environment(PlaybackController.self) private var playback
    @Environment(ImmersiveAudioController.self) private var immersive
    @Environment(CloudSyncService.self) private var sync
    @Environment(\.colorScheme) private var colorScheme
    #if os(macOS)
    @Environment(\.toggleLibrarySidebar) private var toggleLibrarySidebar
    @Environment(\.librarySidebarVisible) private var librarySidebarVisible
    #endif

    let book: Book
    private let onClose: () -> Void

    @State private var content: ReaderContent = .loading
    @State private var showSessionSheet = false
    @State private var pdfPageIndex: Int
    @State private var pdfPageCount = 0
    @State private var pdfJumpPage: Int?
    @State private var pdfMode: PDFReadingMode = .original
    @State private var pageIndex = 0
    @State private var navigationTarget: ReaderNavigationTarget?
    @State private var narrationReturnTarget: ReaderNavigationTarget?
    @State private var pageInfo = ReaderPageInfo()
    @State private var firstPageByChapter: [Int: Int] = [:]
    @State private var readerPages: [ReaderPage] = []
    @State private var pageStep = 1
    /// False until the reader moves away from the restored page. Restoring a
    /// position is not reading: it must not rewrite progress, and a document
    /// that fits on the first page must not become Finished just by opening.
    @State private var hasTurnedPage = false
    @State private var chromeVisible = true
    @State private var progressSaveTask: Task<Void, Never>?
    @State private var showContents = false
    @State private var showAppearance = false
    @State private var showAppearanceSheet = false
    @State private var showPlayer = false
    @State private var preparingNarration = false
    @State private var annotationDraft: ReaderAnnotationDraft?
    @State private var search = ReaderSearchModel()
    @State private var followState = ReaderFollowState()
    @State private var story = ReaderStoryModel()
    @State private var showStory = false
    @State private var storyTab: ReaderStoryTab = .recap
    @State private var showWelcomeRecap = false

    init(book: Book, onClose: @escaping () -> Void) {
        self.book = book
        self.onClose = onClose
        _pdfPageIndex = State(initialValue: max(book.locator.pageIndex ?? 0, 0))
        #if os(macOS) && DEBUG
        if MacScreenCapture.opensPDFInIntelligentReading { _pdfMode = State(initialValue: .intelligent) }
        #endif
    }

    private func closeReader() {
        onClose()
    }

    private var readerTheme: ReaderTheme {
        ReaderAppearanceResolver.theme(for: book, themeManager: themeManager, colorScheme: colorScheme)
    }

    /// The book's own typography when it has one, the global one otherwise.
    private var typography: ReaderTypography {
        ReaderAppearanceResolver.typography(for: book, preferences: preferences)
    }

    private var chapters: [ExtractedChapter] {
        if case .chapters(let chapters) = content { return chapters }
        return []
    }

    private var pdfURL: URL? {
        if case .pdf(let url) = content { return url }
        return nil
    }

    private var narrationActive: Bool {
        playback.activeBook?.id == book.id && playback.mode != .read
    }

    /// Read & Listen always follows the narration. A plain Listen session
    /// follows only when Auto-scroll while listening asks for it, so opening
    /// the reader from the player also keeps the spoken line in view.
    private var narrationFollowIntent: Bool {
        narrationActive && playback.isPlaying &&
            (playback.mode == .readAndListen || typography.autoScrollNarration)
    }

    /// The reader is locked to the spoken line: narration of this book in a
    /// mode that follows it, and no browsing, search or contents in the way.
    /// The Return to narration arrow shows it in the accent colour.
    private var followsNarrationNow: Bool {
        narrationActive && (playback.mode == .readAndListen || typography.autoScrollNarration) &&
            !followState.isSuspended && !search.isPresented && !showContents
    }

    /// Auto-scroll is a continuous vertical column, whatever flow the reader
    /// was using for silent reading.
    private var usesNarrationScrolling: Bool {
        narrationActive && typography.autoScrollNarration
    }

    private var paginationColumns: Int {
        #if os(macOS)
        2
        #else
        1
        #endif
    }

    private var pageBuildKey: String {
        let selection = ReaderAppearanceResolver.themeSelection(for: book, themeManager: themeManager)
        let custom = themeManager.customThemes.first { "custom:\($0.id.uuidString)" == selection }.map {
            "\($0.backgroundHex)-\($0.textHex)-\($0.accentHex)-\($0.isDark)"
        } ?? ""
        let type = typography
        return "\(book.id.uuidString)-\(selection)-\(custom)-\(colorScheme.hashValue)-\(type.fontScale)-\(type.lineSpacing)-\(type.margin)-\(type.justify)-\(type.useSerif)-\(type.weightIndex)-\(type.flow.rawValue)"
    }

    #if os(macOS)
    private var effectiveReadingFlow: ReadingFlow {
        if book.format == .pdf { return pdfMode == .original ? .paged : .scrollVertical }
        return usesNarrationScrolling ? .scrollVertical : typography.flow
    }

    private var keyboardNavigationEnabled: Bool {
        narrationReady && !search.isPresented && !showContents && !showAppearance &&
            !showAppearanceSheet && !showPlayer && !showStory && annotationDraft == nil
    }
    #endif

    var body: some View {
        let theme = readerTheme
        ZStack {
            theme.background.ignoresSafeArea()
            contentView(theme)
                #if os(macOS)
                // Reserve separate gutters: navigation must never cover words.
                .padding(.horizontal, effectiveReadingFlow == .paged ? 48 : 0)
                #endif
            #if os(macOS)
            if chromeVisible, !search.isPresented, effectiveReadingFlow == .paged, narrationReady {
                HStack {
                    pageNavigationButton(previous: true, theme: theme)
                    Spacer(minLength: 0)
                    pageNavigationButton(previous: false, theme: theme)
                }
                .padding(.horizontal, 2)
            }
            #endif
        }
        #if os(macOS)
        .background {
            MacReaderKeyboardNavigation(isEnabled: keyboardNavigationEnabled,
                                        flow: effectiveReadingFlow,
                                        canGoPrevious: canGoPreviousPage, canGoNext: canGoNextPage,
                                        onPrevious: { turnPage(by: -1) }, onNext: { turnPage(by: 1) },
                                        onManualNavigation: suspendNarrationFollow)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        #endif
        .safeAreaInset(edge: .top, spacing: 0) {
            if search.isPresented {
                ReaderSearchBar(model: search, theme: theme)
            } else if chromeVisible {
                topBar(theme)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if showWelcomeRecap {
                    ReaderWelcomeRecapCard(theme: theme, onOpen: {
                        showWelcomeRecap = false
                        openStory(.recap)
                    }, onDismiss: {
                        showWelcomeRecap = false
                    })
                }
                if chromeVisible {
                    bottomBar(theme)
                }
            }
        }
        // A keyboard (searching the book, or its chapters in the contents
        // sheet) covers the reader instead of resizing it. Ignored here, not
        // on the page alone: the bottom bar rode up with the keyboard and the
        // page shrank with it, so the whole book was laid out again when the
        // keyboard appeared and once more when it left.
        .ignoresSafeArea(.keyboard)
        .preferredColorScheme(theme.isDark ? .dark : .light)
        // Sheets and popovers presented from the reader use its colour scheme,
        // so they take the matching palette: never dark labels on a dark
        // panel, or light labels on a light list.
        .nodusPalette(theme.isDark ? .dark : .light)
        .tint((theme.isDark ? NodusPalette.dark : NodusPalette.light).accent)
        .animation(.easeInOut(duration: 0.2), value: chromeVisible)
        .animation(.easeInOut(duration: 0.25), value: showWelcomeRecap)
        .task {
            await load()
            #if os(macOS) && DEBUG
            if ProcessInfo.processInfo.arguments.contains("-NodusOpenSamplePlayer") {
                try? await Task.sleep(for: .seconds(2))
                openReaderPlayer()
            }
            #endif
        }
        .task(id: search.isPresented ? search.query : "") {
            await runSearch()
        }
        .onChange(of: search.resultNavigationID) { _, _ in
            guard search.isPresented, search.permitsResultNavigation,
                  let match = search.currentMatch, book.format != .pdf else { return }
            let target = ReaderNavigationTarget(chapterIndex: match.chapterIndex, characterOffset: match.range.location)
            narrationReturnTarget = target
            navigationTarget = target
        }
        .onDisappear {
            progressSaveTask?.cancel()
            saveProgress()
            story.stop()
            immersive.readerClosed(book: book)
        }
        .onChange(of: preferences.storyCompanion) { _, isOn in
            if !isOn {
                story.stop()
                showWelcomeRecap = false
            }
        }
        .onChange(of: pageInfo) { old, new in
            // Same pagination, different page: the reader turned a page (or
            // Read & Listen followed the narration). A new page count is a
            // repagination after a font, theme or window change.
            if old.pageCount > 0, old.pageCount == new.pageCount, old.pageIndex != new.pageIndex {
                hasTurnedPage = true
                // Visibility and pagination are not playback commands. Only
                // an explicit chapter choice or word tap may seek the audio.
            }
            updateStoryPosition()
            updateImmersivePosition()
            scheduleProgressSave()
        }
        .onChange(of: hasTurnedPage) { _, turned in
            if turned { showWelcomeRecap = false }
        }
        .onChange(of: pdfPageIndex) { old, new in
            // Pages restored while opening arrive before the page count.
            if pdfPageCount > 0, old != new { hasTurnedPage = true }
            updateStoryPosition()
            updateImmersivePosition()
            scheduleProgressSave()
        }
        .sheet(isPresented: $showSessionSheet) {
            SoundscapeSessionSheet(book: book, onStart: performReaderNarrationToggle)
                .readerPresentation(readerTheme)
        }
        .sheet(isPresented: $showContents) {
            ReaderNavigationSheet(
                book: book,
                chapters: chapters,
                pages: readerPages,
                pageIndex: book.format == .pdf ? pdfPageIndex : pageIndex,
                pdfURL: pdfURL,
                onNavigate: { target in
                    suspendNarrationFollow()
                    search.dismiss()
                    if book.format == .pdf {
                        if let offset = target.characterOffset {
                            // Notes live in Intelligent Reading; scroll to the
                            // highlighted line, not just the top of its page.
                            pdfMode = .intelligent
                            narrationReturnTarget = ReaderNavigationTarget(chapterIndex: target.chapterIndex,
                                                                           characterOffset: offset)
                        }
                        pdfJumpPage = target.chapterIndex
                        pdfPageIndex = target.chapterIndex
                    } else {
                        navigationTarget = target
                    }
                    seekReaderNarration(chapter: target.chapterIndex, offset: target.characterOffset,
                                        fraction: target.fraction)
                },
                onEditAnnotation: editAnnotation
            )
            .readerPresentation(readerTheme)
        }
        .sheet(isPresented: $showStory) {
            ReaderStorySheet(book: book, pageNumber: storyPageNumber, model: story, tab: $storyTab)
                .readerPresentation(readerTheme)
        }
        .sheet(isPresented: $showAppearanceSheet) {
            ReaderAppearanceSheet(book: book)
                .readerPresentation(readerTheme)
        }
        #if os(macOS)
        .macPlayerPresentation(isPresented: $showPlayer, palette: NodusPalette.reader(readerTheme),
                               onOpenReader: { _ in showPlaybackPosition() })
        #else
        .sheet(isPresented: $showPlayer) {
            PlayerView(onOpenReader: { _ in showPlaybackPosition() })
                .presentationDragIndicator(.hidden)
                .readerPresentation(readerTheme)
        }
        #endif
        .environment(\.readerFollowState, followState)
        .environment(\.readerManualNavigation, suspendNarrationFollow)
        .pronunciationHost(book: book)
        .sheet(item: $annotationDraft) { draft in
            AnnotationEditorSheet(book: book, draft: draft)
                .readerPresentation(readerTheme)
        }
        #if os(iOS)
        .statusBarHidden(true)
        #endif
    }

    // MARK: Content

    @ViewBuilder
    private func contentView(_ theme: ReaderTheme) -> some View {
        switch content {
        case .loading:
            loadingView(theme)
        case .chapters(let chapters):
            // The spoken word changes several times a second: only the pages
            // read it, so the reader's sheets, player and menus are not rebuilt
            // with every word.
            NarrationRangeReader(active: narrationActive) { narrationChapter, narrationSentence, narrationWord, narrationOffset in
            PaginatedReaderContent(
                book: book,
                chapters: chapters,
                style: ReaderPageStyle(theme: theme, typography: typography),
                theme: theme,
                typography: typography,
                buildKey: pageBuildKey,
                initialChapterIndex: max(book.locator.chapterIndex, 0),
                initialFraction: min(max(book.locator.scrollFraction, 0), 1),
                annotations: book.annotations,
                narrationChapterIndex: narrationChapter,
                narrationSentenceRange: narrationSentence,
                narrationWordRange: narrationWord,
                narrationOffset: narrationOffset,
                searchRanges: search.isPresented ? search.rangesByChapter : [:],
                currentSearchMatch: search.isPresented ? search.currentMatch : nil,
                columns: paginationColumns,
                followNarration: narrationFollowIntent &&
                    !followState.isSuspended && !search.isPresented && !showContents,
                usesNarrationScrolling: usesNarrationScrolling,
                onWordTap: { chapter, offset in startNarration(chapter: chapter, offset: offset) },
                onHighlight: { chapter, range, color in
                    presentAnnotation(chapter: chapter, range: range, color: color, note: false)
                },
                onNote: { chapter, range in
                    presentAnnotation(chapter: chapter, range: range, color: .yellow, note: true)
                },
                navigationTarget: $navigationTarget,
                narrationReturnTarget: $narrationReturnTarget,
                pageIndex: $pageIndex,
                pageInfo: $pageInfo,
                firstPageByChapter: $firstPageByChapter,
                pageStep: $pageStep,
                readerPages: $readerPages
            )
            }
        case .pdf(let url):
            PDFReaderContainer(
                book: book,
                url: url,
                theme: theme,
                pdfPageIndex: $pdfPageIndex,
                pdfPageCount: $pdfPageCount,
                jumpToPage: $pdfJumpPage,
                mode: $pdfMode,
                narrationReturnTarget: $narrationReturnTarget,
                search: search,
                onStartNarration: { page, offset in startNarration(chapter: page, offset: offset) },
                onAnnotate: { page, range, quote, color in
                    presentPDFAnnotation(page: page, range: range, quote: quote, color: color)
                }
            )
        case .failed(let message):
            failureView(message, theme: theme)
        }
    }

    private func loadingView(_ theme: ReaderTheme) -> some View {
        VStack(spacing: 14) {
            ProgressView().tint(theme.accent)
            Text("Opening \(book.title)…")
                .font(.footnote)
                .foregroundStyle(theme.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func failureView(_ message: String, theme: ReaderTheme) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 26))
                .foregroundStyle(theme.accent)
            Text("This document could not be opened")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(theme.text)
            Text(message)
                .font(.footnote)
                .foregroundStyle(theme.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            Button("Close") { closeReader() }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(theme.accent)
                .nodusTextButtonStyle()
            Button("Try Again") {
                content = .loading
                Task { await load() }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(theme.muted)
            .nodusTextButtonStyle()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Recap and characters

    /// Recaps need Apple Intelligence and the setting on; on other devices
    /// the reader shows nothing of them.
    private var storyAvailable: Bool {
        preferences.storyCompanion && StoryCompanionAvailability.current == .available
    }

    private func openStory(_ tab: ReaderStoryTab) {
        storyTab = tab
        showStory = true
        if book.format == .pdf {
            Task { await story.configureIfNeeded(book: book) }
        }
    }

    /// Sets the recap model up once the chapters are in, and offers a recap
    /// when the book was last read a while ago.
    private func prepareStory(chapters: [ExtractedChapter]) async {
        let readingBreak = library.takeReadingBreak(for: book)
        guard storyAvailable else { return }
        let locator = book.locator
        let chapterIndex = min(max(locator.chapterIndex, 0), chapters.count - 1)
        let length = (chapters[chapterIndex].text as NSString).length
        story.updatePosition(chapter: chapterIndex, offset: Int(Double(length) * min(max(locator.scrollFraction, 0), 1)))
        await story.configure(book: book, chapters: chapters)
        updateStoryPosition()
        if preferences.recapAfterBreak, let readingBreak, readingBreak >= ReaderPreferences.recapBreak,
           !hasTurnedPage, story.hasReadEnough {
            story.loadRecap(includingStory: false)
            showWelcomeRecap = true
        }
        #if DEBUG
        if let tab = StoryCompanionDebug.initialTab {
            try? await Task.sleep(for: .seconds(1))
            openStory(tab)
        }
        #endif
    }

    /// Pages as the reader numbers them; a PDF's chapters are its pages.
    private func storyPageNumber(chapter: Int, offset: Int) -> Int? {
        if book.format == .pdf { return chapter + 1 }
        // A very long book has no book-wide page numbers.
        guard !pageInfo.isPartial else { return nil }
        return readerPages.firstIndex {
            $0.chapterIndex == chapter && offset >= $0.chapterStartOffset && offset < max($0.chapterEndOffset, $0.chapterStartOffset + 1)
        }.map { $0 + 1 }
    }

    /// The end of the last page on screen: what the reader has in front of
    /// them is not a spoiler.
    private func updateStoryPosition() {
        guard storyAvailable else { return }
        if book.format == .pdf {
            story.updatePosition(chapter: pdfPageIndex, offset: Int.max / 2)
            return
        }
        guard !readerPages.isEmpty, readerPages.indices.contains(pageIndex) else { return }
        let last = readerPages[min(pageIndex + max(pageStep, 1) - 1, readerPages.count - 1)]
        story.updatePosition(chapter: last.chapterIndex, offset: last.chapterEndOffset)
    }

    /// The middle of the spread on screen, for Immersive Audio during silent
    /// reading (narration, when playing, gives its own position).
    private func updateImmersivePosition() {
        if book.format == .pdf {
            immersive.readerPosition(book: book, chapter: pdfPageIndex, offset: 0)
            return
        }
        guard !readerPages.isEmpty, readerPages.indices.contains(pageIndex) else { return }
        let first = readerPages[pageIndex]
        let last = readerPages[min(pageIndex + max(pageStep, 1) - 1, readerPages.count - 1)]
        let offset = first.chapterIndex == last.chapterIndex
            ? (first.chapterStartOffset + last.chapterEndOffset) / 2 : first.chapterStartOffset
        immersive.readerPosition(book: book, chapter: first.chapterIndex, offset: offset)
    }

    // MARK: Search

    private func openSearch() {
        // PDFKit searches the original pages; the reflow view runs the same
        // query over its page text, so the current PDF mode is preserved.
        suspendNarrationFollow()
        search.isPresented = true
    }

    private func suspendNarrationFollow() {
        // Scrolling by hand: an AI soundscape being composed yields the GPU for a moment.
        immersive.userInteracted()
        if narrationActive && (playback.mode == .readAndListen || typography.autoScrollNarration) {
            followState.suspend()
        } else {
            // Browsing before the first Listen must not disable that future
            // session, but still cancels any pending visual navigation.
            followState.invalidateScrolls()
        }
        search.cancelPendingNavigation()
        navigationTarget = nil
        narrationReturnTarget = nil
        pdfJumpPage = nil
    }

    /// Finds the query in the chapters, off the main thread and a moment after
    /// the last keystroke. PDFs are searched by PDFKit in the page view.
    private func runSearch() async {
        guard search.isPresented, book.format != .pdf else { return }
        let query = search.query
        let revision = search.navigationRevision
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            search.setMatches([], startingAt: nil)
            search.isSearching = false
            return
        }
        search.isSearching = true
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled, search.canApplyResults(query: query, revision: revision) else { return }
        let texts = chapters.map(\.text)
        let matches = await Task.detached(priority: .userInitiated) {
            ReaderSearch.matches(for: query, in: texts)
        }.value
        guard !Task.isCancelled, search.canApplyResults(query: query, revision: revision) else { return }
        let offset = readerPages.indices.contains(pageIndex) ? readerPages[pageIndex].chapterStartOffset : 0
        search.setMatches(matches, startingAt: ReaderSearch.firstIndex(in: matches,
                                                                        fromChapter: pageInfo.chapterIndex,
                                                                        offset: offset))
        search.isSearching = false
    }

    // MARK: Bars

    private func topBar(_ theme: ReaderTheme) -> some View {
        HStack(spacing: 2) {
            #if os(macOS)
            if let toggleLibrarySidebar {
                Button(action: toggleLibrarySidebar) {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 16))
                        .foregroundStyle(librarySidebarVisible ? theme.accent : theme.text)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .help(librarySidebarVisible ? "Hide sidebar (⌃⌘S)" : "Show sidebar (⌃⌘S)")
                .accessibilityLabel(librarySidebarVisible ? "Hide sidebar" : "Show sidebar")
            }
            #endif

            Button {
                closeReader()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(theme.text)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to library")

            Spacer(minLength: 2)

            VStack(spacing: 1) {
                Text(book.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                Text(currentChapterLabel)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.muted)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 2)

            Button {
                openSearch()
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17))
                    .foregroundStyle(theme.text)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("f", modifiers: .command)
            .accessibilityLabel("Search in book")
            .accessibilityIdentifier("ReaderSearchButton")

            if storyAvailable {
                Button {
                    openStory(.recap)
                } label: {
                    Image(systemName: "text.book.closed")
                        .font(.system(size: 17))
                        .foregroundStyle(theme.text)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Recap and characters")
                .accessibilityIdentifier("ReaderStoryButton")
            }

            Button {
                suspendNarrationFollow()
                search.dismiss()
                showContents = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 17))
                    .foregroundStyle(theme.text)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Contents, bookmarks and notes")

            Button {
                toggleBookmark()
            } label: {
                Image(systemName: isCurrentPageBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 17))
                    .foregroundStyle(isCurrentPageBookmarked ? theme.accent : theme.text)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("d", modifiers: .command)
            .accessibilityLabel(isCurrentPageBookmarked ? "Remove bookmark from this page" : "Bookmark this page")

            Button {
                showAppearance = true
            } label: {
                Text("Aa")
                    .font(.system(size: 18, design: .serif))
                    .foregroundStyle(theme.text)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Appearance and typography")
            .popover(isPresented: $showAppearance, arrowEdge: .top) {
                ReaderAppearancePopover(book: book, readerTheme: theme) {
                    showAppearance = false
                    // Present the sheet once the popover has gone.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(350))
                        showAppearanceSheet = true
                    }
                }
                .readerPresentation(theme)
                #if os(iOS)
                .presentationCompactAdaptation(.popover)
                #endif
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 44)
        .background(theme.background)
        .overlay(alignment: .bottom) {
            Rectangle().fill(theme.line).frame(height: 0.5)
        }
    }

    #if os(macOS)
    private func pageNavigationButton(previous: Bool, theme: ReaderTheme) -> some View {
        let enabled = previous ? canGoPreviousPage : canGoNextPage
        let title: LocalizedStringKey = previous ? "Previous page" : "Next page"
        return Button { turnPage(by: previous ? -1 : 1) } label: {
            Image(systemName: previous ? "chevron.left" : "chevron.right")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.text)
                .frame(width: 44, height: 56)
                .background(theme.background.opacity(0.96), in: Capsule())
                .overlay(Capsule().stroke(theme.line, lineWidth: 1))
                .opacity(enabled ? 1 : 0.3)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
        .accessibilityIdentifier(previous ? "ReaderPreviousPage" : "ReaderNextPage")
        .help(title)
    }
    #endif

    private func bottomBar(_ theme: ReaderTheme) -> some View {
        VStack(spacing: 8) {
            ReaderNarrationCapsule(book: book, theme: theme,
                                   isReady: narrationReady, isPreparing: preparingNarration,
                                   isFollowing: followsNarrationNow,
                                   canGoPreviousPage: canGoPreviousPage,
                                   canGoNextPage: canGoNextPage,
                                   onPreviousPage: { turnPage(by: -1) },
                                   onNextPage: { turnPage(by: 1) },
                                   onPlay: toggleReaderNarration,
                                   onOpenPlayer: openReaderPlayer,
                                   onReturnToNarration: showPlaybackPosition)
                // A floating capsule, not a full-width bar, in a wide window.
                .frame(maxWidth: 640)

            Text(progressLine)
                .font(.system(size: 11))
                .foregroundStyle(theme.muted)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
        // The capsule is capped; the bar and its separator span the window.
        .frame(maxWidth: .infinity)
        .background(theme.background)
        .overlay(alignment: .top) {
            Rectangle().fill(theme.line).frame(height: 0.5)
        }
    }

    // MARK: Load and save

    private var narrationReady: Bool {
        if book.format == .pdf { return pdfPageCount > 0 && pdfURL != nil }
        return readerPages.indices.contains(pageIndex)
    }

    private var readerShowsPlaybackPosition: Bool {
        guard playback.activeBook?.id == book.id else { return false }
        if book.format == .pdf {
            return playback.chapters.indices.contains(playback.chapterIndex) &&
                playback.chapters[playback.chapterIndex].id == pdfPageIndex
        }
        guard readerPages.indices.contains(pageIndex), let offset = playback.currentChapterOffset else { return false }
        let page = readerPages[pageIndex]
        return page.chapterIndex == playback.chapterIndex &&
            offset >= page.chapterStartOffset && offset < max(page.chapterEndOffset, page.chapterStartOffset + 1)
    }

    private func toggleReaderNarration() {
        // Starting a session with AI soundscapes: offer to compose its music first.
        if !(playback.activeBook?.id == book.id && playback.isPlaying), immersive.offersSession(for: book) {
            showSessionSheet = true
            return
        }
        performReaderNarrationToggle()
    }

    private func performReaderNarrationToggle() {
        if playback.activeBook?.id == book.id, playback.isPlaying {
            playback.pause()
        } else if playback.activeBook?.id == book.id,
                  playback.narrationFinished || readerShowsPlaybackPosition || book.locator.narrationPosition != nil {
            if playback.narrationFinished, book.format == .pdf { pdfMode = .intelligent }
            // Play is an explicit request to follow the narration again after
            // the reader browsed away from it.
            followState.resume()
            playback.setMode(.readAndListen)
        } else {
            prepareReaderNarration(openPlayer: false)
        }
    }

    private func seekReaderNarration(chapter: Int, offset: Int?, fraction: Double = 0) {
        guard playback.activeBook?.id == book.id else { return }
        playback.seek(toChapter: chapter, offset: offset, fraction: fraction)
    }

    private func openReaderPlayer() {
        if playback.activeBook?.id == book.id {
            showPlayer = true
        } else {
            prepareReaderNarration(openPlayer: true)
        }
    }

    /// Prepare only after an explicit action; simply opening a book keeps
    /// other audio untouched. Restore a saved pause unless the user has
    /// deliberately navigated elsewhere; otherwise start on the visible page.
    private func prepareReaderNarration(openPlayer: Bool) {
        guard narrationReady, !preparingNarration else { return }
        let chapter: Int
        let offset: Int
        if book.format == .pdf {
            chapter = pdfPageIndex
            offset = 0
        } else {
            let page = readerPages[pageIndex]
            chapter = page.chapterIndex
            offset = page.chapterStartOffset
        }
        preparingNarration = true
        // A new explicit start always follows again, even if a previous
        // session was left suspended by manual browsing.
        followState.resume()
        let resumesSavedPosition = !hasTurnedPage && book.locator.narrationPosition != nil
        Task { @MainActor in
            defer { preparingNarration = false }
            if book.format == .pdf, !openPlayer { pdfMode = .intelligent }
            await playback.start(book: book, mode: openPlayer ? .read : .readAndListen,
                                 startingChapterIndex: resumesSavedPosition ? nil : chapter,
                                 startingChapterOffset: resumesSavedPosition ? nil : offset)
            if openPlayer || playback.errorMessage != nil { showPlayer = true }
        }
    }

    private func load() async {
        let localURL = library.fileStore.documentURL(for: book)
        if !FileManager.default.fileExists(atPath: localURL.path) {
            if sync.isEnabled {
                await sync.download(book)
            }
            guard FileManager.default.fileExists(atPath: localURL.path) else {
                let hint = sync.isEnabled
                    ? (sync.downloadError ?? String(localized: "The document could not be downloaded from iCloud."))
                    : String(localized: "This book is stored in iCloud. Enable iCloud sync in Settings to download it on this device.")
                content = .failed(hint)
                return
            }
        }
        // Only a document that can actually be read becomes "in progress" and
        // the Home Continue card; a failed iCloud download must not.
        library.open(book)
        Task { await library.refreshExtractedTextIfNeeded(book) }

        if book.format == .pdf {
            // Counted from the file, not from the PDFKit view: a PDF reopened
            // in Intelligent Reading never creates that view, and the reader
            // stayed on "Loading PDF…" with narration disabled.
            let pageCount = await Task.detached(priority: .userInitiated) {
                PDFDocument(url: localURL)?.pageCount ?? 0
            }.value
            restorePlaybackPosition()
            if pageCount > 0 {
                pdfPageIndex = min(pdfPageIndex, pageCount - 1)
                pdfPageCount = pageCount
            }
            content = .pdf(localURL)
            immersive.readerOpened(book: book, chapters: nil)
            updateImmersivePosition()
            return
        }

        do {
            let loaded = try await BookTextLoader.loadChapters(for: book, fileStore: library.fileStore)
            guard !loaded.isEmpty else {
                content = .failed(String(localized: "This document does not contain readable text."))
                return
            }
            library.refreshChapterTitlesIfNeeded(book, chapters: loaded)
            restorePlaybackPosition()
            content = .chapters(loaded)
            immersive.readerOpened(book: book, chapters: loaded)
            await prepareStory(chapters: loaded)
        } catch {
            content = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    /// Saved once the reader settles: a database save on every turn lands
    /// right as the next curl starts and makes it stutter, and a scrolled PDF
    /// reports every page it passes.
    private func scheduleProgressSave() {
        progressSaveTask?.cancel()
        progressSaveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            saveProgress()
        }
    }

    private func saveProgress() {
        // Read & Listen uses the audio position; a delayed page update must
        // not replace it with an older visual position when closing a sheet.
        if playback.activeBook?.id == book.id, playback.mode == .readAndListen, playback.isPlaying { return }
        switch content {
        case .chapters(let chapters):
            guard hasTurnedPage, pageInfo.pageCount > 0, !chapters.isEmpty else { return }
            let chapterFraction = pageInfo.pagesInChapter > 1
                ? Double(pageInfo.pageIndexInChapter) / Double(pageInfo.pagesInChapter - 1)
                : 0
            // Count every visible page: on the Mac spread the right-hand page
            // is read too, so the last spread reaches 100 %.
            let lastVisible = min(pageInfo.pageIndex + max(pageStep, 1), pageInfo.pageCount)
            // A very long book is laid out around the reader only: its
            // progress is the text read, not a count of pages.
            let overall = pageInfo.isPartial
                ? pageInfo.bookFraction
                : min(1, Double(lastVisible) / Double(pageInfo.pageCount))
            library.updateProgress(
                book,
                locator: ReadingLocator(chapterIndex: pageInfo.chapterIndex,
                                        scrollFraction: chapterFraction,
                                        pageIndex: pageInfo.pageIndex),
                progress: overall,
                characterOffset: readerPages.indices.contains(pageIndex) ? readerPages[pageIndex].chapterStartOffset : nil
            )
        case .pdf:
            guard hasTurnedPage, pdfPageCount > 0 else { return }
            let total = max(pdfPageCount, 1)
            let overall = min(1, Double(pdfPageIndex + 1) / Double(total))
            library.updateProgress(
                book,
                locator: ReadingLocator(chapterIndex: pdfPageIndex, scrollFraction: overall,
                                        pageIndex: pdfPageIndex),
                progress: overall
            )
        default:
            break
        }
    }

    // MARK: Page helpers

    private func showPlaybackPosition() {
        search.dismiss()
        followState.resume()
        navigationTarget = nil
        narrationReturnTarget = nil
        restorePlaybackPosition()
    }

    private func restorePlaybackPosition() {
        let requested = playback.consumeReaderResume(for: book)
        if playback.activeBook?.id != book.id,
           book.readingMode != .read, let saved = book.locator.narrationPosition {
            if book.format == .pdf {
                pdfPageIndex = saved.chapterIndex
                pdfJumpPage = saved.chapterIndex
                if book.readingMode == .readAndListen || typography.autoScrollNarration {
                    pdfMode = .intelligent
                }
            } else {
                navigationTarget = ReaderNavigationTarget(chapterIndex: saved.chapterIndex,
                                                          characterOffset: saved.characterOffset)
            }
            return
        }
        guard playback.activeBook?.id == book.id,
              requested != nil || playback.mode != .read,
              let offset = requested?.offset ?? playback.currentChapterOffset else { return }
        let chapter = requested?.chapterIndex ?? playback.chapterIndex
        if book.format == .pdf {
            guard playback.chapters.indices.contains(chapter) else { return }
            let page = playback.chapters[chapter].id
            pdfPageIndex = page
            pdfJumpPage = page
            if playback.mode == .readAndListen ||
                (playback.mode != .read && typography.autoScrollNarration) {
                pdfMode = .intelligent
            }
            narrationReturnTarget = ReaderNavigationTarget(chapterIndex: page, characterOffset: offset)
        } else {
            let target = ReaderNavigationTarget(chapterIndex: chapter, characterOffset: offset)
            narrationReturnTarget = target
            navigationTarget = target
        }
    }

    private var canGoPreviousPage: Bool {
        book.format == .pdf ? pdfPageCount > 0 && pdfPageIndex > 0 : pageIndex > 0
    }

    private var canGoNextPage: Bool {
        if book.format == .pdf { return pdfPageIndex + 1 < pdfPageCount }
        return pageInfo.pageCount > 0 && pageIndex + pageStep < pageInfo.pageCount
    }

    /// The capsule's page buttons. A PDF page is reported back by the view
    /// that shows it: Intelligent Reading may skip pages it did not analyse.
    private func turnPage(by delta: Int) {
        suspendNarrationFollow()
        if book.format == .pdf {
            guard pdfPageCount > 0 else { return }
            pdfJumpPage = min(max(pdfPageIndex + delta, 0), pdfPageCount - 1)
            return
        }
        guard pageInfo.pageCount > 0 else { return }
        pageIndex = min(max(pageIndex + delta * pageStep, 0), pageInfo.pageCount - 1)
    }

    private var currentChapterLabel: String {
        if book.format == .pdf {
            return pdfPageCount > 0 ? String(localized: "Page \(min(pdfPageIndex + 1, pdfPageCount)) of \(pdfPageCount)") : "PDF"
        }
        if !pageInfo.chapterTitle.isEmpty {
            return pageInfo.chapterTitle
        }
        return String(localized: "Chapter \(pageInfo.chapterIndex + 1)")
    }

    private var progressLine: String {
        if book.format == .pdf {
            guard pdfPageCount > 0 else { return String(localized: "Loading PDF…") }
            let total = pdfPageCount
            let percent = Int(((Double(pdfPageIndex + 1) / Double(total)) * 100).rounded())
            return String(localized: "Page \(min(pdfPageIndex + 1, total)) of \(total) · \(percent)%")
        }
        guard pageInfo.pageCount > 0 else { return String(localized: "Paginating…") }
        if pageInfo.isProvisional {
            // Only this chapter is laid out yet; book-wide numbers follow.
            return String(localized: "Page \(pageInfo.pageIndexInChapter + 1) of \(pageInfo.pagesInChapter) in this chapter")
        }
        if pageInfo.isPartial {
            let percent = Int((pageInfo.bookFraction * 100).rounded())
            return String(localized: "Page \(pageInfo.pageIndexInChapter + 1) of \(pageInfo.pagesInChapter) in this chapter · \(percent)%")
        }
        let percent = Int((Double(pageInfo.pageIndex + 1) / Double(pageInfo.pageCount) * 100).rounded())
        return String(localized: "Page \(pageInfo.pageIndex + 1) of \(pageInfo.pageCount) · \(percent)%")
    }

    // MARK: Bookmarks and annotations

    private var currentPageFraction: Double {
        guard readerPages.indices.contains(pageIndex) else { return 0 }
        let page = readerPages[pageIndex]
        return page.pagesInChapter > 1
            ? Double(page.pageIndexInChapter) / Double(page.pagesInChapter - 1)
            : 0
    }

    private var bookmarkMatchTolerance: Double {
        guard readerPages.indices.contains(pageIndex) else { return 0.015 }
        let pages = readerPages[pageIndex].pagesInChapter
        return min(0.015, 0.45 / Double(max(pages - 1, 1)))
    }

    private var isCurrentPageBookmarked: Bool {
        if book.format == .pdf {
            return book.bookmarks.contains { $0.locator.pageIndex == pdfPageIndex }
        }
        guard readerPages.indices.contains(pageIndex) else { return false }
        let chapter = readerPages[pageIndex].chapterIndex
        let fraction = currentPageFraction
        return book.bookmarks.contains {
            $0.locator.chapterIndex == chapter &&
            abs($0.locator.scrollFraction - fraction) < bookmarkMatchTolerance
        }
    }

    private func toggleBookmark() {
        if book.format == .pdf,
           let existing = book.bookmarks.first(where: { $0.locator.pageIndex == pdfPageIndex }) {
            library.deleteBookmark(existing)
            return
        }
        if book.format != .pdf, let page = readerPages.indices.contains(pageIndex) ? readerPages[pageIndex] : nil,
           let existing = book.bookmarks.first(where: {
               $0.locator.chapterIndex == page.chapterIndex &&
               abs($0.locator.scrollFraction - currentPageFraction) < bookmarkMatchTolerance
           }) {
            library.deleteBookmark(existing)
            return
        }

        if book.format == .pdf {
            library.addBookmark(
                book,
                title: String(localized: "Page \(pdfPageIndex + 1)"),
                // The bookmark list shows the PDF section containing the page.
                chapterTitle: "",
                locator: ReadingLocator(chapterIndex: pdfPageIndex,
                                        scrollFraction: Double(pdfPageIndex + 1) / Double(max(pdfPageCount, 1)),
                                        pageIndex: pdfPageIndex)
            )
        } else {
            guard readerPages.indices.contains(pageIndex) else { return }
            let page = readerPages[pageIndex]
            library.addBookmark(
                book,
                // A very long book numbers pages within the chapter.
                title: String(localized: "Page \((pageInfo.isPartial ? page.pageIndexInChapter : pageIndex) + 1)"),
                chapterTitle: page.chapterTitle,
                locator: ReadingLocator(chapterIndex: page.chapterIndex,
                                        scrollFraction: page.pagesInChapter > 1
                                            ? Double(page.pageIndexInChapter) / Double(page.pagesInChapter - 1) : 0,
                                        pageIndex: pageIndex)
            )
        }
    }

    private func startNarration(chapter: Int, offset chapterOffset: Int) {
        search.dismiss()
        followState.suspend()
        let intent = followState.revision
        navigationTarget = nil
        narrationReturnTarget = nil
        Task {
            await playback.start(book: book, mode: .readAndListen,
                                 startingChapterIndex: chapter,
                                 startingChapterOffset: chapterOffset)
            // Do not follow the previous cursor during an asynchronous voice
            // load, or undo a manual scroll made while that load was pending.
            guard followState.revision == intent else { return }
            followState.resume()
        }
    }

    private func presentAnnotation(chapter: Int, range: NSRange,
                                   color: AnnotationColor, note: Bool) {
        guard chapters.indices.contains(chapter) else { return }
        let ns = chapters[chapter].text as NSString
        guard range.length > 0, range.location >= 0, NSMaxRange(range) <= ns.length else { return }
        let quote = ns.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !quote.isEmpty else { return }
        annotationDraft = ReaderAnnotationDraft(
            chapterIndex: chapter,
            range: range,
            quote: quote,
            color: color,
            note: "",
            existing: nil
        )
        _ = note
    }

    /// Highlights in PDF Intelligent Reading: `page` is the original page and
    /// `range` is in that page's canonical reflow text.
    private func presentPDFAnnotation(page: Int, range: NSRange, quote: String, color: AnnotationColor) {
        guard range.length > 0, !quote.isEmpty else { return }
        annotationDraft = ReaderAnnotationDraft(
            chapterIndex: page,
            range: range,
            quote: quote,
            color: color,
            note: "",
            existing: nil
        )
    }

    private func editAnnotation(_ annotation: Annotation) {
        let draft = ReaderAnnotationDraft(
            chapterIndex: annotation.chapterIndex,
            range: NSRange(location: annotation.startOffset,
                           length: max(1, annotation.endOffset - annotation.startOffset)),
            quote: annotation.quote,
            color: annotation.color,
            note: annotation.note,
            existing: annotation
        )
        showContents = false
        Task { @MainActor in
            // Let the navigation sheet finish dismissing before presenting the
            // editor; iOS cannot stack two sheets on the same host.
            try? await Task.sleep(for: .milliseconds(220))
            annotationDraft = draft
        }
    }
}

// MARK: - Narration capsule

struct ReaderNarrationCapsule: View {
    @Environment(PlaybackController.self) private var playback
    @Environment(ImmersiveAudioController.self) private var immersive
    @State private var showAtmosphere = false

    let book: Book
    let theme: ReaderTheme
    let isReady: Bool
    let isPreparing: Bool
    /// The reader follows the narrated line; the return arrow turns accent,
    /// like the moon while a sleep timer runs.
    let isFollowing: Bool
    let canGoPreviousPage: Bool
    let canGoNextPage: Bool
    var onPreviousPage: () -> Void
    var onNextPage: () -> Void
    var onPlay: () -> Void
    var onOpenPlayer: () -> Void
    var onReturnToNarration: () -> Void

    private var isActiveBook: Bool { playback.activeBook?.id == book.id }
    private var hasNarration: Bool { isActiveBook && playback.mode != .read }
    private var isPlaying: Bool { isActiveBook && playback.isPlaying }
    private var showsReplay: Bool { isActiveBook && playback.narrationFinished }
    private var isLoading: Bool { isPreparing || (isActiveBook && playback.isLoading) }
    private var voiceLabel: String {
        playback.voices.narrationVoice(preferredID: book.preferredVoiceID, language: book.language)?.name
            ?? String(localized: "No voice model")
    }
    private var mode: ReadingMode {
        isActiveBook && playback.mode != .read ? playback.mode : .readAndListen
    }

    private var playForeground: Color {
        theme.isDark ? NodusColors.onAccent : .white
    }

    var body: some View {
        HStack(spacing: 0) {
            playerSummary
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            // Previous/next depend on the sentence: they update on their own,
            // without rebuilding the sleep-timer menu beside them.
            ObservationScope { transportControls }
                .fixedSize(horizontal: true, vertical: false)

            HStack(spacing: 0) {
                Button(action: onReturnToNarration) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(isFollowing && hasNarration ? theme.accent : theme.text)
                        .animation(.easeInOut(duration: 0.2), value: isFollowing)
                        .frame(width: 44, height: 44)
                        .contentShape(.interaction, Circle())
                }
                .buttonStyle(.plain)
                .clipShape(Circle())
                .disabled(!hasNarration || isPreparing)
                .accessibilityLabel("Return to narration")
                .accessibilityValue(Text(isFollowing && hasNarration ? "Following" : "Not following"))
                .accessibilityIdentifier("ReturnToNarration")
                if immersive.preferences.isEnabled {
                    atmosphereButton
                }
                sleepTimer
            }
                // Never narrower than its 44 pt buttons: on a phone with Soundscapes on,
                // three buttons do not fit an equal side column, and they used to spill
                // over the forward button. Play stays centred whenever they fit.
                .frame(minWidth: CGFloat(immersive.preferences.isEnabled ? 3 : 2) * 44,
                       maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .frame(height: 62)
        .background(
            (theme.isDark ? Color.white.opacity(0.07) : Color.white.opacity(0.88)),
            in: Capsule()
        )
        .overlay(Capsule().stroke(theme.line, lineWidth: 1))
        .shadow(color: theme.isDark ? Color.black.opacity(0.35) : Color.black.opacity(0.12),
                radius: 18, y: 8)
    }

    /// Equal-width side columns keep Play/Pause at the centre of the bar,
    /// regardless of the length of the voice name or the selected language.
    private var transportControls: some View {
        HStack(spacing: 2) {
            Button {
                if hasNarration { playback.previousSentence() } else { onPreviousPage() }
            } label: {
                Image(systemName: "backward.end")
                    .font(.system(size: 18))
                    .foregroundStyle(theme.text)
                    .frame(width: 44, height: 44)
                    .contentShape(.interaction, Circle())
            }
            .buttonStyle(.plain)
            .clipShape(Circle())
            .disabled(isLoading || (hasNarration ? playback.currentIndex == 0 : !canGoPreviousPage))
            .accessibilityLabel(hasNarration ? "Previous sentence" : "Previous page")

            Button(action: onPlay) {
                Image(systemName: isActiveBook ? playback.playbackActionSymbol : "play.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .offset(x: isPlaying || showsReplay ? 0 : 1)
                    .foregroundStyle(playForeground)
                    .frame(width: 52, height: 52)
                    .background(theme.accent, in: Circle())
                    .overlay {
                        if isLoading {
                            LoadingRing(color: playForeground, lineWidth: 3).padding(3)
                        }
                    }
            }
            .buttonStyle(.plain)
            .clipShape(Circle())
            .disabled(isPreparing || (!isReady && !isPlaying) || (isLoading && !isPlaying))
            .accessibilityLabel(showsReplay ? "Replay from beginning" : isPlaying ? "Pause narration" : "Play narration")

            Button {
                if hasNarration { playback.nextSentence() } else { onNextPage() }
            } label: {
                Image(systemName: "forward.end")
                    .font(.system(size: 18))
                    .foregroundStyle(theme.text)
                    .frame(width: 44, height: 44)
                    .contentShape(.interaction, Circle())
            }
            .buttonStyle(.plain)
            .clipShape(Circle())
            .disabled(isLoading || (hasNarration ? playback.currentIndex + 1 >= playback.sentenceCount : !canGoNextPage))
            .accessibilityLabel(hasNarration ? "Next sentence" : "Next page")
        }
    }

    private var playerSummary: some View {
        Button(action: onOpenPlayer) {
            VStack(alignment: .leading, spacing: 1) {
                Text(mode.label.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("\(voiceLabel) · \(playback.speedLabel)")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isPreparing || (!isReady && !isActiveBook))
        .accessibilityLabel("Open player")
    }

    /// Immersive Audio's controls, only once the reader has turned it on.
    private var atmosphereButton: some View {
        Button {
            showAtmosphere = true
        } label: {
            Image(systemName: "music.note")
                .font(.system(size: 17))
                .foregroundStyle(immersive.status == .playing ? theme.accent : theme.text)
                .frame(width: 44, height: 44)
                .contentShape(.interaction, Circle())
        }
        .buttonStyle(.plain)
        .clipShape(Circle())
        .accessibilityLabel("Atmosphere")
        .accessibilityValue(Text(immersive.status == .playing ? "Playing" : "Paused"))
        .accessibilityIdentifier("ImmersiveAtmosphereButton")
        .popover(isPresented: $showAtmosphere, arrowEdge: .bottom) {
            ImmersiveQuickControls()
                .padding(16)
                // A fixed width: sized to its text, the popover shifted
                // whenever locking or pausing changed the status line.
                .frame(width: 320)
                .readerPresentation(theme)
                #if os(iOS)
                .presentationCompactAdaptation(.popover)
                #endif
        }
    }

    private var sleepTimer: some View {
        Menu {
            ForEach(SleepTimerOption.allCases) { option in
                Button(option.label) { playback.setSleepTimer(option) }
            }
        } label: {
            Image(systemName: "moon")
                .font(.system(size: 17))
                .foregroundStyle(playback.sleepTimer == .off ? theme.text : theme.accent)
                .frame(width: 44, height: 44)
                .contentShape(.interaction, Circle())
                #if os(iOS)
                .contentShape(.contextMenuPreview, Circle())
                #endif
        }
        .nodusMenuLabelStyle()
        .buttonStyle(.plain)
        .clipShape(Circle())
        .disabled(!isActiveBook || isPreparing)
        .accessibilityLabel("Sleep timer")
    }
}

#if os(macOS)
extension EnvironmentValues {
    /// Set by the Mac library window around its reader: shows or hides the
    /// library sidebar from the reader bar.
    @Entry var toggleLibrarySidebar: (() -> Void)? = nil
    /// The library sidebar is beside the reader, so the window buttons sit
    /// over it instead of over the reader bar.
    @Entry var librarySidebarVisible: Bool = false
}
#endif

#if os(macOS)
/// A window-scoped key handler: native text views otherwise consume arrow
/// keys before SwiftUI can use them for reader navigation.
private struct MacReaderKeyboardNavigation: NSViewRepresentable {
    var isEnabled: Bool
    var flow: ReadingFlow
    var canGoPrevious: Bool
    var canGoNext: Bool
    var onPrevious: () -> Void
    var onNext: () -> Void
    var onManualNavigation: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(configuration: self) }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.probe = view
        context.coordinator.install()
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.configuration = self
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator {
        var configuration: MacReaderKeyboardNavigation
        weak var probe: NSView?
        private var monitor: Any?

        init(configuration: MacReaderKeyboardNavigation) {
            self.configuration = configuration
        }

        func install() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel, .leftMouseDown]) { [weak self] event in
                let handled = MainActor.assumeIsolated { self?.handle(event) ?? false }
                return handled ? nil : event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard configuration.isEnabled, let probe, let window = probe.window,
                  window.isKeyWindow, event.window === window, window.attachedSheet == nil,
                  !probe.isHiddenOrHasHiddenAncestor else { return false }
            let readerFrame = probe.convert(probe.bounds, to: nil)
            if event.type != .keyDown {
                guard readerFrame.contains(event.locationInWindow) else { return false }
                if event.type == .scrollWheel {
                    configuration.onManualNavigation()
                } else if let content = window.contentView,
                          let hit = content.hitTest(content.convert(event.locationInWindow, from: nil)), hit is NSScroller {
                    configuration.onManualNavigation()
                }
                return false
            }
            if [115, 116, 119, 121].contains(event.keyCode) {
                configuration.onManualNavigation()
                return false
            }
            guard event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
                  [123, 124, 125, 126].contains(event.keyCode) else { return false }
            if let text = window.firstResponder as? NSTextView {
                guard text is ReaderMacTextView, !text.isEditable, !text.isFieldEditor,
                      text.selectedRange().length == 0,
                      readerFrame.intersects(text.convert(text.bounds, to: nil)) else { return false }
            } else if let focused = window.firstResponder as? NSView {
                guard !(focused is NSControl), !(focused is NSCollectionView),
                      readerFrame.intersects(focused.convert(focused.bounds, to: nil)) else { return false }
                var ancestor: NSView? = focused
                while let view = ancestor {
                    if let pdf = view as? PDFView, !(pdf.currentSelection?.string ?? "").isEmpty { return false }
                    ancestor = view.superview
                }
            } else if let responder = window.firstResponder, responder !== window {
                return false
            }

            let previous = event.keyCode == 123 || event.keyCode == 126
            configuration.onManualNavigation()
            if event.keyCode == 125 || event.keyCode == 126 {
                guard configuration.flow != .scrollHorizontal else { return false }
                if configuration.flow == .scrollVertical {
                    guard let root = window.contentView,
                          let scroll = readerScrollView(in: root, readerFrame: readerFrame),
                          let document = scroll.documentView else { return false }
                    let clip = scroll.contentView
                    var target = clip.bounds
                    let direction: CGFloat = previous ? -1 : 1
                    target.origin.y += direction * 64 * (document.isFlipped ? 1 : -1)
                    clip.scroll(to: clip.constrainBoundsRect(target).origin)
                    scroll.reflectScrolledClipView(clip)
                    return true
                }
            }
            if previous {
                if configuration.canGoPrevious { configuration.onPrevious() }
            } else if configuration.canGoNext {
                configuration.onNext()
            }
            return true
        }

        private func readerScrollView(in view: NSView, readerFrame: NSRect) -> NSScrollView? {
            guard !view.isHiddenOrHasHiddenAncestor else { return nil }
            if let text = view as? ReaderMacTextView,
               readerFrame.intersects(text.convert(text.bounds, to: nil)),
               let scroll = text.enclosingScrollView { return scroll }
            if let pdf = view as? PDFView,
               readerFrame.intersects(pdf.convert(pdf.bounds, to: nil)) {
                return descendantScrollView(in: pdf)
            }
            for child in view.subviews {
                if let scroll = readerScrollView(in: child, readerFrame: readerFrame) { return scroll }
            }
            return nil
        }

        private func descendantScrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            for child in view.subviews {
                if let scroll = descendantScrollView(in: child) { return scroll }
            }
            return nil
        }
    }
}
#endif

/// Reads the narrated chapter, sentence and word in its own body, so only the
/// content it wraps is updated as the voice moves from word to word.
private struct NarrationRangeReader<Content: View>: View {
    @Environment(PlaybackController.self) private var playback
    let active: Bool
    @ViewBuilder let content: (_ chapter: Int?, _ sentence: NSRange?, _ word: NSRange?, _ offset: Int?) -> Content

    var body: some View {
        content(active ? playback.chapterIndex : nil,
                active ? playback.currentSentenceChapterRange : nil,
                active ? playback.currentWordChapterRange : nil,
                active ? playback.currentChapterOffset : nil)
    }
}
