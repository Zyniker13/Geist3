import Testing
@testable import HTML

@Suite("Byte stream decoder")
struct ByteStreamDecoderTests {
    @Test func utf8Decoding() {
        let r = ByteStreamDecoder.decode(Array("<p>héllo</p>".utf8), encoding: "UTF-8")
        #expect(r.string == "<p>héllo</p>")
        #expect(r.errors.isEmpty)
    }

    @Test func bomChangesEncodingAndIsSkipped() {
        // UTF-8 BOM followed by "abc" in UTF-8.
        let r = ByteStreamDecoder.decode([0xEF, 0xBB, 0xBF] + Array("abc".utf8), encoding: "windows-1252")
        #expect(r.encoding == "UTF-8")
        #expect(r.string == "abc")
    }

    @Test func utf16LEDecoding() {
        var bytes: [UInt8] = [0xFF, 0xFE]  // BOM
        bytes += [0x61, 0x00, 0x62, 0x00, 0x63, 0x00]  // "abc" in UTF-16LE
        let r = ByteStreamDecoder.decode(bytes, encoding: "windows-1252")
        #expect(r.encoding == "UTF-16LE")
        #expect(r.string == "abc")
    }

    @Test func singleByteDecoding() {
        // windows-1252: byte 0x80 is the euro sign.
        let r = ByteStreamDecoder.decode([0x80, 0x41], encoding: "windows-1252")
        #expect(r.string == "€A")
    }

    @Test func newlineNormalization() {
        // CR, CRLF, and LF all become a single LF.
        let r = ByteStreamDecoder.decode(Array("a\r\nb\rc\nd".utf8), encoding: "UTF-8")
        #expect(r.string == "a\nb\nc\nd")
    }

    @Test func controlCharactersBecomeReplacement() {
        // A bare NUL in the input becomes U+FFFD.
        let r = ByteStreamDecoder.decode([0x41, 0x00, 0x42], encoding: "UTF-8")
        #expect(r.string == "A\u{FFFD}B")
        #expect(!r.errors.isEmpty)
    }

    @Test func invalidUtf8IsReported() {
        let r = ByteStreamDecoder.decode([0xC3, 0x28], encoding: "UTF-8")
        #expect(!r.errors.isEmpty)
    }

    @Test func unsupportedEncodingUsesReplacement() {
        // An unsupported encoding decodes every byte as U+FFFD (the
        // replacement encoder), per the Encoding Standard.
        let r = ByteStreamDecoder.decode([0x41], encoding: "not-a-real-encoding")
        #expect(r.string == "\u{FFFD}")
        #expect(!r.errors.isEmpty)
    }
}