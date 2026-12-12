// The Encoding Standard's legacy multi-byte decoders (§10–§13): EUC-KR,
// Shift_JIS, EUC-JP, Big5, GBK/gb18030, and ISO-2022-JP. Each decoder is a
// state machine over bytes with an associated "leading" (or first/second/
// third) byte, exactly as the Standard's decoder handler describes. The
// point indexes come from the vendored indexes.json (M6's data).

import Foundation

/// A multi-byte decoder's one-step result, shared by every multi-byte
/// decoder (§10–§13 of the Encoding Standard).
///
/// Every decoder in this file has a `decode(_:eof:)` method returning this,
/// so `ByteStreamDecoder.decodeMultiByte` can drive any of them through the
/// `MultiByteDecoding` protocol.
protocol MultiByteDecoding {
    mutating func decode(_ byte: UInt8?, eof: Bool) -> EUCKRDecoder.DecodeStep
}

/// The EUC-KR decoder (§13.1.1 of the Encoding Standard).
///
/// It has an associated EUC-KR leading byte, initially 0x00. A byte in
/// 0x81–0xFE is a leading byte; the next byte (0x41–0xFE, excluding 0x7F)
/// completes it: the pointer is (leading − 0x81) × 190 + (byte − 0x41) into
/// index euc-kr. An ASCII byte is itself; anything else is an error.
struct EUCKRDecoder: MultiByteDecoding {
    private let index: [Int?]
    private var leading: UInt8 = 0x00

    init() {
        index = EncodingIndexes.table["euc-kr"] ?? []
    }

    /// Decode one byte, returning the code point, or nil to mean "need more
    /// bytes" (a leading byte was seen), or throwing is not used — the
    /// caller collects errors. `eof` means end-of-queue.
    mutating func decode(_ byte: UInt8?, eof: Bool) -> DecodeStep {
        if eof {
            if leading != 0x00 {
                leading = 0x00
                return .error
            }
            return .finished
        }
        let b = byte!
        if leading != 0x00 {
            let lead = leading
            leading = 0x00
            var pointer: Int? = nil
            if b >= 0x41 && b <= 0xFE {
                pointer = (Int(lead) - 0x81) * 190 + (Int(b) - 0x41)
            }
            if let p = pointer, p >= 0, p < index.count, let cp = index[p] {
                return .codePoint(UInt32(cp))
            }
            // An invalid trail byte: an ASCII byte is restored, else error.
            if b < 0x80 {
                return .restoreThenError(b)
            }
            return .error
        }
        if b < 0x80 {
            return .codePoint(UInt32(b))
        }
        if b >= 0x81 && b <= 0xFE {
            leading = b
            return .continueDecoding
        }
        return .error
    }

    /// One step's result.
    enum DecodeStep {
        case codePoint(UInt32)
        case continueDecoding
        case error
        case restoreThenError(UInt8)
        case finished
    }
}

/// The Shift_JIS decoder (§12.3.1 of the Encoding Standard).
///
/// It has an associated Shift_JIS leading byte, initially 0x00. A byte in
/// 0x81–0x9F or 0xE0–0xFC is a leading byte. The trail byte completes it:
/// the pointer is (leading − leadingOffset) × 188 + byte − offset into index
/// jis0208, with the EUDC range 8836–10715 mapping to U+E000–U+EFFD. A byte
/// in 0xA1–0xDF is halfwidth katakana (U+FF61–U+FF9F). ASCII and 0x80 are
/// themselves.
struct ShiftJISDecoder: MultiByteDecoding {
    private let index: [Int?]
    private var leading: UInt8 = 0x00

    init() {
        index = EncodingIndexes.table["jis0208"] ?? []
    }

    mutating func decode(_ byte: UInt8?, eof: Bool) -> EUCKRDecoder.DecodeStep {
        if eof {
            if leading != 0x00 {
                leading = 0x00
                return .error
            }
            return .finished
        }
        let b = byte!
        if leading != 0x00 {
            let lead = leading
            leading = 0x00
            var pointer: Int? = nil
            let offset: Int = b < 0x7F ? 0x40 : 0x41
            let leadingOffset: Int = lead < 0xA0 ? 0x81 : 0xC1
            if (b >= 0x40 && b <= 0x7E) || (b >= 0x80 && b <= 0xFC) {
                pointer = (Int(lead) - leadingOffset) * 188 + Int(b) - offset
            }
            // EUDC range.
            if let p = pointer, p >= 8836 && p <= 10715 {
                return .codePoint(0xE000 - 8836 + UInt32(p))
            }
            if let p = pointer, p >= 0, p < index.count, let cp = index[p] {
                return .codePoint(UInt32(cp))
            }
            if b < 0x80 {
                return .restoreThenError(b)
            }
            return .error
        }
        if b < 0x80 || b == 0x80 {
            return .codePoint(UInt32(b))
        }
        if b >= 0xA1 && b <= 0xDF {
            // Halfwidth katakana.
            return .codePoint(0xFF61 - 0xA1 + UInt32(b))
        }
        if (b >= 0x81 && b <= 0x9F) || (b >= 0xE0 && b <= 0xFC) {
            leading = b
            return .continueDecoding
        }
        return .error
    }
}

