// SPDX-License-Identifier: AGPL-3.0-only
import AVFoundation
import Foundation
import Testing
@testable import Nodus_Reader

@Suite struct KokoroChineseTests {
    @Test func phonemesMatchKokorosOwnPipeline() {
        // Reference: misaki 0.9.4 `ZHG2P`, the phonemizer Kokoro 1.0 was trained with.
        #expect(ChineseG2P.phonemize("时候既然是深冬，") .hasPrefix("ʂɨ↗xou ʨi↘ɻa↗n ʂɨ↘ ʂə→ntʊ→ŋ,"))
        #expect(ChineseG2P.phonemize("我们明天去美术馆看展览。") == "wo↓mən mi↗ŋtʰjɛ→n ʨʰy↘ mei↓ʂu↘kwa↓n kʰa↘n ꭧa↓nla↓n.")
        #expect(ChineseG2P.phonemize("") == "")
        #expect(ChineseG2P.phonemize("……") == "…")
    }

    /// The same character read two ways, by its word and by its sentence.
    @Test(arguments: [
        ("银行行长", "i↗nxa↗ŋ xa↗ŋꭧa↓ŋ"),
        ("长大以后", "ꭧa↓ŋta↘"),
        ("他还没有还钱", "xai↗ mei↗jou↓ xwa↗n"),
        ("他慢慢地走了", "ma↘nma↘n tɤ"),
        ("高兴得不得了", "tɤ pu↘tɤ↗"),
        ("後來他們還沒有還錢", "xai↗ mei↗jou↓ xwa↗n")
    ])
    func readsCharactersInContext(text: String, expected: String) {
        let phonemes = ChineseG2P.phonemize(text)
        #expect(phonemes.contains(expected), "\(text): \(phonemes)")
    }

    @Test(arguments: [
        ("一个人", "i↗"), ("一天", "i↘"), ("第一名", "ti↘i→"), ("不对", "pu↗"), ("不好", "pu↘"), ("好不好", "xau↓ pu"),
        ("看一看", "i kʰa↘n")
    ])
    func changesTheToneOfYiAndBu(text: String, expected: String) {
        let phonemes = ChineseG2P.phonemize(text).replacingOccurrences(of: " ", with: "")
        #expect(phonemes.contains(expected.replacingOccurrences(of: " ", with: "")), "\(text): \(phonemes)")
    }

    @Test(arguments: [
        ("1937年7月7日", "一九三七年七月七日"), ("2个人", "两个人"), ("12个人", "十二个人"), ("３２５页", "三百二十五页"),
        ("40%", "百分之四十"), ("3.14", "三点一四"), ("8:30", "八点三十分"), ("2:05", "两点零五分"), ("10005", "一万零五"),
        ("1,234,567", "一百二十三万四千五百六十七"), ("100000000", "一亿"), ("100010000", "一亿零一万"), ("3-5页", "三到五页"),
        ("1/2", "二分之一"), ("-3℃", "负三摄氏度"), ("007", "零零七"), ("13800138000123", "一三八零零一三八零零零一二三")
    ])
    func writesNumbersAsTheyAreRead(text: String, expected: String) {
        #expect(ChineseTextNormalizer.normalize(text) == expected)
    }

    @Test func readsEnglishInsideChineseOnlyWithAnEnglishReader() {
        var runs: [String] = []
        let phonemes = ChineseG2P.phonemize("他用iPhone给Mr. Smith打电话") { runs.append($0); return "X" }
        #expect(runs == ["iPhone", "Mr. Smith"])
        #expect(phonemes.contains(" X "))
        #expect(!ChineseG2P.phonemize("他用iPhone").contains("i P"))
    }

    @Test func piecesFitTheModelAndKeepEveryCharacter() {
        let text = String(repeating: "时候既然是深冬，渐近故乡时，天气又阴晦了，冷风吹进船舱中，呜呜的响，", count: 4)
            + String(repeating: "从篷隙向外一望苍黄的天底下远近横着几个萧索的荒村", count: 3) + "。"
        let pieces = KokoroChinese.pieces(of: text)
        #expect(pieces.count > 1)
        #expect(pieces.allSatisfy { !$0.phonemes.isEmpty && $0.phonemes.count <= KokoroSpanish.maxPhonemes })
        #expect(pieces.map(\.text).joined() == text)
        #expect(KokoroChinese.pieces(of: "……！").isEmpty)
        let english = KokoroChinese.pieces(of: "他说A long run。") { _ in String(repeating: "abcdefg ", count: 60) }
        #expect(english.allSatisfy { $0.phonemes.count <= KokoroSpanish.maxPhonemes })
    }

