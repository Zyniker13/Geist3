// The shared UTF-16 decoder (§8.2 of the Encoding Standard), used for
// UTF-16LE and UTF-16BE after a BOM or label selects the byte order. The
// decoder's steps: a code unit below 0xD800 or above 0xDFFF is its own code
// point; a high surrogate must be followed by a low surrogate, and the pair
// combines to a code point above U+FFFF; a lone surrogate is an error.

import Foundation

/// The Encoding Standard's UTF-16 decoder, in either byte order.
struct UTF16Decoder {
    /// Decode `bytes` (little- or big-endian code units), appending scalars.
    /// Returns false on the first lone or unpaired surrogate.
    static func decode(bytes: [UInt8], littleEndian: Bool,
                       into out: inout [Unicode.Scalar]) -> Bool {
        var units: [UInt16] = []
        units.reserveCapacity(bytes.count / 2)
        var i = 0
        while i + 1 < bytes.count {
            let hi = bytes[i], lo = bytes[i + 1]
            // Little-endian stores the low byte first: unit = hi << 8 | lo.
            units.append(littleEndian ? UInt16(lo) << 8 | UInt16(hi)
                                      : UInt16(hi) << 8 | UInt16(lo))
            i += 2
        }
        // A trailing odd byte is a decode error per §8.2.
        if i < bytes.count { return false }

        var k = 0
        while k < units.count {
            let u = units[k]
            if u < 0xD800 || u > 0xDFFF {
                guard let s = Unicode.Scalar(u) else { return false }
                out.append(s)
                k += 1
                continue
            }
            if u >= 0xD800 && u <= 0xDBFF {
                guard k + 1 < units.count else { return false }
                let next = units[k + 1]
                guard next >= 0xDC00 && next <= 0xDFFF else { return false }
                let point = 0x10000 + (UInt32(u - 0xD800) << 10) + UInt32(next - 0xDC00)
                guard let s = Unicode.Scalar(point) else { return false }
                out.append(s)
                k += 2
                continue
            }
            return false  // lone low surrogate
        }
        return true
    }
}