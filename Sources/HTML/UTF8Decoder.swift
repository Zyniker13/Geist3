// The UTF-8 decoder (§8.2 of the Encoding Standard). The decoder's steps:
// an ASCII byte is its own code point; otherwise follow the UTF-8 with
// errors algorithm, which returns error on any malformed sequence — the
// HTML parser then records an encoding change or replacement per §13.2.3.2.

import Foundation

/// The Encoding Standard's UTF-8 decoder.
struct UTF8Decoder {
    /// Decode `bytes`, appending scalars. Returns false on the first
    /// malformed sequence (the caller records the error and stops, per
    /// §13.2.3.2's "encoding change" or replacement handling).
    static func decode(bytes: [UInt8], into out: inout [Unicode.Scalar]) -> Bool {
        var i = 0
        while i < bytes.count {
            let byte = bytes[i]
            if byte < 0x80 {
                out.append(Unicode.Scalar(byte))
                i += 1
                continue
            }
            guard let (scalar, length) = sequence(at: i, in: bytes) else { return false }
            out.append(scalar)
            i += length
        }
        return true
    }

    /// One UTF-8 sequence starting at `start`, or nil when malformed.
    /// Follows §8.2's UTF-8 code point: the lead byte's continuation count,
    /// each continuation byte 0x80–0xBF, and the overlong, surrogate, and
    /// >U+10FFFF checks of the UTF-8 processor.
    private static func sequence(at start: Int, in bytes: [UInt8]) -> (Unicode.Scalar, Int)? {
        let lead = bytes[start]
        let length: Int
        var value: UInt32
        switch lead {
        case 0x00...0x7F: return (Unicode.Scalar(lead), 1)
        case 0xC2...0xDF: length = 2; value = UInt32(lead & 0x1F)
        case 0xE0...0xEF: length = 3; value = UInt32(lead & 0x0F)
        case 0xF0...0xF4: length = 4; value = UInt32(lead & 0x07)
        default: return nil  // 0x80–0xC1, 0xF5–0xFF: never a lead byte
        }
        guard start + length <= bytes.count else { return nil }
        for k in 1..<length {
            let b = bytes[start + k]
            guard b >= 0x80 && b <= 0xBF else { return nil }
            value = (value << 6) | UInt32(b & 0x3F)
        }
        // Overlong, surrogate, and out-of-range checks.
        if length == 2 && value < 0x80 { return nil }
        if length == 3 {
            if value < 0x800 { return nil }                     // overlong
            if value >= 0xD800 && value <= 0xDFFF { return nil } // surrogate
        }
        if length == 4 {
            if value < 0x10000 { return nil }
            if value > 0x10FFFF { return nil }
        }
        guard let scalar = Unicode.Scalar(UInt32(value)) else { return nil }
        return (scalar, length)
    }
}