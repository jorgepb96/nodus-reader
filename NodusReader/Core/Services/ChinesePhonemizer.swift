// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

/// Mandarin text to the phonemes Kokoro's Chinese voices were trained on.
///
/// Kokoro's upstream pipeline (misaki) segments words, looks their pinyin up
/// and writes each syllable in IPA with an arrow for its tone. This does the
/// same offline: the system segments the words, Unicode's Unihan table reads
/// the characters, and a small network (g2pM) chooses between the readings of
/// a character that has several (`了` le/liǎo, `还` hái/huán) from its sentence.
/// 一 and 不 change tone with the next syllable; the third-tone change is left
/// to the model, which already makes it.
enum ChineseG2P {
    /// One word, or one punctuation mark, with its phonemes.
    struct Unit: Equatable {
        var text: String
        var phonemes: String
        var isMark = false
    }

    /// Phonemes for `text` as one string.
    static func phonemize(_ text: String, english: ((String) -> String)? = nil) -> String {
        joined(units(of: text, english: english))
    }

    /// Words separated by spaces, marks attached to the side they belong to.
    static func joined(_ units: some Sequence<Unit>) -> String {
        var output = ""
        for unit in units {
            let opens = unit.isMark && (unit.phonemes == "“" || unit.phonemes == "(")
            let attaches = unit.isMark && !opens
            if !output.isEmpty, !attaches, !output.hasSuffix("“"), !output.hasSuffix("(") { output += " " }
            output += unit.phonemes
        }
        return output
    }

