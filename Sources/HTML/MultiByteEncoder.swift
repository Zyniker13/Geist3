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