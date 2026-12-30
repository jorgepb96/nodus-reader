// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

/// Reads the encodings Chinese text files used before UTF-8, still common in books shared as
/// `.txt`: GB18030 (with GBK and GB2312, simplified) and Big5 (traditional). Read as Latin
/// text they become symbols that no reader, search or voice can use.
enum ChineseTextDecoder {
    enum Family: CaseIterable {
        case gb18030, big5

        var encoding: String.Encoding {
            let value: CFStringEncodings = self == .gb18030 ? .GB_18030_2000 : .big5_HKSCS_1999
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(value.rawValue)))
        }

        func isTrail(_ byte: UInt8) -> Bool {
            switch self {
            case .gb18030: (0x40...0xFE).contains(byte) && byte != 0x7F
            case .big5: (0x40...0x7E).contains(byte) || (0xA1...0xFE).contains(byte)
            }
        }

        /// Punctuation or an everyday character: both standards keep those in their first block.
        func isCommon(_ lead: UInt8, _ trail: UInt8) -> Bool {
            switch self {
            case .gb18030: trail >= 0xA1 && ((0xA1...0xA3).contains(lead) || (0xB0...0xD7).contains(lead))
            case .big5: (0xA1...0xC6).contains(lead)
            }
        }

        /// Characters every Chinese text has and the look-alikes do not: the Korean encoding
        /// stops before these GB18030 rows, and the Japanese one has no second byte this low.
        func isDistinctive(_ lead: UInt8, _ trail: UInt8) -> Bool {
            self == .gb18030 ? (0xC9...0xD7).contains(lead) : trail < 0x80
        }
    }

    /// The text, or nil when the bytes do not look like Chinese in either encoding.
    static func decode(_ data: Data) -> String? {
        guard let family = family(of: data) else { return nil }
        return String(data: data, encoding: family.encoding) ?? decodeSkippingDamage(data, family)
    }

    static func family(of data: Data) -> Family? {
        let sample = [UInt8](data.prefix(262_144))
        let scored = Family.allCases.map { ($0, score(sample, $0)) }
        guard let best = scored.max(by: { $0.1 < $1.1 }), best.1 >= 0.6 else { return nil }
        return best.0
    }

    /// The share of the text beyond ASCII made of common characters; zero when its characters
    /// stand alone among ASCII letters, as accents do in Western languages.
    private static func score(_ bytes: [UInt8], _ family: Family) -> Double {
        var characters = 0, common = 0, adjacent = 0, distinctive = 0, invalid = 0
        var index = 0, previousEnd = -1
        while index < bytes.count {
            let lead = bytes[index]
            guard lead >= 0x80 else { index += 1; continue }
            guard index + 1 < bytes.count else { break }
            let trail = bytes[index + 1]
            if family == .gb18030, (0x30...0x39).contains(trail), index + 3 < bytes.count,
               bytes[index + 2] >= 0x81, (0x30...0x39).contains(bytes[index + 3]) {
                characters += 1
                index += 4
                previousEnd = index
                continue
            }
            guard lead >= 0x81, lead != 0xFF, family.isTrail(trail) else {
                invalid += 1
                index += 1
                continue
            }
            characters += 1
            if family.isCommon(lead, trail) { common += 1 }
            if family.isDistinctive(lead, trail) { distinctive += 1 }
            if previousEnd == index { adjacent += 1 }
            index += 2
            previousEnd = index
        }
        guard characters >= 4, adjacent * 2 >= characters, distinctive * 20 >= characters else { return 0 }
        return Double(common) / Double(characters + invalid)
    }

    /// One damaged or cut character must not cost the whole book: only it is replaced.
    private static func decodeSkippingDamage(_ data: Data, _ family: Family) -> String {
        var result = ""
        // A line feed is never part of a character in either encoding.
        for line in data.split(separator: 0x0A, omittingEmptySubsequences: false) {
            if !result.isEmpty || line.startIndex > data.startIndex { result += "\n" }
            if let text = String(data: Data(line), encoding: family.encoding) { result += text; continue }
            let bytes = [UInt8](line)
            var index = 0
            while index < bytes.count {
                let length = [1, 2, 4].first {
                    index + $0 <= bytes.count
                        && String(data: Data(bytes[index..<index + $0]), encoding: family.encoding)?.isEmpty == false
                }
                if let length, let text = String(data: Data(bytes[index..<index + length]), encoding: family.encoding) {
                    result += text
                    index += length
                } else {
                    result += "\u{FFFD}"
                    index += 1
                }
            }
        }
        return result
    }
}