    /// The words and marks of `text`. `english` gives the phonemes of a run of
    /// Latin letters; without it the run is left out.
    static func units(of text: String, english: ((String) -> String)? = nil) -> [Unit] {
        guard let lexicon = ChineseLexicon.shared else { return [] }
        let characters = Array(ChineseTextNormalizer.normalize(text))
        var units: [Unit] = []
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if isHan(character) {
                var end = index
                while end < characters.count, isHan(characters[end]) { end += 1 }
                units += words(in: characters, range: index..<end, lexicon: lexicon)
                index = end
            } else if isLatin(character) {
                var end = index
                while end < characters.count,
                      isLatin(characters[end]) || continuesLatin(characters, at: end) { end += 1 }
                let run = String(characters[index..<end])
                let phonemes = english?(run).trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !phonemes.isEmpty { units.append(Unit(text: run, phonemes: phonemes)) }
                index = end
            } else {
                if let mark = marks[character] {
                    // "……" and "？！" are one pause each.
                    if units.last?.isMark == true, units.last?.phonemes == mark {} else {
                        units.append(Unit(text: String(character), phonemes: mark, isMark: true))
                    }
                }
                index += 1
            }
        }
        return units
    }

    private static let marks: [Character: String] = [
        "，": ",", ",": ",", "、": ",", "。": ".", "．": ".", ".": ".", "｡": ".", "！": "!", "!": "!", "？": "?", "?": "?",
        "：": ":", ":": ":", "；": ";", ";": ";", "…": "…", "—": "—", "–": "—", "―": "—",
        "“": "“", "”": "”", "「": "“", "」": "”", "『": "“", "』": "”", "《": "“", "》": "”", "〈": "“", "〉": "”",
        "«": "“", "»": "”", "【": "“", "】": "”", "（": "(", "）": ")", "(": "(", ")": ")"
    ]

    static func isHan(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        return switch scalar.value {
        case 0x3007, 0x3400...0x4DBF, 0x4E00...0x9FFF: true
        default: false
        }
    }

    private static func isLatin(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        return character.isLetter && scalar.value < 0x0250
    }

    /// A space, apostrophe, hyphen or period between two Latin words ("Mr. Smith").
    private static func continuesLatin(_ characters: [Character], at index: Int) -> Bool {
        guard " '’-.&".contains(characters[index]), index + 1 < characters.count else { return false }
        if isLatin(characters[index + 1]) { return true }
        return characters[index + 1] == " " && index + 2 < characters.count && isLatin(characters[index + 2])
    }

    // MARK: Words

    private struct Syllable {
        var character: Character
        var pinyin: String
        var tone: Character { pinyin.last ?? "5" }
    }

    private static func words(in characters: [Character], range: Range<Int>, lexicon: ChineseLexicon) -> [Unit] {
        let run = Array(characters[range])
        let readings = lexicon.contextualReadings(in: characters, range: range)
        var syllables: [Syllable] = []
        var lengths: [Int] = []
        for word in segment(run, lexicon: lexicon) {
            let start = syllables.count
            let known = lexicon.words[String(word)]
            for (offset, character) in word.enumerated() {
                let pinyin = known?[offset] ?? readings[start + offset] ?? lexicon.characters[character] ?? ""
                syllables.append(Syllable(character: character, pinyin: pinyin))
            }
            applyNeutralTones(&syllables, word: start..<syllables.count, isUnstressed: lexicon.unstressed.contains(String(word)))
            lengths.append(word.count)
        }
        applyParticles(&syllables, lengths: lengths)
        applyToneChanges(&syllables, lengths: lengths)
        var units: [Unit] = []
        var start = 0
        for length in lengths {
            let word = syllables[start..<(start + length)]
            start += length
            let phonemes = word.compactMap { lexicon.phonemes(forPinyin: $0.pinyin) }.joined()
            if !phonemes.isEmpty { units.append(Unit(text: String(word.map(\.character)), phonemes: phonemes)) }
        }
        return units
    }

    /// The system's Chinese word boundaries, with the everyday words it splits
    /// (还|钱) put together.
    private static func segment(_ run: [Character], lexicon: ChineseLexicon) -> [[Character]] {
        let text = String(run) as NSString
        var pieces: [[Character]] = []
        let locale = Locale(identifier: "zh-Hans") as CFLocale
        if let tokenizer = CFStringTokenizerCreate(nil, text as CFString, CFRange(location: 0, length: text.length),
                                                   kCFStringTokenizerUnitWord, locale) {
            while CFStringTokenizerAdvanceToNextToken(tokenizer) != [] {
                let range = CFStringTokenizerGetCurrentTokenRange(tokenizer)
                pieces.append(Array(text.substring(with: NSRange(location: range.location, length: range.length))))
            }
        }
        // Never lose a character, whatever the tokenizer skipped.
        if pieces.reduce(0, { $0 + $1.count }) != run.count { pieces = run.map { [$0] } }
        var words: [[Character]] = []
        for piece in pieces {
            // 不|得|了 needs the two words before it.
            let length = [2, 1].first { length in
                words.count >= length && lexicon.words[String(words.suffix(length).joined() + piece)] != nil
            } ?? 0
            let word = Array(words.suffix(length).joined()) + piece
            words.removeLast(length)
            words.append(word)
        }
        return words
    }

    // MARK: Tones

    /// Particles and suffixes that never carry a tone.
    private static let particles: Set<Character> = ["们", "吗", "呢", "吧", "嘛", "呀", "啦", "喽", "么"]
    /// Doubled words whose second syllable is unstressed (妈妈, 看看).
    private static let doubled: Set<Character> = Set("妈爸爷奶哥姐弟妹叔伯婆公舅姑嫂太宝星猩看试听想说走问写坐等谢")
    /// 儿 said as a syllable of its own rather than as the r ending.
    private static let fullEr: Set<String> = ["女儿", "婴儿", "幼儿", "孤儿", "少儿", "胎儿", "健儿", "宠儿", "男儿", "孩儿", "患儿"]

    /// 子 with its full tone: "child", "particle" or "seed" rather than the noun ending.
    private static let fullZi: Set<String> = [
        "男子", "女子", "分子", "原子", "电子", "量子", "离子", "质子", "中子", "粒子", "光子", "因子", "莲子", "瓜子", "种子", "棋子",
        "孔子", "老子", "庄子", "孟子", "荀子", "墨子", "韩非子", "君子", "天子", "太子", "王子", "公子", "弟子", "父子", "母子", "才子",
        "学子", "孝子", "独生子", "长子", "次子", "赤子", "游子", "浪子", "逆子", "精子", "卵子"
    ]

    private static func applyNeutralTones(_ syllables: inout [Syllable], word: Range<Int>, isUnstressed: Bool) {
        func soften(_ index: Int) {
            guard !syllables[index].pinyin.isEmpty else { return }
            syllables[index].pinyin = syllables[index].pinyin.dropLast() + "5"
        }
        if isUnstressed, let last = word.last { soften(last) }
        for index in word where particles.contains(syllables[index].character) && (index > word.lowerBound || word.count == 1) {
            soften(index)
        }
        if word.count == 2, syllables[word.lowerBound].character == syllables[word.lowerBound + 1].character,
           doubled.contains(syllables[word.lowerBound].character) {
            soften(word.lowerBound + 1)
        }
        if word.count > 1, let last = word.last, syllables[last].character == "子",
           !fullZi.contains(String(syllables[word].map(\.character))) {
            soften(last)
        }
        if word.count > 1, let last = word.last, syllables[last].character == "儿",
           !fullEr.contains(String(syllables[word].map(\.character).suffix(2))) {
            soften(last)
        }
    }

    /// 地 after a doubled word (慢慢地) and 得 before a degree (高兴得很,
    /// 高兴得不得了) are particles.
    private static func applyParticles(_ syllables: inout [Syllable], lengths: [Int]) {
        var start = 0
        for length in lengths {
            defer { start += length }
            guard length == 1, start > 0 else { continue }
            if syllables[start].character == "地", start > 1,
               syllables[start - 1].character == syllables[start - 2].character {
                syllables[start].pinyin = "de5"
            } else if syllables[start].character == "得", start + 1 < syllables.count {
                let following = String(syllables[(start + 1)...].prefix(3).map(\.character))
                if ["很", "太", "不得了", "不行", "要命", "多"].contains(where: following.hasPrefix) {
                    syllables[start].pinyin = "de5"
                }
            }
        }
    }

    private static let numerals = Set("零〇一二三四五六七八九十百千万亿两点")
    private static let demonstratives = Set("这那每哪某另任")

    /// 不 is said bú before a fourth tone. 一 is said yí before a fourth tone and
    /// yì before the others, except in numbers, ordinals, dates and at the end of a word.
    private static func applyToneChanges(_ syllables: inout [Syllable], lengths: [Int]) {
        var wordEnds: Set<Int> = []
        var position = 0
        for length in lengths {
            position += length
            if length > 1 { wordEnds.insert(position - 1) }
        }
        for index in syllables.indices {
            let character = syllables[index].character
            guard character == "不" || character == "一" else { continue }
            let previous = index > 0 ? syllables[index - 1].character : nil
            let next = index + 1 < syllables.count ? syllables[index + 1] : nil
            // 看一看, 好不好
            if let previous, let next, previous == next.character, previous != "得",
               !numerals.contains(previous) {
                syllables[index].pinyin = character == "不" ? "bu5" : "yi5"
                continue
            }
            // 个 is written without a tone but behaves as a fourth one: yí gè.
            let beforeFourth = next.map { $0.tone == "4" || $0.character == "个" } ?? false
            if character == "不" {
                syllables[index].pinyin = beforeFourth ? "bu2" : "bu4"
                continue
            }
            let isNumber = previous.map { numerals.contains($0) || $0 == "第" } ?? false
                || next.map { "零〇一二三四五六七八九十点月号".contains($0.character) } ?? true
            let closesWord = wordEnds.contains(index) && !(previous.map(demonstratives.contains) ?? false)
            syllables[index].pinyin = isNumber || closesWord ? "yi1" : beforeFourth ? "yi2" : "yi4"
        }
    }
}