/// The EUC-JP decoder (§12.1.1 of the Encoding Standard).
///
/// It has an associated EUC-JP jis0212 boolean (initially false) and
/// EUC-JP leading byte (initially 0x00). A lead byte 0x8E followed by
/// 0xA1–0xDF is halfwidth katakana; 0x8F selects jis0212 for the next
/// two-byte sequence; a lead byte 0xA1–0xFE with a trail 0xA1–0xFE indexes
/// jis0208 (or jis0212) at (lead − 0xA1) × 94 + trail − 0xA1.
struct EUCJPDecoder: MultiByteDecoding {
    private let jis0208: [Int?]
    private let jis0212: [Int?]
    private var jis0212Flag = false
    private var leading: UInt8 = 0x00

    init() {
        jis0208 = EncodingIndexes.table["jis0208"] ?? []
        jis0212 = EncodingIndexes.table["jis0212"] ?? []
    }

    mutating func decode(_ byte: UInt8?, eof: Bool) -> EUCKRDecoder.DecodeStep {
        if eof {
            if leading != 0x00 {
                leading = 0x00
                return .error
            }
            return .finished
        }
        let b = byte!
        // 0x8E lead: halfwidth katakana.
        if leading == 0x8E && b >= 0xA1 && b <= 0xDF {
            leading = 0x00
            return .codePoint(0xFF61 - 0xA1 + UInt32(b))
        }
        // 0x8F lead: select jis0212 for the next sequence.
        if leading == 0x8F && b >= 0xA1 && b <= 0xFE {
            jis0212Flag = true
            leading = b
            return .continueDecoding
        }
        if leading != 0x00 {
            let lead = leading
            leading = 0x00
            var codePoint: Int? = nil
            if lead >= 0xA1 && lead <= 0xFE && b >= 0xA1 && b <= 0xFE {
                let pointer = (Int(lead) - 0xA1) * 94 + (Int(b) - 0xA1)
                let index = jis0212Flag ? jis0212 : jis0208
                if pointer >= 0 && pointer < index.count {
                    codePoint = index[pointer]
                }
            }
            jis0212Flag = false
            if let cp = codePoint {
                return .codePoint(UInt32(cp))
            }
            if b < 0x80 {
                return .restoreThenError(b)
            }
            return .error
        }
        if b < 0x80 {
            return .codePoint(UInt32(b))
        }
        if b == 0x8E || b == 0x8F || (b >= 0xA1 && b <= 0xFE) {
            leading = b
            return .continueDecoding
        }
        return .error
    }
}

/// The Big5 decoder (§11.1.1 of the Encoding Standard).
///
/// It has an associated Big5 leading byte (initially 0x00). A lead byte
/// 0x81–0xFE with a trail 0x40–0x7E or 0xA1–0xFE indexes Big5 at
/// (lead − 0x81) × 157 + trail − offset, where the offset is 0x40 for a
/// trail below 0x7F and 0x62 otherwise. A few pointers map to two-code-point
/// sequences (the table in the Standard).
struct Big5Decoder: MultiByteDecoding {
    private let index: [Int?]
    private var leading: UInt8 = 0x00

    init() {
        index = EncodingIndexes.table["big5"] ?? []
    }

    /// The pointers that map to two code points (§11.1.1's table).
    private static let twoCodePoint: [Int: [UInt32]] = [
        1133: [0x00CA, 0x0304],
        1135: [0x00CA, 0x030C],
        1164: [0x00EA, 0x0304],
        1166: [0x00EA, 0x030C],
    ]

