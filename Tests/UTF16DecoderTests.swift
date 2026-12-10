import Testing
@testable import HTML

@Suite("UTF-16 decoder")
struct UTF16DecoderTests {
    @Test func bmpCharacters() {
        var out: [Unicode.Scalar] = []
        // "A" in UTF-16LE and BE.
        #expect(UTF16Decoder.decode(bytes: [0x41, 0x00], littleEndian: true, into: &out))
        #expect(out == [Unicode.Scalar(0x41)])
        out = []
        #expect(UTF16Decoder.decode(bytes: [0x00, 0x41], littleEndian: false, into: &out))
        #expect(out == [Unicode.Scalar(0x41)])
    }

    @Test func surrogatePairs() {
        var out: [Unicode.Scalar] = []
        // U+1F600 (😀) = D83D DE00.
        #expect(UTF16Decoder.decode(bytes: [0x3D, 0xD8, 0x00, 0xDE], littleEndian: true, into: &out))
        #expect(out == [Unicode.Scalar(0x1F600)])
        out = []
        #expect(UTF16Decoder.decode(bytes: [0xD8, 0x3D, 0xDE, 0x00], littleEndian: false, into: &out))
        #expect(out == [Unicode.Scalar(0x1F600)])
    }

    @Test func loneSurrogatesFail() {
        // LE byte order: low byte first, so a unit 0xD8xx is bytes xx D8.
        let bad: [[UInt8]] = [
            [0x00, 0xD8],              // unit 0xD800, lone high at end
            [0x00, 0xDC],              // unit 0xDC00, lone low
            [0x3D, 0xD8],              // high with nothing after
            [0x3D, 0xD8, 0x41, 0x00],  // high followed by non-low (0x0041)
        ]
        for bytes in bad {
            var out: [Unicode.Scalar] = []
            #expect(!UTF16Decoder.decode(bytes: bytes, littleEndian: true, into: &out))
        }
    }

    @Test func oddTrailingByteFails() {
        var out: [Unicode.Scalar] = []
        #expect(!UTF16Decoder.decode(bytes: [0x41, 0x00, 0x42], littleEndian: true, into: &out))
    }
}