// MARK: - Readings and network

/// The pronunciation data in `Resources/KokoroChinese`, built by
/// `tools/kokoro-chinese/generate.py`.
final class ChineseLexicon: Sendable {
    static let shared = ChineseLexicon()

    /// Pinyin without its tone, to IPA with `0` where the tone goes.
    private let syllables: [String: String]
    /// Most common reading of a character.
    let characters: [Character: String]
    /// Readings the network may choose between.
    private let polyphones: [Character: [(reading: String, output: Int)]]
    /// Words read without asking the network: pypinyin's phrases and a few everyday ones.
    let words: [String: [String]]
    /// Words whose second syllable is unstressed (朋友, 事情).
    let unstressed: Set<String>
    private let network: ChinesePolyphoneNetwork

    private init?() {
        guard let table = Bundle.main.url(forResource: "ChinesePinyin", withExtension: "txt"),
              let text = try? String(contentsOf: table, encoding: .utf8),
              let weights = Bundle.main.url(forResource: "ChinesePolyphones", withExtension: "bin"),
              let data = try? Data(contentsOf: weights) else { return nil }
        var section = ""
        var syllables: [String: String] = [:]
        var characters: [Character: String] = [:]
        var choices: [Character: [String]] = [:]
        var words: [String: [String]] = [:]
        var unstressed: Set<String> = []
        var inputs: [Character: Int] = [:]
        // Some inputs are canonically equal, so `inputs` holds fewer entries.
        var vocabulary = 0
        var outputs: [String: Int] = [:]
        for line in text.split(separator: "\n") {
            if line.hasPrefix("# ") {
                section = String(line.dropFirst(2))
                continue
            }
            let fields = line.split(separator: " ")
            guard let key = fields.first else { continue }
            switch section {
            case "syllable" where fields.count == 2: syllables[String(key)] = String(fields[1])
            case "characters" where fields.count == 2:
                let reading = String(key)
                for character in fields[1] { characters[character] = reading }
            case "polyphones": choices[Character(String(key))] = fields.dropFirst().map(String.init)
            case "words": words[String(key)] = fields.dropFirst().map(String.init)
            case "unstressed": unstressed = Set(fields.map(String.init))
            // The first four inputs are padding, unknown, start and end.
            case "network characters":
                vocabulary = fields.count + 4
                for (index, field) in fields.enumerated() where inputs[Character(String(field))] == nil {
                    inputs[Character(String(field))] = index + 4
                }
            case "network classes":
                for (index, field) in fields.enumerated() { outputs[String(field)] = index }
            default: break
            }
        }
        guard let network = ChinesePolyphoneNetwork(data: data, inputs: inputs, vocabulary: vocabulary,
                                                     outputs: outputs.count) else { return nil }
        self.syllables = syllables
        self.characters = characters
        self.words = words
        self.unstressed = unstressed
        self.network = network
        polyphones = choices.mapValues { readings in
            readings.compactMap { reading in outputs[reading].map { (reading, $0) } }
        }
    }

