// The Encoding Standard's legacy multi-byte encoders (§10–§13): EUC-KR,
// Shift_JIS, EUC-JP, Big5, and gb18030/GBK. Each encoder's handler maps a
// code point to one or two bytes via the "index pointer for codePoint"
// reverse lookup into its index file. The encoders are the inverse of the
// decoders in MultiByteDecoder.swift.

import Foundation

/// The "index pointer for codePoint" operation (§3.2 of the Encoding
/// Standard): the first pointer in the index whose value is the code point,
/// or nil. The index may hold duplicate code points; the first is used.
func indexPointer(for codePoint: UInt32, in index: [Int?]) -> Int? {
    for (pointer, value) in index.enumerated() {
        if value == Int(codePoint) {
            return pointer
        }
    }
    return nil
}

/// The EUC-KR encoder (§13.1.2 of the Encoding Standard).
///
/// An ASCII code point is itself; otherwise the code point's pointer in index
/// euc-kr gives leading = pointer / 190 + 0x81 and trailing = pointer % 190 +
/// 0x41.
struct EUCKREncoder {
    private let index: [Int?]

    init() {
        index = EncodingIndexes.table["euc-kr"] ?? []
    }

    /// Encode one code point to its bytes, or nil if it is not encodable.
    func encode(_ codePoint: UInt32) -> [UInt8]? {
        if codePoint < 0x80 {
            return [UInt8(codePoint)]
        }
        guard let pointer = indexPointer(for: codePoint, in: index) else {
            return nil
        }
        let leading = UInt8(pointer / 190 + 0x81)
        let trailing = UInt8(pointer % 190 + 0x41)
        return [leading, trailing]
    }
}

/// The Shift_JIS encoder (§12.3.2 of the Encoding Standard).
///
/// ASCII and U+0080 are themselves; U+00A5 is 0x5C and U+203E is 0x7E; the
/// halfwidth katakana range U+FF61–U+FF9F maps to 0xA1–0xDF; U+2212 becomes
/// U+FF0D; otherwise the code point's pointer in index jis0208 gives the
/// two bytes via the 188-wide formula.
struct ShiftJISEncoder {
    private let index: [Int?]

    init() {
        index = EncodingIndexes.table["jis0208"] ?? []
    }

    func encode(_ codePoint: UInt32) -> [UInt8]? {
        if codePoint < 0x80 || codePoint == 0x80 {
            return [UInt8(codePoint)]
        }
        if codePoint == 0x00A5 { return [0x5C] }
        if codePoint == 0x203E { return [0x7E] }
        if codePoint >= 0xFF61 && codePoint <= 0xFF9F {
            return [UInt8(codePoint - 0xFF61 + 0xA1)]
        }
        var cp = codePoint
        if cp == 0x2212 { cp = 0xFF0D }
        guard let pointer = indexPointer(for: cp, in: index) else {
            return nil
        }
        let leading = pointer / 188
        let leadingOffset = leading < 0x1F ? 0x81 : 0xC1
        let trailing = pointer % 188
        let offset = trailing < 0x3F ? 0x40 : 0x41
        return [UInt8(leading + leadingOffset), UInt8(trailing + offset)]
    }
}

/// The EUC-JP encoder (§12.1.2 of the Encoding Standard).
///
/// ASCII is itself; U+00A5 is 0x5C and U+203E is 0x7E; the halfwidth
/// katakana range U+FF61–U+FF9F maps to 0x8E followed by the katakana byte;
/// U+2212 becomes U+FF0D; otherwise the code point's pointer in index
/// jis0208 gives leading = pointer / 94 + 0xA1 and trailing = pointer % 94 +
/// 0xA1.
struct EUCJPEncoder {
    private let index: [Int?]

    init() {
        index = EncodingIndexes.table["jis0208"] ?? []
    }

