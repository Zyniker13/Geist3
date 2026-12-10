import Testing
@testable import HTML

@Suite("UTF-8 decoder")
struct UTF8DecoderTests {
    @Test func asciiPassesThrough() {
        var out: [Unicode.Scalar] = []
        #expect(UTF8Decoder.decode(bytes: Array("hello".utf8), into: &out))
        #expect(out.map { Character($0) } == Array("hello"))
    }

    @Test func twoByteSequences() {
        var out: [Unicode.Scalar] = []
        #expect(UTF8Decoder.decode(bytes: [0xC3, 0xA9], into: &out))  // é
        #expect(out == [Unicode.Scalar(0xE9)])
    }

    @Test func threeAndFourByteSequences() {
        var out: [Unicode.Scalar] = []
        #expect(UTF8Decoder.decode(bytes: [0xE2, 0x82, 0xAC], into: &out))  // €
        #expect(UTF8Decoder.decode(bytes: [0xF0, 0x9F, 0x98, 0x80], into: &out))  // 😀
        #expect(out == [Unicode.Scalar(0x20AC), Unicode.Scalar(0x1F600)])
    }

    @Test func malformedSequencesFail() {
        let bad: [[UInt8]] = [
            [0x80],                    // stray continuation
            [0xC0, 0x80],              // overlong NUL
            [0xC1, 0xBF],              // overlong
            [0xE0, 0x80, 0x80],        // overlong
            [0xED, 0xA0, 0x80],        // surrogate D800
            [0xF4, 0x90, 0x80, 0x80],  // above U+10FFFF
            [0xE2, 0x82],              // truncated
            [0xF0, 0x9F],              // truncated
            [0xFF],                    // never a lead byte
        ]
        for bytes in bad {
            var out: [Unicode.Scalar] = []
            #expect(!UTF8Decoder.decode(bytes: bytes, into: &out),
                    "should reject \(bytes.map { String($0, radix: 16) })")
        }
    }
}