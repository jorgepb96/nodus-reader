// SPDX-License-Identifier: AGPL-3.0-only
import Foundation
import KokoroTTS

/// Mandarin narration on the installed Kokoro engine, the way `KokoroSpanish`
/// does Spanish: `ChineseG2P` writes the phonemes and the same Core ML model
/// speaks them with its Chinese voices.
enum KokoroChinese {
    /// Kokoro's Mandarin voice files: `z` = Mandarin, `f`/`m` = female/male.
    static func isChineseVoice(_ name: String) -> Bool {
        name.hasPrefix("zf_") || name.hasPrefix("zm_")
    }

    /// `text` cut after punctuation, then between words, into pieces whose
    /// phonemes fit one synthesis call.
    static func pieces(of text: String, english: ((String) -> String)? = nil) -> [(text: String, phonemes: String)] {
        var clauses: [[ChineseG2P.Unit]] = [[]]
        for unit in ChineseG2P.units(of: text, english: english) {
            // A closing mark stays with its clause, an opening one starts the next.
            if !unit.isMark, let last = clauses.last?.last, last.isMark, !["“", "("].contains(last.phonemes) {
                clauses.append([])
            } else if unit.isMark, ["“", "("].contains(unit.phonemes), clauses.last?.isEmpty == false {
                clauses.append([])
            }
            clauses[clauses.count - 1].append(unit)
        }

        func fits(_ units: [ChineseG2P.Unit]) -> Bool {
            ChineseG2P.joined(units).count <= KokoroSpanish.maxPhonemes
        }
        var pieces: [[ChineseG2P.Unit]] = []
        var pending: [ChineseG2P.Unit] = []
        for clause in clauses {
            if fits(pending + clause) {
                pending += clause
                continue
            }
            if !pending.isEmpty { pieces.append(pending) }
            pending = []
            if fits(clause) {
                pending = clause
                continue
            }
            for unit in clause.flatMap(split) {
                if !fits(pending + [unit]), !pending.isEmpty {
                    pieces.append(pending)
                    pending = []
                }
                pending.append(unit)
            }
        }
        if !pending.isEmpty { pieces.append(pending) }
        // A piece of marks alone has nothing to say.
        return pieces.filter { $0.contains { !$0.isMark } }
            .map { ($0.map(\.text).joined(), ChineseG2P.joined($0)) }
    }

    /// A long run of English can exceed one call by itself.
    private static func split(_ unit: ChineseG2P.Unit) -> [ChineseG2P.Unit] {
        guard unit.phonemes.count > KokoroSpanish.maxPhonemes else { return [unit] }
        var parts: [ChineseG2P.Unit] = []
        for word in unit.phonemes.split(separator: " ") {
            for start in stride(from: 0, to: word.count, by: KokoroSpanish.maxPhonemes) {
                let phonemes = String(word.dropFirst(start).prefix(KokoroSpanish.maxPhonemes))
                parts.append(ChineseG2P.Unit(text: parts.isEmpty ? unit.text : "", phonemes: phonemes))
            }
        }
        return parts
    }

    /// Mono 24 kHz samples for `text` in `voice` (for example `zf_xiaoxiao`).
    /// `english` reads the Latin words inside the Chinese text.
    static func synthesize(_ text: String, voice: String, engine: KokoroTTS, bundle: URL,
                           english: ((String) -> String)?) async throws -> [Float] {
        try await KokoroSpanish.synthesize(pieces: pieces(of: text, english: english),
                                           voice: voice, engine: engine, bundle: bundle)
    }
}