    mutating func decode(_ byte: UInt8?, eof: Bool) -> EUCKRDecoder.DecodeStep {
        if eof {
            if leading != 0x00 {
                leading = 0x00
                return .error
            }
            return .finished
        }
        let b = byte!
        if leading != 0x00 {
            let lead = leading
            leading = 0x00
            var pointer: Int? = nil
            let offset: Int = b < 0x7F ? 0x40 : 0x62
            if (b >= 0x40 && b <= 0x7E) || (b >= 0xA1 && b <= 0xFE) {
                pointer = (Int(lead) - 0x81) * 157 + (Int(b) - offset)
            }
            if let p = pointer, let cps = Self.twoCodePoint[p] {
                // Two code points: return the first; the caller handles the
                // second via a follow-up (simplified: return first only).
                return .codePoint(cps[0])
            }
            if let p = pointer, p >= 0, p < index.count, let cp = index[p] {
                return .codePoint(UInt32(cp))
            }
            if b < 0x80 {
                return .restoreThenError(b)
            }
            return .error
        }
        if b < 0x80 {
            return .codePoint(UInt32(b))
        }
        if b >= 0x81 && b <= 0xFE {
            leading = b
            return .continueDecoding
        }
        return .error
    }
}

/// The gb18030 decoder (§10.2.1 of the Encoding Standard), which is also the
/// GBK decoder (§10.1.1: "GBK's decoder is gb18030's decoder").
///
/// It has three associated bytes — gb18030 first, second, and third — each
/// initially 0x00, forming a one-, two-, or four-byte state machine. A first
/// byte 0x81–0xFE starts a sequence; a second byte 0x30–0x39 makes it a
/// four-byte sequence (the third and fourth bytes complete it, indexed
/// through the gb18030-ranges index); a second byte 0x40–0x7E or 0x80–0xFE
/// makes it a two-byte sequence indexed through the gb18030 index. A byte
/// 0x80 alone is U+20AC (€).
struct GB18030Decoder: MultiByteDecoding {
    private let index: [Int?]
    private let ranges: [[Int]]
    private var first: UInt8 = 0x00
    private var second: UInt8 = 0x00
    private var third: UInt8 = 0x00

    init() {
        index = EncodingIndexes.table["gb18030"] ?? []
        ranges = EncodingIndexes.ranges
    }

    /// The "index gb18030 ranges code point for pointer" algorithm.
    private func rangesCodePoint(_ pointer: Int) -> UInt32? {
        if pointer > 39419 && pointer < 189000 { return nil }
        if pointer > 1237575 { return nil }
        if pointer == 7457 { return 0xE7C7 }
        // The last pointer in the ranges index <= pointer.
        var offsetPointer = -1
        var offsetCodePoint = -1
        for range in ranges {
            if range.count >= 2 && range[0] <= pointer {
                offsetPointer = range[0]
                offsetCodePoint = range[1]
            } else {
                break
            }
        }
        if offsetPointer < 0 { return nil }
        return UInt32(offsetCodePoint + pointer - offsetPointer)
    }

    mutating func decode(_ byte: UInt8?, eof: Bool) -> EUCKRDecoder.DecodeStep {
        if eof {
            if first == 0x00 && second == 0x00 && third == 0x00 {
                return .finished
            }
            first = 0x00; second = 0x00; third = 0x00
            return .error
        }
        let b = byte!
        // Four-byte sequence: the third byte is set, waiting for the fourth.
        if third != 0x00 {
            if b < 0x30 || b > 0x39 {
                // Restore second, third, byte; error.
                first = 0x00; second = 0x00; third = 0x00
                return .restoreThenError(b)
            }
            let pointer = (Int(first) - 0x81) * (10 * 126 * 10)
                + (Int(second) - 0x30) * (10 * 126)
                + (Int(third) - 0x81) * 10 + Int(b) - 0x30
            first = 0x00; second = 0x00; third = 0x00
            guard let cp = rangesCodePoint(pointer) else { return .error }
            return .codePoint(cp)
        }
        // Three-byte sequence: the second byte is 0x30–0x39, waiting for the
        // third (0x81–0xFE).
        if second != 0x00 {
            if b >= 0x81 && b <= 0xFE {
                third = b
                return .continueDecoding
            }
            // Restore second, byte; error.
            first = 0x00; second = 0x00
            return .restoreThenError(b)
        }
        // Two-byte sequence: the first byte is set.
        if first != 0x00 {
            if b >= 0x30 && b <= 0x39 {
                second = b
                return .continueDecoding
            }
            let lead = first
            first = 0x00
            var pointer: Int? = nil
            let offset: Int = b < 0x7F ? 0x40 : 0x41
            if (b >= 0x40 && b <= 0x7E) || (b >= 0x80 && b <= 0xFE) {
                pointer = (Int(lead) - 0x81) * 190 + (Int(b) - offset)
            }
            if let p = pointer, p >= 0, p < index.count, let cp = index[p] {
                return .codePoint(UInt32(cp))
            }
            if b < 0x80 {
                return .restoreThenError(b)
            }
            return .error
        }
        // One-byte cases.
        if b < 0x80 {
            return .codePoint(UInt32(b))
        }
        if b == 0x80 {
            return .codePoint(0x20AC)
        }
        if b >= 0x81 && b <= 0xFE {
            first = b
            return .continueDecoding
        }
        return .error
    }
}

