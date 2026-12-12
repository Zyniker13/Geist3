// The Encoding Standard's legacy multi-byte decoders (§10–§13): EUC-KR,
// Shift_JIS, EUC-JP, Big5, GBK/gb18030, and ISO-2022-JP. Each decoder is a
// state machine over bytes with an associated "leading" (or first/second/
// third) byte, exactly as the Standard's decoder handler describes. The
// point indexes come from the vendored indexes.json (M6's data).

import Foundation

/// The EUC-KR decoder (§13.1.1 of the Encoding Standard).
///
/// It has an associated EUC-KR leading byte, initially 0x00. A byte in
/// 0x81–0xFE is a leading byte; the next byte (0x41–0xFE, excluding 0x7F)
/// completes it: the pointer is (leading − 0x81) × 190 + (byte − 0x41) into
/// index euc-kr. An ASCII byte is itself; anything else is an error.
struct EUCKRDecoder {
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