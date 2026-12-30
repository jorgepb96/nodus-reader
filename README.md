<p align="center">
  <img src="docs/screenshots/readme-banner.png" alt="Nodus Reader: a glowing open book with an audio waveform, and the Nodus Reader N. Your library, read aloud. Read beautifully, listen privately, anywhere. EPUB and PDF, highlights and notes, offline AI voices, iCloud sync. Free and open source, on iPhone, iPad and Mac.">
</p>

<p align="center">
  <a href="https://apps.apple.com/us/app/nodus-reader/id6826844742">
    <img src="docs/screenshots/app-store-badge.svg" alt="Download Nodus Reader on the App Store" height="54">
  </a>
</p>

<p align="center">
  <a href="https://testflight.apple.com/join/SjCk8AZ1">
    <img alt="Join the Nodus Reader public beta on TestFlight" src="https://img.shields.io/badge/TestFlight-Public_beta-4f46e5?style=for-the-badge&amp;logo=apple&amp;logoColor=white">
  </a>
</p>

# Nodus Reader

**Available now on the [App Store](https://apps.apple.com/us/app/nodus-reader/id6826844742) for iPhone and iPad.** Free to download. **macOS: coming soon** (private TestFlight only).

Nodus Reader is a free, open-source app for reading and listening to your library on iPhone, iPad and Mac. Narration and document processing run on your device. You can keep your library local or synchronize it through your personal iCloud account.

It opens EPUB, PDF, TXT, Markdown, HTML and RTF files.

## Features

- **Import:** open files from Files or Finder, drag and drop them, or share them from another app. Folders are imported recursively. Supported formats are EPUB, PDF, TXT, Markdown, HTML and RTF.
- **Library:** browse books in a grid on iPhone and iPad or a table on Mac. Search titles, authors and document text. Filter by reading status, favorite, collection and format. Create nested collections and assign a book to more than one collection.
- **Reader:** use paged, continuous or two-page reading. Change the theme, typeface, size, line spacing, margins and alignment. Add bookmarks, highlights and notes. Search inside a book and export annotations.
- **PDF:** read the original page layout or switch to Intelligent Reading. Intelligent Reading rebuilds reading order, handles multi-column pages, runs on-device OCR when the text layer is unreadable, keeps tables as page images and provides a page scrollbar.
- **Narration:** read aloud immediately with iOS voices on iPhone/iPad, or download Kokoro, Phonon or LinnetTTS. Qwen3-TTS, Ming and Studio are available on Mac. The current sentence and word are highlighted. Tap a word to start Read & Listen from that word. Audio is generated locally and can be cached sentence by sentence. The player includes speed, voice, sleep timer and background playback.
- **Pronunciation:** select a name and choose Pronunciation, or open Pronunciations from the book or player menu. Write how it should sound, compare the original and corrected sentence, and save it for that book. Rules sync through optional iCloud; narration audio remains local.
- **Sync:** enable optional iCloud sync through the user's own iCloud account. Library data, reading positions, bookmarks, highlights and notes are synced. Files can also be downloaded on demand.
- **Sharing:** send documents to Nodus Reader from the iOS Share Extension. Choose a collection before the import starts.
- **Privacy:** no remote book or audio processing. Narration models and caches are stored on the device and excluded from backup and sync.
- **Languages:** the interface is available in English and Spanish. Voice languages depend on the installed model.

## Models

Nodus Reader does not use Apple's system voices. Narration requires one of these models. Models are downloaded from Hugging Face, run on the device and are not included in the app or the repository.

| Model | Languages | Voices | Download | Licence |
| --- | --- | ---: | ---: | --- |
| Kokoro 82M | English, Mandarin Chinese, Spanish | 38 | About 210 MB | Apache-2.0 |
| Phonon 31M | English | 9 | About 120 MB | Apache-2.0 |
| Phonon 40M Spanish | Spanish | 25 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M French | French | 15 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M German | German | 13 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Portuguese | Portuguese | 12 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Italian | Italian | 6 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Dutch | Dutch | 6 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Polish | Polish | 6 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Swedish | Swedish | 6 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Norwegian | Norwegian | 5 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Finnish | Finnish | 5 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Arabic | Arabic | 6 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Hindi | Hindi | 6 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Japanese | Japanese | 6 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Korean | Korean | 6 | About 130 MB | CC BY-NC 4.0 |
| Phonon 40M Multilingual | English, Spanish, French, German, Portuguese | 102 | About 150 MB | CC BY-NC 4.0 |
| Qwen3-TTS 0.6B Base | English, Spanish, French, German, Mandarin, Japanese, Korean, Italian, Portuguese, Russian | Included Dave reference and Studio voices | About 2.1 GB | Apache-2.0 |
| LinnetTTS (41.4M) | English | 2 | About 83 MB | Linnet Weights License 1.0 |
| Ming 3.0 0.5B (Mac) | English, Spanish, French, German, Mandarin, Japanese, Korean | 106 built-in and custom voices | About 1.6 GB | MIT |

Model cards show estimated or locally measured speed, indicative naturalness, supported locales and separate code/asset licences. Linnet uses its two authorised voices only; its weights are not open source and voice cloning requires a separate licence. See [catalogue and quality validation](docs/MODEL_CATALOG_AND_QUALITY.md).

Kokoro provides 28 English voices, 7 Mandarin Chinese voices and 3 Spanish voices. Phonon 31M provides 9 English voices. Phonon 40M Spanish provides 25 voices from Spain and Mexico. Phonon 40M Multilingual provides 102 voices across its five languages.

Qwen is experimental and currently offered only on Apple silicon Mac; iOS entrypoints are disabled while its implementation and existing assets are retained. Its download includes both encoders needed to create voices locally. In Studio, record or import 6–15 seconds of clear speech and provide its exact words. References are prepared on first use and cached only on this device. The same recording can also be used by Ming on Mac. The included CC0 Dave recording can read in all ten Qwen languages. A five-minute iPhone 16 Pro Max test confirmed locked-screen generation, but ran slightly slower than playback. The historical iPhone results below do not indicate current iOS availability. See [device validation](docs/QWEN_TTS.md).

The Phonon 40M models require a Hugging Face account that has accepted Gradium's licence. Nodus Reader downloads them with the user's sign-in and converts them to Core ML on the device. They are licensed for non-commercial use under CC BY-NC 4.0, including the locally converted model files.

Kokoro is not available in the iOS Simulator because its English phonemizer uses MLX and needs a Metal GPU. Use a real device to test Kokoro.

## Voices and languages

- Choose a narration model and download it before listening for the first time. Once installed, it works offline.
- Kokoro offers 28 English voices (American and British English), 7 Mandarin Chinese voices and 3 Spanish voices.
- Phonon 31M offers 9 English voices.
- Phonon 40M Spanish offers 25 Spanish voices.
- Phonon 40M also has one model each for French, German, Portuguese, Italian, Dutch, Polish, Swedish, Norwegian, Finnish, Arabic, Hindi, Japanese, Korean, with 5 to 15 voices.
- Phonon 40M Multilingual offers 102 voices in English, Spanish, French, German and Portuguese.
- Voice selection is stored per book. The player also provides a sample for each installed voice.
- If a saved voice is not installed, the app uses the first voice of the selected model. It does not fall back to a system voice.
- Models, voice files and generated audio are local to the device and are not synced to iCloud.

## Screenshots

All screenshots use the same 600 × 800 frame and the sample library.

### iOS

| Home | Reader | Read & Listen |
| :---: | :---: | :---: |
| ![iPhone Home screen with the current book and reading list](docs/screenshots/readme/ios-home.png) | ![iPhone reader with a chapter and the reader toolbar](docs/screenshots/readme/ios-reader.png) | ![iPhone Read & Listen player with sentence and word highlighting](docs/screenshots/readme/ios-listen.png) |

### iPadOS

| Home | Reader | Search |
| :---: | :---: | :---: |
| ![iPad Home screen with sidebar, current book and library grid](docs/screenshots/readme/ipados-home.png) | ![iPad reader with a two-column book spread](docs/screenshots/readme/ipados-reader.png) | ![iPad library search with filters and results](docs/screenshots/readme/ipados-search.png) |

### macOS

| Library | Reader | Settings |
| :---: | :---: | :---: |
| ![Mac library table with sidebar, book list and details panel](docs/screenshots/readme/macos-library.png) | ![Mac reader with a two-page spread](docs/screenshots/readme/macos-reader.png) | ![Mac Settings screen with app and reader theme controls](docs/screenshots/readme/macos-settings.png) |

Read the [privacy policy](https://nodusresearch.com/reader/privacy/) for details about local storage, optional iCloud sync and external services. Model terms are listed in [MODEL_LICENSES.md](MODEL_LICENSES.md).
