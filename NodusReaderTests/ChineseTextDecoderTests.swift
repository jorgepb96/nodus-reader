// SPDX-License-Identifier: AGPL-3.0-only
import Foundation
import SwiftData
import Testing
@testable import Nodus_Reader

private let simplified = "第一章　黎明\n\n　　他走进房间，看见桌上放着一封信。“你是谁？”他问。没有人回答。\n\n　　第二天早上，天晴了。他打开信，读了起来：“山路很长。”"
private let traditional = "第一章　黎明\n\n　　他走進房間，看見桌上放著一封信。「你是誰？」他問。沒有人回答。第二天早上，天晴了。"

private func encoding(_ value: CFStringEncodings) -> String.Encoding {
    String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(value.rawValue)))
}

@Test func chineseTextFilesInOlderEncodingsAreReadable() throws {
    for (text, value) in [(simplified, CFStringEncodings.GB_18030_2000), (traditional, .GB_18030_2000),
                          (traditional, .big5_HKSCS_1999)] {
        let data = try #require(text.data(using: encoding(value)))
        #expect(TextFileDecoder.decode(data) == text)
    }
    #expect(TextFileDecoder.decode(Data(simplified.utf8)) == simplified)
}

@Test func aCutOrDamagedChineseFileKeepsItsText() throws {
    var data = try #require(simplified.data(using: encoding(.GB_18030_2000)))
    data.removeLast()
    let text = try #require(TextFileDecoder.decode(data))
    #expect(text.hasPrefix("第一章　黎明"))
    #expect(text.contains("他打开信，读了起来"))
}

@Test func otherLanguagesAreNotTakenForChinese() throws {
    let western = ["—¿Dónde está el niño? —preguntó él. «Aquí», respondió ella. Mañana será otro día.",
                   "¿Vienes? ¿Donde? «Aqui» ¡No! ¿Seguro?",
                   "« Où êtes-vous né ? » demanda-t-elle, près du château où l’été dernier…",
                   "Über die Straße gehen süße Mädchen. Größe, Äpfel, Öl.",
                   "Não há ninguém na região; a ação começou às três. Coração, pão, mãe."]
    for text in western {
        #expect(TextFileDecoder.decode(try #require(text.data(using: .windowsCP1252))) == text)
    }
    let others: [(String, String.Encoding)] = [
        ("Он вошёл в комнату и увидел на столе письмо.", .windowsCP1251),
        ("彼は部屋に入り、机の上に手紙があるのを見た。", .shiftJIS),
        ("彼は部屋に入り、机の上に手紙があるのを見た。", .japaneseEUC),
        ("그는 방에 들어가 책상 위에 편지를 보았다.", encoding(.EUC_KR))]
    for (text, encoding) in others {
        #expect(ChineseTextDecoder.family(of: try #require(text.data(using: encoding))) == nil)
    }
}

/// A book imported by an earlier build: its file is right, what was saved with it is not.
@Test @MainActor func aMisreadChineseBookIsRepairedWhenOpened() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("NodusChinese-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let container = try Persistence.makeContainer(inMemory: true)
    let store = FileStore(root: root)
    let library = LibraryService(context: container.mainContext, fileStore: store)
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("novel-\(UUID().uuidString).txt")
    defer { try? FileManager.default.removeItem(at: file) }
    let data = try #require(simplified.data(using: encoding(.GB_18030_2000)))
    try data.write(to: file)
    let book = try #require(await library.importFiles([file]) { _ in }.imported.first)
    #expect(VoiceCatalog.languageCode(book.language) == "zh")
    #expect(book.searchText.contains("他走进房间"))

    book.language = "is"
    book.searchText = String(data: data, encoding: .isoLatin1) ?? ""
    let title = book.title
    let chapters = try await BookTextLoader.loadChapters(for: book, fileStore: store)
    library.refreshChapterTitlesIfNeeded(book, chapters: chapters)
    #expect(VoiceCatalog.languageCode(book.language) == "zh")
    #expect(book.searchText.contains("他走进房间"))
    #expect(book.title == title)

    // A language the user chose later is theirs.
    book.language = "yue"
    library.refreshChapterTitlesIfNeeded(book, chapters: chapters)
    #expect(book.language == "yue")
}

#if os(iOS)
@Test @MainActor func aSlowVoiceHasTimeToLoad() {
    #expect(SystemSpeech.loadingLimit >= .seconds(45))
    #expect(SystemSpeech.gapLimit < SystemSpeech.loadingLimit)
}
#endif
