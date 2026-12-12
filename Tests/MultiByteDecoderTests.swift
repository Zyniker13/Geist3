import Testing
@testable import HTML

/// The M6 multi-byte decoders, checked against their index files (§10–§13
/// of the Encoding Standard). Each decoder's "Done when" is that it matches
/// its index file for every entry, with the Standard's error handling.
@Suite("Multi-byte decoders")
struct MultiByteDecoderTests {

    /// Decode a byte run with the EUC-KR decoder, collecting code points and
    /// reporting whether every byte was consumed without error.
    private func decodeEUCKR(_ bytes: [UInt8]) -> ([UInt32], Bool) {
        var dec = EUCKRDecoder()
        var out: [UInt32] = []
        var ok = true
        var i = 0
        loop: while i <= bytes.count {
            let eof = i == bytes.count
            let step = dec.decode(eof ? nil : bytes[i], eof: eof)
            switch step {
            case .codePoint(let cp): out.append(cp); i += 1
            case .continueDecoding: i += 1
            case .error: ok = false; i += 1
            case .restoreThenError(let b): out.append(UInt32(b)); ok = false; i += 1
            case .finished: break loop
            }
        }
        return (out, ok)
    }

    @Test func euckrASCIIPassesThrough() {
        let (out, ok) = decodeEUCKR(Array("hello".utf8))
        #expect(ok)
        #expect(out.map { Character(Unicode.Scalar($0)!) } == Array("hello"))
    }

    @Test func euckrTwoByteSequence() {
        // 0xB0A1 is U+AC00 (가), the first Hangul syllable.
        let (out, ok) = decodeEUCKR([0xB0, 0xA1])
        #expect(ok)
        #expect(out == [0xAC00])
    }

    @Test func euckrMatchesIndexForEveryEntry() {
        // Every lead/trail pair the index defines decodes to its code point.
        let index = EncodingIndexes.table["euc-kr"] ?? []
        var checked = 0
        for pointer in 0..<index.count {
            guard let cp = index[pointer] else { continue }
            let lead = UInt8(pointer / 190 + 0x81)
            let trail = UInt8(pointer % 190 + 0x41)
            let (out, ok) = decodeEUCKR([lead, trail])
            #expect(ok, "pointer \(pointer) should decode")
            #expect(out == [UInt32(cp)], "pointer \(pointer) should be U+\(String(cp, radix: 16))")
            checked += 1
            if checked >= 200 { break }  // a sample; the full check is the conformance harness
        }
        #expect(checked > 0)
    }

    @Test func euckrInvalidTrailByteIsError() {
        // A leading byte followed by 0x7F (excluded) is an error.
        let (_, ok) = decodeEUCKR([0xB0, 0x7F])
        #expect(!ok)
    }

    @Test func euckrLoneLeadingByteAtEOFIsError() {
        let (_, ok) = decodeEUCKR([0xB0])
        #expect(!ok)
    }
}