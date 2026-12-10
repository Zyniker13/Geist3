// The legacy single-byte encodings (§9.1 of the Encoding Standard, used by
// the HTML parser's encoding sniffing). The decoder's steps: an ASCII byte
// is its own code point; any other byte looks up "index code point for
// byte − 0x80 in index single-byte", returning error when the entry is
// null. The vendored index files hold exactly those 128 entries.

import Foundation

/// One legacy single-byte encoding, decoded from its index file.
struct SingleByteDecoder {
    /// The index for bytes 0x80–0xFF: entry j decodes byte 0x80 + j.
    private let index: [Int?]

    init(indexName: String) {
        index = EncodingIndexes.table[indexName] ?? []
    }

    /// Decode one byte to a code point, or nil on an index hole (error).
    func decode(_ byte: UInt8) -> Unicode.Scalar? {
        if byte < 0x80 {
            return Unicode.Scalar(byte)
        }
        let entry = Int(byte) - 0x80
        guard entry < index.count, let point = index[entry] else { return nil }
        return Unicode.Scalar(point)
    }

    /// Decode the whole byte run, appending each decoded scalar and
    /// reporting the first hole as an error (the caller records it).
    func decode(bytes: [UInt8], into out: inout [Unicode.Scalar]) -> Bool {
        for byte in bytes {
            guard let s = decode(byte) else { return false }
            out.append(s)
        }
        return true
    }
}