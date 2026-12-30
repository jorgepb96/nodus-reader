# Roadmap and Status

Last updated: 2026-10-25.

Nodus Reader is no longer a milestone shell. The reader, pagination, annotations,
Share Extension, PDF Intelligent Reading, optional iCloud sync, Phonon/Kokoro
engines, partial audio cache and word alignment are implemented. What remains is
real-device validation and distribution work, plus explicitly documented model
limitations.

## Implemented

### Foundation and library

- [x] One multiplatform target for iOS/iPadOS/macOS.
- [x] `DesignSystem` package with tokens, themes, typography, marks and shared controls.
- [x] Adaptive navigation: `TabView` (Home, Library with collection folders, Settings) on iPhone, `NavigationSplitView` on iPad and Mac.
- [x] Home, Library, Collections, Search and Settings.
- [x] EPUB, PDF, TXT, Markdown, HTML and RTF import; duplicate detection; covers; custom covers.
- [x] Hierarchical collections, multiple memberships and manual order.
- [x] SwiftData local persistence and file store.

### Reading

- [x] TextKit pagination with chapter-aware page ranges and persistent locator.
- [x] iOS page-curl transition through `UIPageViewController`.
- [x] Two-page spread and native page text view on macOS.
- [x] Reader themes, custom themes, typography, margins and justification.
- [x] Contents, bookmarks, highlights, notes, annotation colours and notes export.
- [x] Appearance popover in the reader (theme, typography, reading mode) with
      "This book only" per-book overrides synced with the book; the same controls
      in Settings › Reading & Typography.
- [x] Reading modes: paged (curl, slide, vertical on iOS; two-page spread on Mac),
      continuous vertical scroll and a horizontal strip of columns on all platforms.
- [x] Highlights and notes in PDF Intelligent Reading, anchored to the page text.
- [x] Text selection menus for Highlight and Add Note.
- [x] PDF original rendering with PDFKit.
- [x] PDF Intelligent Reading: reading-order reconstruction, multi-column handling,
      repeated-header filtering, Vision OCR fallback, table crops, original-page
      overlay and a versioned cache.
- [x] Recaps and characters with Apple Intelligence's on-device model (iOS/macOS 26+,
      eligible devices only): "where you left off", "the story so far" and a character
      list from the text before the reader's position, front matter skipped, a
      welcome-back offer after two days away, background summaries cached per book,
      and a setting to turn it off.

### Narration

- [x] Neural narration through Kokoro and Phonon; system voices were removed in favour of a model-first setup.
- [x] Kokoro 82M Core ML through the pinned `mattmireles/kokoro-coreml` SDK
      (American and British English, 28 voices from the pinned repository).
- [x] Phonon 31M Core ML through the pinned `ptts` 0.10.2 Swift package and the
      `HydroLabs/phonon-31m-en-coreml` Apache-2.0 bundle (English, nine voices).
- [x] Sentence and word highlighting for neural engines using pause detection and
      syllable-weighted dynamic programming.
- [x] Tap a word to start narration at that word.
- [x] Partial per-sentence audio cache, automatic caching while listening,
      “Generate for this book”, progress, cancellation and per-book/global deletion.
- [x] Player transport, speed, voice picker, sleep timer, modes, mini player and Mac player bar.
- [x] Background audio session, interruptions, route changes and iOS remote commands.
- [x] Model manager with Hugging Face downloads, hash verification by the SDKs,
      pause/resume, deletion, storage accounting and optional Keychain token.

### Immersive Audio (2026-11-01)

- [x] Music and ambience under reading, narration and study: Automatic (on-device scene
      analysis with Apple Foundation Models), Study, Manual and Off (default); profiles,
      volumes, intensity, ducking, lock, per-book choices, credits. See `docs/IMMERSIVE_AUDIO.md`.
- [x] AmbienceDirector with dwell, streaks, hysteresis, ambiguity, cooldown and natural
      transition points; audited by simulated hour-long and random sessions.
- [x] Separate audio engine with equal-power crossfades, gapless loops, narration-aware
      limiter; narration route-change recovery and Ming 44.1 kHz conversion.
- [x] Reproducible catalog pipeline and 95 verified files (83 instrumental pieces across 14 moods,
      12 ambience beds; 66 CC0, 29 CC-BY with credits), 303 MB compressed from 3.0 GB of originals.

### Sync and sharing

- [x] Share Extension with an App Group inbox; the extension only stages files and
      the app performs parsing, hashing and cover generation.
- [x] Optional iCloud sync: private CloudKit zone for metadata, annotations and
      positions; iCloud Documents for originals and covers.
