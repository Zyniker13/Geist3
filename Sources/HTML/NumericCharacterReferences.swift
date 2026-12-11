// The numeric character reference replacement table (§13.2.5.6's numeric
// end state). A numeric reference whose code point is 0x00, above
// U+10FFFF, or a surrogate is replaced with U+FFFD. Noncharacters are a
// parse error but are kept as-is. The replacement follows the HTML
// Standard's "numeric character reference end state" steps.

import Foundation

/// The numeric character reference replacement rules.
enum NumericCharacterReferences {
    /// The code point a numeric reference resolves to, after the
    /// replacement rules.
    static func replacement(_ point: UInt32) -> Unicode.Scalar {
        // The Windows-1252 replacement table for 0x80–0x9F (§13.2.5.6's
        // numeric character reference end state).
        if let mapped = windows1252Replacement[point] {
            return Unicode.Scalar(mapped)!
        }
        if isInvalid(point) {
            return Unicode.Scalar(0xFFFD)!
        }
        return Unicode.Scalar(point)!
    }

    /// The Windows-1252 replacement table: the code points 0x80–0x9F map
    /// to specific characters instead of themselves.
    static let windows1252Replacement: [UInt32: UInt32] = [
        0x80: 0x20AC, 0x82: 0x201A, 0x83: 0x0192, 0x84: 0x201E,
        0x85: 0x2026, 0x86: 0x2020, 0x87: 0x2021, 0x88: 0x02C6,
        0x89: 0x2030, 0x8A: 0x0160, 0x8B: 0x2039, 0x8C: 0x0152,
        0x8E: 0x017D, 0x91: 0x2018, 0x92: 0x2019, 0x93: 0x201C,
        0x94: 0x201D, 0x95: 0x2022, 0x96: 0x2013, 0x97: 0x2014,
        0x98: 0x02DC, 0x99: 0x2122, 0x9A: 0x0161, 0x9B: 0x203A,
        0x9C: 0x0153, 0x9E: 0x017E, 0x9F: 0x0178,
    ]

    /// Whether `point` is invalid per §13.2.5.6: 0x00, a surrogate, or
    /// above U+10FFFF. Noncharacters are NOT invalid (they are a parse
    /// error but are kept as-is).
    static func isInvalid(_ point: UInt32) -> Bool {
        if point == 0x00 { return true }
        if point > 0x10FFFF { return true }
        if point >= 0xD800 && point <= 0xDFFF { return true }  // surrogate
        return false
    }

    /// Whether `point` is a Unicode noncharacter (a parse error but kept
    /// as-is per §13.2.5.6).
    static func isNoncharacter(_ point: UInt32) -> Bool {
        if point >= 0xFDD0 && point <= 0xFDEF { return true }
        if point & 0xFFFE == 0xFFFE && point <= 0x10FFFF { return true }
        return false
    }

    /// Whether `point` is a control code point (C0 or C1).
    static func isControl(_ point: UInt32) -> Bool {
        point < 0x20 || (point >= 0x7F && point <= 0x9F)
    }

    /// Whether `point` is ASCII whitespace (tab, LF, FF, CR, space) — the
    /// controls that are NOT replaced.
    static func isASCIIWhitespace(_ point: UInt32) -> Bool {
        point == 0x09 || point == 0x0A || point == 0x0C || point == 0x0D || point == 0x20
    }
}