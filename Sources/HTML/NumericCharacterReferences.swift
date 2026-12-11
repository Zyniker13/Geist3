// The numeric character reference replacement table (§13.2.5.6's numeric
// end state). A numeric reference whose code point is invalid — a
// noncharacter, a surrogate, or out of range — is replaced with U+FFFD,
// and the parser reports a parse error. The replacement follows the
// HTML Standard's "numeric character reference end state" steps.

import Foundation

/// The numeric character reference replacement rules.
enum NumericCharacterReferences {
    /// The code point a numeric reference resolves to, after the
    /// replacement rules: invalid code points become U+FFFD.
    static func replacement(_ point: UInt32) -> Unicode.Scalar {
        if isInvalid(point) {
            return Unicode.Scalar(0xFFFD)!
        }
        return Unicode.Scalar(point)!
    }

    /// Whether `point` is invalid per §13.2.5.6: a noncharacter, a
    /// surrogate, or above U+10FFFF.
    static func isInvalid(_ point: UInt32) -> Bool {
        if point > 0x10FFFF { return true }
        if point >= 0xD800 && point <= 0xDFFF { return true }  // surrogate
        if isNoncharacter(point) { return true }
        return false
    }

    /// The Unicode noncharacter code points.
    static func isNoncharacter(_ point: UInt32) -> Bool {
        if point >= 0xFDD0 && point <= 0xFDEF { return true }
        if point & 0xFFFE == 0xFFFE && point <= 0x10FFFF { return true }
        return false
    }
}