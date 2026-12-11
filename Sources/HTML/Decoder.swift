// Decoding a byte stream with a named encoding: the Encoding Standard's
// "decode" algorithm dispatch (§3), plus the HTML Standard's input-stream
// preprocessing (§13.2.3.2): newline normalization and the control,
// noncharacter, and surrogate error handling.

import Foundation

/// The result of decoding a byte stream with one encoding.
struct DecodeResult {
    /// The decoded string (after input-stream preprocessing).
    var string: String
    /// The encoding the decoder actually used (a BOM can change it).
    var encoding: String
    /// Parse errors the decode produced (§13.2.3.2's error handling).
    var errors: [String]
}

enum ByteStreamDecoder {
    /// Decode `bytes` with `encodingName` (an Encoding Standard name such
    /// as "UTF-8" or "windows-1252"), applying the BOM rule and the
    /// input-stream preprocessing.
    static func decode(_ bytes: [UInt8], encoding encodingName: String) -> DecodeResult {
        var errors: [String] = []
        var used = encodingName
        var scalars: [Unicode.Scalar] = []

        // BOM sniffing first: a leading BOM changes the encoding and is
        // skipped (the Encoding Standard's decode, HTML §13.2.3).
        var start = 0
        if let bomEncoding = EncodingSniffer.bomSniff(bytes) {
            used = bomEncoding
            start = bomLength(bytes)
        }

        switch used {
        case "UTF-8":
            if !UTF8Decoder.decode(bytes: Array(bytes[start...]), into: &scalars) {
                errors.append("invalid UTF-8 sequence")
            }
        case "UTF-16LE":
            if !UTF16Decoder.decode(bytes: Array(bytes[start...]), littleEndian: true, into: &scalars) {
                errors.append("lone UTF-16 surrogate")
            }
        case "UTF-16BE":
            if !UTF16Decoder.decode(bytes: Array(bytes[start...]), littleEndian: false, into: &scalars) {
                errors.append("lone UTF-16 surrogate")
            }
        default:
            // Legacy single-byte encodings (§9.1); unknown names decode
            // with the replacement encoder (every byte U+FFFD).
            if let single = singleByteIndex(for: used) {
                let d = SingleByteDecoder(indexName: single)
                if !d.decode(bytes: Array(bytes[start...]), into: &scalars) {
                    errors.append("unmapped byte in \(used)")
                }
            } else {
                let replacements = [Unicode.Scalar](repeating: Unicode.Scalar(UInt32(0xFFFD))!, count: bytes[start...].count)
                scalars.append(contentsOf: replacements)
                errors.append("unsupported encoding \(encodingName)")
            }
        }

        // Input-stream preprocessing (§13.2.3.2): normalize newlines and
        // handle the control, noncharacter, and surrogate code points.
        let (processed, preErrors) = preprocess(scalars)
        errors.append(contentsOf: preErrors)
        var string = String(processed.map { Character($0) })
        // U+FEFF in the input is a zero-width no-break space, not a BOM.
        string = string.replacingOccurrences(of: "\u{FEFF}", with: "\u{FEFF}")
        return DecodeResult(string: string, encoding: used, errors: errors)
    }

    /// The index file name for a legacy single-byte encoding name, or nil.
    private static func singleByteIndex(for encodingName: String) -> String? {
        let lower = encodingName.lowercased()
        let known: Set<String> = [
            "ibm866", "iso-8859-2", "iso-8859-3", "iso-8859-4", "iso-8859-5",
            "iso-8859-6", "iso-8859-7", "iso-8859-8", "iso-8859-10",
            "iso-8859-13", "iso-8859-14", "iso-8859-15", "iso-8859-16",
            "koi8-r", "koi8-u", "macintosh", "windows-874", "windows-1250",
            "windows-1251", "windows-1252", "windows-1253", "windows-1254",
            "windows-1255", "windows-1256", "windows-1257", "windows-1258",
            "x-mac-cyrillic",
        ]
        return known.contains(lower) ? lower : nil
    }

    /// Input-stream preprocessing (§13.2.3.2): every CR or CRLF becomes a
    /// LF; control code points other than HT, LF, and FF become U+FFFD;
    /// noncharacters and lone surrogates become U+FFFD.
    static func preprocess(_ scalars: [Unicode.Scalar]) -> ([Unicode.Scalar], [String]) {
        var out: [Unicode.Scalar] = []
        var errors: [String] = []
        var i = 0
        while i < scalars.count {
            let s = scalars[i]
            let v = s.value
            if v == 0x0D {
                // CR: LF, or CRLF if the next is LF.
                out.append(Unicode.Scalar(0x0A))
                if i + 1 < scalars.count && scalars[i + 1].value == 0x0A { i += 1 }
                i += 1
                continue
            }
            if v == 0x09 || v == 0x0A || v == 0x0C {
                out.append(s)
                i += 1
                continue
            }
            if v < 0x20 || v == 0x7F || (v >= 0xD800 && v <= 0xDFFF) || isNoncharacter(v) {
                out.append(Unicode.Scalar(UInt32(0xFFFD))!)
                errors.append("control or noncharacter code point U+\(String(v, radix: 16))")
                i += 1
                continue
            }
            out.append(s)
            i += 1
        }
        return (out, errors)
    }

    /// The Unicode noncharacter code points.
    private static func isNoncharacter(_ v: UInt32) -> Bool {
        (v >= 0xFDD0 && v <= 0xFDEF)
            || (v & 0xFFFE == 0xFFFE && v <= 0x10FFFF)
    }

    private static func bomLength(_ bytes: [UInt8]) -> Int {
        if bytes.count >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF { return 3 }
        if bytes.count >= 2 && ((bytes[0] == 0xFE && bytes[1] == 0xFF)
            || (bytes[0] == 0xFF && bytes[1] == 0xFE)) { return 2 }
        return 0
    }
}