    /// `hao3` to `xau↓`.
    func phonemes(forPinyin pinyin: String) -> String? {
        guard let tone = pinyin.last, let template = syllables[String(pinyin.dropLast())] else { return nil }
        let arrow = switch tone {
        case "1": "→"
        case "2": "↗"
        case "3": "↓"
        case "4": "↘"
        default: ""
        }
        return template.replacingOccurrences(of: "0", with: arrow)
    }

    /// For each character in `range`, the reading its sentence asks for, or nil
    /// when it has only one.
    func contextualReadings(in text: [Character], range: Range<Int>) -> [String?] {
        guard text[range].contains(where: { polyphones[$0] != nil }) else {
            return Array(repeating: nil, count: range.count)
        }
        // Enough context on both sides without reading a whole page.
        let window = max(0, range.lowerBound - 40)..<min(text.count, range.upperBound + 40)
        let positions = range.filter { polyphones[text[$0]] != nil }
        let scores = network.scores(for: Array(text[window]), at: positions.map { $0 - window.lowerBound })
        var result = [String?](repeating: nil, count: range.count)
        for (position, score) in zip(positions, scores) {
            result[position - range.lowerBound] = polyphones[text[position]]?
                .max { score[$0.output] < score[$1.output] }?.reading
        }
        return result
    }
}

/// g2pM's network (Park et al., 2020; Apache-2.0): one bidirectional LSTM of 32
/// units over the sentence's characters and two dense layers. Small enough to
/// run on the CPU in about a millisecond.
struct ChinesePolyphoneNetwork: Sendable {
    private static let embedding = 64
    private static let hidden = 32

    private let inputs: [Character: Int]
    private let outputs: Int
    private let embeddings: [Float]
    private let forward: Cell
    private let backward: Cell
    private let dense: (weight: [Float], bias: [Float])
    private let output: (weight: [Float], bias: [Float])

    private struct Cell {
        var input: [Float]
        var state: [Float]
        var bias: [Float]
    }

