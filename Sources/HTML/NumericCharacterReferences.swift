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
        if isInvalid(point) {
            return Unicode.Scalar(0xFFFD)!
        }
        return Unicode.Scalar(point)!
    }

    /// Whether `point` is invalid per §13.2.5.6: 0x00, a surrogate, or
    /// above U+10FFFF. Noncharacters are NOT invalid (they are a parse
    /// error but are kept as-is).
    static func isInvalid(_ point: UInt32) -> Bool {
        if point == 0x00 { return true }
        if point > 0x10FFFF { return true }
        if point >= 0xD800 && point <= 0xDFFF { return true }  // surrogate
        return false
    }
}