    func encode(_ codePoint: UInt32) -> [UInt8]? {
        if codePoint < 0x80 {
            return [UInt8(codePoint)]
        }
        if codePoint == 0x00A5 { return [0x5C] }
        if codePoint == 0x203E { return [0x7E] }
        if codePoint >= 0xFF61 && codePoint <= 0xFF9F {
            return [0x8E, UInt8(codePoint - 0xFF61 + 0xA1)]
        }
        var cp = codePoint
        if cp == 0x2212 { cp = 0xFF0D }
        guard let pointer = indexPointer(for: cp, in: index) else {
            return nil
        }
        let leading = UInt8(pointer / 94 + 0xA1)
        let trailing = UInt8(pointer % 94 + 0xA1)
        return [leading, trailing]
    }
}

/// The Big5 encoder (§11.1.2 of the Encoding Standard).
///
/// ASCII is itself; otherwise the code point's pointer in index Big5 gives
/// leading = pointer / 157 + 0x81 and trailing = pointer % 157 + offset, where
/// the offset is 0x40 for a trailing below 0x3F and 0x62 otherwise.
struct Big5Encoder {
    private let index: [Int?]

    init() {
        index = EncodingIndexes.table["big5"] ?? []
    }

    func encode(_ codePoint: UInt32) -> [UInt8]? {
        if codePoint < 0x80 {
            return [UInt8(codePoint)]
        }
        guard let pointer = indexPointer(for: codePoint, in: index) else {
            return nil
        }
        let leading = UInt8(pointer / 157 + 0x81)
        let trailing = pointer % 157
        let offset = trailing < 0x3F ? 0x40 : 0x62
        return [leading, UInt8(trailing + offset)]
    }
}

/// The gb18030 encoder (§10.2.2 of the Encoding Standard), which is also the
/// GBK encoder (§10.1.2: "GBK's encoder is gb18030's encoder with its
/// is GBK set to true").
///
/// ASCII is itself; U+E5E5 is an error; the asymmetric side table maps a few
/// private-use code points to fixed bytes; otherwise the code point's pointer
/// in index gb18030 gives the two bytes, or — when is GBK is false — the
/// four-byte form via the index gb18030 ranges pointer.
struct GB18030Encoder {
    private let index: [Int?]
    private let ranges: [[Int]]
    /// The is GBK flag: when true (the GBK encoder), U+20AC maps to 0x80 and
    /// code points outside the two-byte index are errors rather than four-byte
    /// sequences.
    private let isGBK: Bool

    init(isGBK: Bool = false) {
        index = EncodingIndexes.table["gb18030"] ?? []
        ranges = EncodingIndexes.ranges
        self.isGBK = isGBK
    }

    /// The asymmetric encoder table (§10.2.2): private-use code points to
    /// fixed two-byte sequences.
    private static let sideTable: [UInt32: [UInt8]] = [
        0xE78D: [0xA6, 0xD9], 0xE78E: [0xA6, 0xDA], 0xE78F: [0xA6, 0xDB],
        0xE790: [0xA6, 0xDC], 0xE791: [0xA6, 0xDD], 0xE792: [0xA6, 0xDE],
        0xE793: [0xA6, 0xDF], 0xE794: [0xA6, 0xEC], 0xE795: [0xA6, 0xED],
        0xE796: [0xA6, 0xF3], 0xE81E: [0xFE, 0x59], 0xE826: [0xFE, 0x61],
        0xE82B: [0xFE, 0x66], 0xE82C: [0xFE, 0x67], 0xE832: [0xFE, 0x6D],
        0xE843: [0xFE, 0x7E], 0xE854: [0xFE, 0x90], 0xE864: [0xFE, 0xA0],
    ]

    /// The "index gb18030 ranges pointer for codePoint" algorithm.
    private func rangesPointer(_ codePoint: UInt32) -> Int? {
        if codePoint == 0xE7C7 { return 7457 }
        // The last code point in the ranges index <= codePoint.
        var offsetPointer = -1
        var offsetCodePoint = -1
        for range in ranges {
            if range.count >= 2 && range[1] <= Int(codePoint) {
                offsetPointer = range[0]
                offsetCodePoint = range[1]
            } else {
                break
            }
        }
        if offsetPointer < 0 { return nil }
        return offsetPointer + Int(codePoint) - offsetCodePoint
    }