    init?(data: Data, inputs: [Character: Int], vocabulary: Int, outputs: Int) {
        let (e, h) = (Self.embedding, Self.hidden)
        let count = vocabulary * e + 2 * (4 * h * e + 4 * h * h + 8 * h) + h * 2 * h + h + outputs * h + outputs
        guard data.count == count * 2 else { return nil }
        let values: [Float] = data.withUnsafeBytes { raw in
            (0..<count).map { Self.float(half: UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 2, as: UInt16.self))) }
        }
        var offset = 0
        func take(_ size: Int) -> [Float] {
            defer { offset += size }
            return Array(values[offset..<(offset + size)])
        }
        func cell() -> Cell {
            let input = take(4 * h * e), state = take(4 * h * h), first = take(4 * h), second = take(4 * h)
            return Cell(input: input, state: state, bias: zip(first, second).map(+))
        }
        self.inputs = inputs
        self.outputs = outputs
        embeddings = take(vocabulary * e)
        forward = cell()
        backward = cell()
        dense = (take(h * 2 * h), take(h))
        output = (take(outputs * h), take(outputs))
    }

    /// `Float16` does not exist on Intel Macs.
    static func float(half: UInt16) -> Float {
        let sign: Float = half & 0x8000 == 0 ? 1 : -1
        let exponent = Int(half >> 10) & 0x1F
        let fraction = Float(half & 0x3FF)
        if exponent == 0 { return sign * fraction * 0x1p-24 }
        return sign * (1 + fraction / 1024) * Float(sign: .plus, exponent: exponent - 15, significand: 1)
    }

    /// One row of class scores per position in `text`.
    func scores(for text: [Character], at positions: [Int]) -> [[Float]] {
        let ids = [2] + text.map { inputs[$0] ?? 1 } + [3]
        let ahead = run(forward, ids: ids)
        let behind = Array(run(backward, ids: ids.reversed()).reversed())
        return positions.map { position in
            let features = ahead[position + 1] + behind[position + 1]
            let hidden = Self.multiply(dense.weight, features, adding: dense.bias).map { max(0, $0) }
            return Self.multiply(output.weight, hidden, adding: output.bias)
        }
    }

    private func run(_ cell: Cell, ids: [Int]) -> [[Float]] {
        let h = Self.hidden
        var state = [Float](repeating: 0, count: h)
        var memory = state
        return ids.map { id in
            let start = id * Self.embedding
            let input = Array(embeddings[start..<(start + Self.embedding)])
            var gates = Self.multiply(cell.input, input, adding: cell.bias)
            gates = Self.multiply(cell.state, state, adding: gates)
            for unit in 0..<h {
                let write = Self.sigmoid(gates[unit]), keep = Self.sigmoid(gates[h + unit])
                memory[unit] = keep * memory[unit] + write * tanh(gates[2 * h + unit])
                state[unit] = Self.sigmoid(gates[3 * h + unit]) * tanh(memory[unit])
            }
            return state
        }
    }

    private static func sigmoid(_ value: Float) -> Float { 1 / (1 + exp(-value)) }

    /// `matrix` (rows of `vector.count`) times `vector`, plus `bias`.
    private static func multiply(_ matrix: [Float], _ vector: [Float], adding bias: [Float]) -> [Float] {
        var result = bias
        matrix.withUnsafeBufferPointer { matrix in
            vector.withUnsafeBufferPointer { vector in
                for row in result.indices {
                    var sum: Float = 0
                    let start = row * vector.count
                    for column in 0..<vector.count { sum += matrix[start + column] * vector[column] }
                    result[row] += sum
                }
            }
        }
        return result
    }
}

// MARK: - Numbers and symbols