    @Test @MainActor func offersTheMandarinVoices() {
        let voices = ModelManager.kokoroVoices.filter { $0.language == "zh-CN" }
        #expect(voices.map(\.name) == ["Xiaobei", "Xiaoxiao", "Xiaoyi", "Yunjian", "Yunxi", "Yunxia", "Yunyang"])
        #expect(voices.filter { $0.gender == .female }.count == 3)
        #expect(voices.allSatisfy { KokoroChinese.isChineseVoice(String($0.id.dropFirst("kokoro:".count))) })
        #expect(!KokoroChinese.isChineseVoice("ef_dora"))
    }

    @Test func chinesePunctuationSetsThePauses() {
        #expect(NarrationPCM.endsClause("他走了。") && NarrationPCM.endsClause("他说：「走吧！」") && !NarrationPCM.endsClause("他走"))
        #expect(NarrationPacing.pause(after: "你怎么会来？", before: "他问。", newParagraph: false) == 0.38)
        let long = "时候既然是深冬渐近故乡时天气又阴晦了。" as NSString
        let text = "\(long)\(long)" as NSString
        let ranges = [NSRange(location: 0, length: long.length), NSRange(location: long.length, length: long.length)]
        #expect(NarrationPacing.joiningShortSentences(ranges, in: text) == ranges)
    }

    /// Every Mandarin voice on the real model. Opt in with
    /// `TEST_RUNNER_NODUS_MODEL_DOWNLOAD_TESTS=1` and a Kokoro bundle installed under
    /// `TEST_RUNNER_CFFIXED_USER_HOME`; `TEST_RUNNER_NODUS_KOKORO_ZH_OUT=<folder>` keeps
    /// the audio, to be checked with a speech recognizer.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["NODUS_MODEL_DOWNLOAD_TESTS"] == "1"), .timeLimit(.minutes(10)))
    @MainActor func kokoroNarratesChinese() async throws {
        let suite = "nodus.tests.kokoro-zh.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let manager = ModelManager(voices: VoiceCatalog(defaults: defaults), defaults: defaults, discoverSystemVoices: false)
        let kokoro = try #require(manager.models.first { $0.engine == .kokoro })
        try #require(manager.isInstalled(kokoro), "Install Kokoro first (modelDownloadsSynthesizeAndAlignWithText)")
        _ = await ModelManager.installMissingKokoroVoices()
        manager.selectModel(kokoro)
        let sentences = [
            "我冒了严寒，回到相隔二千余里，别了二十余年的故乡去。",
            "时候既然是深冬，渐近故乡时，天气又阴晦了，冷风吹进船舱中，呜呜的响。",
            "“你怎么会来？”他轻轻地问，“我还以为你已经走了。”",
            "老人慢慢地站起来，把窗户关上，一句话也没有说。",
            "1937年7月7日，银行行长长途跋涉，终于到了重庆。",
            "她觉得不对，便一个人走了出去，看看外面到底发生了什么事情。",
            "院子里有两棵树，一棵是枣树，还有一棵也是枣树。",
            "这本书一共有325页，他只用了40%的时间就读完了。",
            "孩子们高兴得不得了，跑来跑去，笑个不停。",
            "要是你愿意，我们明天早上八点半一起去美术馆看展览。",
            "他用iPhone给Mr. Smith打了一个电话。"
        ]
        let output = ProcessInfo.processInfo.environment["NODUS_KOKORO_ZH_OUT"].map { URL(fileURLWithPath: $0) }
        for voice in kokoro.voices where voice.language == "zh-CN" {
            for (index, sentence) in sentences.enumerated() {
                let audio = try await manager.synthesize(sentence, voiceID: voice.id, engine: .kokoro)
                let duration = Double(audio.samples.count) / audio.sampleRate
                #expect(duration > 2 && duration < 20, "\(voice.name) produced \(duration) s for sentence \(index)")
                #expect(audio.samples.contains { abs($0) > 0.01 }, "\(voice.name) produced silence")
                let timings = AudioWordAligner.align(text: sentence, samples: audio.samples, sampleRate: audio.sampleRate)
                #expect(timings.count == AudioWordAligner.words(in: sentence).count)
                guard let output else { continue }
                let format = try #require(AVAudioFormat(standardFormatWithSampleRate: audio.sampleRate, channels: 1))
                let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(audio.samples.count)))
                buffer.frameLength = AVAudioFrameCount(audio.samples.count)
                audio.samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: $0.count) }
                try AVAudioFile(forWriting: output.appendingPathComponent("\(voice.id.dropFirst(7))-\(index).wav"),
                                settings: format.settings).write(from: buffer)
            }
        }
    }
}