    func encode(_ codePoint: UInt32) -> [UInt8]? {
        if codePoint < 0x80 {
            return [UInt8(codePoint)]
        }
        if codePoint == 0xE5E5 { return nil }
        if isGBK && codePoint == 0x20AC { return [0x80] }
        if let bytes = Self.sideTable[codePoint] {
            return bytes
        }
        if let pointer = indexPointer(for: codePoint, in: index) {
            let leading = UInt8(pointer / 190 + 0x81)
            let trailing = pointer % 190
            let offset = trailing < 0x3F ? 0x40 : 0x41
            return [leading, UInt8(trailing + offset)]
        }
        if isGBK { return nil }
        // Four-byte form via the ranges pointer.
        guard var pointer = rangesPointer(codePoint) else { return nil }
        let byte1 = UInt8(pointer / (10 * 126 * 10) + 0x81)
        pointer %= (10 * 126 * 10)
        let byte2 = UInt8(pointer / (10 * 126) + 0x30)
        pointer %= (10 * 126)
        let byte3 = UInt8(pointer / 10 + 0x81)
        let byte4 = UInt8(pointer % 10 + 0x30)
        return [byte1, byte2, byte3, byte4]
    }
}

/// The ISO-2022-JP encoder (§12.2.2 of the Encoding Standard).
///
/// It is a stateful encoder with an associated state (ASCII, Roman, or
/// jis0208), initially ASCII. Switching state emits an escape sequence
/// (`ESC ( B`, `ESC ( J`, or `ESC $ B`). The encoder is the only one whose
/// concatenated outputs can decode to an error.
struct ISO2022JPEncoder {
    private let jis0208: [Int?]
    private let katakanaIndex: [Int?]
    private enum State { case ascii, roman, jis0208 }
    private var state: State = .ascii

    init() {
        jis0208 = EncodingIndexes.table["jis0208"] ?? []
        katakanaIndex = EncodingIndexes.table["iso-2022-jp-katakana"] ?? []
    }

    /// Encode one code point, returning the bytes (which may include an
    /// escape sequence) or nil for an error.
    mutating func encode(_ codePoint: UInt32) -> [UInt8]? {
        // U+000E, U+000F, U+001B are errors in ASCII/Roman (return U+FFFD,
        // represented here as nil for the caller to handle).
        if (state == .ascii || state == .roman) &&
            (codePoint == 0x000E || codePoint == 0x000F || codePoint == 0x001B) {
            return nil
        }
        if state == .ascii && codePoint < 0x80 {
            return [UInt8(codePoint)]
        }
        if state == .roman && codePoint < 0x80 && codePoint != 0x5C && codePoint != 0x7E {
            return [UInt8(codePoint)]
        }
        if state == .roman && (codePoint == 0x00A5 || codePoint == 0x203E) {
            return codePoint == 0x00A5 ? [0x5C] : [0x7E]
        }
        // Switching to ASCII from a non-ASCII state emits ESC ( B.
        if codePoint < 0x80 && state != .ascii {
            state = .ascii
            return [0x1B, 0x28, 0x42]
        }
        // U+00A5 / U+203E switch to Roman.
        if (codePoint == 0x00A5 || codePoint == 0x203E) && state != .roman {
            state = .roman
            return [0x1B, 0x28, 0x4A]
        }
        var cp = codePoint
        if cp == 0x2212 { cp = 0xFF0D }
        // Halfwidth katakana maps through the katakana index.
        if cp >= 0xFF61 && cp <= 0xFF9F {
            let kPointer = Int(cp - 0xFF61)
            if kPointer >= 0 && kPointer < katakanaIndex.count, let mapped = katakanaIndex[kPointer] {
                cp = UInt32(mapped)
            }
        }
        guard let pointer = indexPointer(for: cp, in: jis0208) else {
            if state == .jis0208 {
                state = .ascii
                return [0x1B, 0x28, 0x42]
            }
            return nil
        }
        if state != .jis0208 {
            state = .jis0208
            // The escape sequence ESC $ B precedes the two bytes.
            let leading = UInt8(pointer / 94 + 0x21)
            let trailing = UInt8(pointer % 94 + 0x21)
            return [0x1B, 0x24, 0x42, leading, trailing]
        }
        let leading = UInt8(pointer / 94 + 0x21)
        let trailing = UInt8(pointer % 94 + 0x21)
        return [leading, trailing]
    }
}