/// Writes digits and symbols the way they are read, and traditional
/// characters in the simplified form the dictionary uses.
enum ChineseTextNormalizer {
    static func normalize(_ text: String) -> String {
        var text = text.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? text
        // Full-width digits, letters and percent signs only: punctuation keeps its form.
        text = String(String.UnicodeScalarView(text.unicodeScalars.map { scalar in
            switch scalar.value {
            case 0xFF10...0xFF19, 0xFF21...0xFF3A, 0xFF41...0xFF5A, 0xFF05, 0xFF0F:
                Unicode.Scalar(scalar.value - 0xFEE0) ?? scalar
            default: scalar
            }
        }))
        guard text.contains(where: { $0.isASCII && $0.isNumber }) else { return text }
        let decimal = #"\d+(?:\.\d+)?"#
        text = replace(#"(?<=\d),(?=\d{3}(?!\d))"#, in: text) { _ in "" }
        text = replace(#"(?<!\d)(\d{4}|\d{2})(?=年)"#, in: text) { groups in
            // 1937年 is read digit by digit; 20年 is usually twenty years.
            groups[1].count == 4 ? digits(groups[1]) : number(groups[1])
        }
        text = replace(#"(\d{1,2}):(\d{2})(?!\d)"#, in: text) { groups in
            let minutes = groups[2] == "00" ? "整" : number(groups[2]) + "分"
            return (groups[1] == "2" ? "两" : number(groups[1])) + "点" + minutes
        }
        text = replace("(?<![\\d\\p{L}])[-−](?=\\d)", in: text) { _ in "负" }
        text = replace("(\(decimal))\\s*%", in: text) { "百分之" + number($0[1]) }
        text = replace("(\(decimal))\\s*(?:°C|℃)", in: text) { number($0[1]) + "摄氏度" }
        text = replace(#"(?<![\d/])(\d+)/(\d+)(?![\d/])"#, in: text) { number($0[2]) + "分之" + number($0[1]) }
        text = replace("(?<=\\d)\\s*[-–—~～]\\s*(?=\\d)", in: text) { _ in "到" }
        text = replace(#"(?<![\d.])2(?=[个本只条张位名次件岁天块种棵句间座把家倍])"#, in: text) { _ in "两" }
        return replace(decimal, in: text) { number($0[0]) }
    }

    private static let numerals = Array("零一二三四五六七八九").map(String.init)

    static func digits(_ text: String) -> String {
        text.compactMap { $0.wholeNumberValue }.map { numerals[$0] }.joined()
    }

    static func number(_ text: String) -> String {
        let parts = text.split(separator: ".", maxSplits: 1).map(String.init)
        guard let whole = parts.first else { return "" }
        // Telephone numbers, codes and anything written with a leading zero.
        let isCode = whole.count > 12 || (whole.count > 1 && whole.hasPrefix("0"))
        let integer = isCode ? digits(whole) : Int(whole).map(integer) ?? digits(whole)
        return parts.count > 1 ? integer + "点" + digits(parts[1]) : integer
    }

    static func integer(_ value: Int) -> String {
        guard value > 0 else { return "零" }
        var groups: [Int] = []
        var rest = value
        while rest > 0 {
            groups.append(rest % 10_000)
            rest /= 10_000
        }
        var result = ""
        var needsZero = false
        for (index, group) in groups.enumerated().reversed() {
            if group == 0 {
                needsZero = !result.isEmpty
                continue
            }
            if !result.isEmpty, needsZero || group < 1000 { result += "零" }
            result += thousands(group) + ["", "万", "亿"][min(index, 2)]
            needsZero = false
        }
        // 十二, not 一十二.
        return result.hasPrefix("一十") ? String(result.dropFirst()) : result
    }

    private static func thousands(_ value: Int) -> String {
        var result = ""
        var pendingZero = false
        for (unit, name) in [(1000, "千"), (100, "百"), (10, "十"), (1, "")] {
            let digit = value / unit % 10
            if digit == 0 {
                pendingZero = !result.isEmpty
            } else {
                if pendingZero { result += "零" }
                result += numerals[digit] + name
                pendingZero = false
            }
        }
        return result
    }

    private static func replace(_ pattern: String, in text: String, with body: ([String]) -> String) -> String {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return text }
        let source = text as NSString
        var result = ""
        var last = 0
        for match in expression.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            result += source.substring(with: NSRange(location: last, length: match.range.location - last))
            result += body((0..<match.numberOfRanges).map {
                match.range(at: $0).location == NSNotFound ? "" : source.substring(with: match.range(at: $0))
            })
            last = NSMaxRange(match.range)
        }
        return result + source.substring(from: last)
    }
}