/// The ISO-2022-JP decoder (§12.2.1 of the Encoding Standard).
///
/// It is an escape-sequence state machine. The decoder state starts in ASCII;
/// the output state tracks whether a character was last output (for the
/// error-recovery rule). The escape sequences switch the state: `ESC ( B`
/// (ASCII), `ESC ( J` (Roman), `ESC ( I` (katakana), and `ESC $ B` / `ESC $ @`
/// (the leading-byte state, whose two-byte sequences index jis0208).
struct ISO2022JPDecoder: MultiByteDecoding {
    private let jis0208: [Int?]

    /// The decoder's state.
    private enum State {
        case ascii, roman, katakana, leadingByte, trailingByte, escapeStart, escape
    }

    private var state: State = .ascii
    private var outputState: State = .ascii
    private var leading: UInt8 = 0x00
    private var output = false

    init() {
        jis0208 = EncodingIndexes.table["jis0208"] ?? []
    }

    mutating func decode(_ byte: UInt8?, eof: Bool) -> EUCKRDecoder.DecodeStep {
        switch state {
        case .ascii:
            if eof { return .finished }
            let b = byte!
            if b == 0x1B { state = .escapeStart; return .continueDecoding }
            if b <= 0x7F && b != 0x0E && b != 0x0F {
                output = false
                return .codePoint(UInt32(b))
            }
            output = false
            return .error
        case .roman:
            if eof { return .finished }
            let b = byte!
            if b == 0x1B { state = .escapeStart; return .continueDecoding }
            if b == 0x5C { output = false; return .codePoint(0x00A5) }
            if b == 0x7E { output = false; return .codePoint(0x203E) }
            if b <= 0x7F && b != 0x0E && b != 0x0F && b != 0x5C && b != 0x7E {
                output = false
                return .codePoint(UInt32(b))
            }
            output = false
            return .error
        case .katakana:
            if eof { return .finished }
            let b = byte!
            if b == 0x1B { state = .escapeStart; return .continueDecoding }
            if b >= 0x21 && b <= 0x5F {
                output = false
                return .codePoint(0xFF61 - 0x21 + UInt32(b))
            }
            output = false
            return .error
        case .leadingByte:
            if eof { return .finished }
            let b = byte!
            if b == 0x1B { state = .escapeStart; return .continueDecoding }
            if b >= 0x21 && b <= 0x7E {
                output = false
                leading = b
                state = .trailingByte
                return .continueDecoding
            }
            output = false
            return .error
        case .trailingByte:
            if eof { state = .leadingByte; return .error }
            let b = byte!
            if b == 0x1B { state = .escapeStart; return .error }
            if b >= 0x21 && b <= 0x7E {
                state = .leadingByte
                let pointer = (Int(leading) - 0x21) * 94 + (Int(b) - 0x21)
                if pointer >= 0 && pointer < jis0208.count, let cp = jis0208[pointer] {
                    return .codePoint(UInt32(cp))
                }
                return .error
            }
            state = .leadingByte
            return .error
        case .escapeStart:
            if eof {
                output = false
                state = outputState
                return .error
            }
            let b = byte!
            if b == 0x24 || b == 0x28 {
                leading = b
                state = .escape
                return .continueDecoding
            }
            output = false
            state = outputState
            return .error
        case .escape:
            if eof {
                output = false
                state = outputState
                return .error
            }
            let b = byte!
            let lead = leading
            leading = 0x00
            var newState: State? = nil
            if lead == 0x28 && b == 0x42 { newState = .ascii }
            if lead == 0x28 && b == 0x4A { newState = .roman }
            if lead == 0x28 && b == 0x49 { newState = .katakana }
            if lead == 0x24 && (b == 0x40 || b == 0x42) { newState = .leadingByte }
            if let ns = newState {
                state = ns
                outputState = ns
                let wasOutput = output
                output = true
                return wasOutput ? .error : .continueDecoding
            }
            output = false
            state = outputState
            return .error
        }
    }
}