- [x] Durable SwiftData outbox, tombstones, timestamp conflicts, retries.
- [x] `Remove Download` versus `Delete from Library`, cloud-only badges and
      download-on-open.
- [x] Sync settings screen with real status, availability, pending queue, storage,
      cloud-only book list, download all and troubleshooting.
- [x] `NSMetadataQuery` discovery for iCloud placeholders and download polling.

### Verification

- [x] 46 unit/integration tests (plus three opt-in model tests), including word alignment, language-aware voice
      selection and the durable sync outbox.
- [x] 9 UI tests covering the phone screens, reader, page turn, bookmarks, PDF
      Intelligent Reading, system/neural narration, the book-language voice filter and
      iCloud settings.
- [x] Screenshots captured from the simulator.

## Known limitations

| Area | Limitation | Reason |
|---|---|---|
| Kokoro languages | English, Mandarin Chinese and Spanish | English through the SDK's Misaki phonemizer, Chinese through `ChineseG2P`, Spanish through `SpanishG2P`; French, Italian, Portuguese, Hindi and Japanese would need espeak-ng (GPL) or dictionary phonemizers |
| Kokoro in Simulator | Not offered | The SDK's phonemizer uses MLX, which requires a Metal device; the Simulator aborts in MLX |
| Phonon 40M | Multilingual, Spanish and 13 more languages, converted on the device | The CC BY-NC checkpoints are gated: each reader uses their own Hugging Face access. No Chinese checkpoint is published |
| iCloud live validation | Build must be signed with the `iCloud.ai.nodus.reader` container | Unsigned builds deliberately report iCloud unavailable instead of crashing |
| iCloud conflict UI | Scalar last-writer-wins with timestamps; concurrent annotation edits keep the newer record | A recoverable side-by-side conflict UI is still future work |
| Recaps and characters | Apple's on-device model (about 3B parameters, 4,096-token context) makes factual slips in character descriptions and can merge separate stories in a collection; a long book read far ahead of the background summaries gets a coarser "story so far" | The model reads about 6,000 characters at a time; quality depends on the system model, and the sheet says it can make mistakes |
| PDF tap-to-play | Original PDF page does not map taps to narration | Intelligent Reading reflow does; original-page mapping is future work |
| EPUB locators | Chapter + page/fraction locator, not CFI | Stable chapter offsets survive re-parses; CFI is future work |
| Translation | Interface is English | Strings are localization-ready |
| Continuous scroll selection | A selection cannot cross the boundary between two page-sized slices | Slices keep page numbers, bookmarks and progress identical across modes |
| PDF notes in Original PDF | Highlights made in Intelligent Reading are listed and opened there, not drawn on the original page | Mapping reflow text back to PDFKit glyphs is future work |

## Not started or not validated

- [ ] Real-device CloudKit test with two Apple IDs/devices (the code path is built,
      but an unsigned simulator cannot validate the server).
- [ ] Share Extension end-to-end test with signed App Group entitlements.
- [ ] Full VoiceOver, Dynamic Type, contrast and Reduce Motion audit.
- [ ] Large-library performance profiling.
- [x] TestFlight distribution for iOS/iPadOS and macOS (build 28 uploaded; iOS approved and in external testing, macOS waiting for Beta App Review).
- [ ] App Store/Mac App Store release and notarised macOS distribution.
- [ ] Final licence audit before distribution.
- [ ] Immersive Audio: publish the sound packs (Hugging Face + GitHub Release, maintainer approval),
      listen to every track with headphones, real-device route/interruption matrix, and
      on-device classification checks with Apple Intelligence.

## Known deviations from the design

| Area | Design | Current build | Plan |
|---|---|---|---|
| iPhone mini player | `tabViewBottomAccessory` on iOS 26 | Stable `safeAreaInset` above the tab bar | Revisit when a stable accessory API/invalidation pattern is available; the accessory branch reset tab state when playback started |
| Voices/Models | Kokoro and Phonon catalogue with multiple model filters | One Kokoro and one Phonon model; a first-run screen sends users to Models; no system voices | Add more hosted bundles and runtimes when published |
| Phonon voices | Spanish and multilingual catalogue | English Phonon 31M only; system-voice fallback removed | Add Core ML 40M bundles if the vendor publishes them |
| Mac reader | Separate window with inspector | The reader replaces the library in the main window, with a two-page spread; contents/bookmarks/notes are reached from the reader | The window can be taken full screen natively; add the inspector if required |
| Sample content | Moby-Dick et al. | Real generated EPUB/PDF files, public-domain or original placeholder text | Debug-only |
