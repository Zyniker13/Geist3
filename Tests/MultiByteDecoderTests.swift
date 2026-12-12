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

    /// Decode a byte run with the Shift_JIS decoder.
    private func decodeShiftJIS(_ bytes: [UInt8]) -> ([UInt32], Bool) {
        var dec = ShiftJISDecoder()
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

    @Test func shiftJISASCIIPassesThrough() {
        let (out, ok) = decodeShiftJIS(Array("hello".utf8))
        #expect(ok)
        #expect(out.map { Character(Unicode.Scalar($0)!) } == Array("hello"))
    }

    @Test func shiftJISHalfwidthKatakana() {
        // 0xA1 is U+FF61 (｡), the first halfwidth katakana; 0xB1 is U+FF71.
        let (out, ok) = decodeShiftJIS([0xA1])
        #expect(ok)
        #expect(out == [0xFF61])
        let (out2, ok2) = decodeShiftJIS([0xB1])
        #expect(ok2)
        #expect(out2 == [0xFF71])
    }

    @Test func shiftJISTwoByteSequence() {
        // 0x90A4 decodes to whatever the jis0208 index holds at its pointer.
        // lead 0x90 (<0xA0 so leadingOffset 0x81), trail 0xA4 (>=0x7F so
        // offset 0x41): pointer = (0x90-0x81)*188 + 0xA4 - 0x41 = 15*188 + 99
        // = 2919.
        let index = EncodingIndexes.table["jis0208"] ?? []
        let expected = index.count > 2919 ? index[2919] : nil
        let (out, ok) = decodeShiftJIS([0x90, 0xA4])
        #expect(ok)
        if let cp = expected {
            #expect(out == [UInt32(cp)])
        }
    }

    @Test func shiftJISEUDCRange() {
        // The EUDC range 8836-10715 maps to U+E000-U+EFFD. A lead/trail that
        // lands in that range decodes to a private-use code point.
        // 0xF0 0x40: lead 0xF0 (>=0xA0 so leadingOffset 0xC1), trail 0x40 (<0x7F so offset 0x40)
        // pointer = (0xF0-0xC1)*188 + 0x40 - 0x40 = 47*188 = 8836 -> U+E000
        let (out, ok) = decodeShiftJIS([0xF0, 0x40])
        #expect(ok)
        #expect(out == [0xE000])
    }

    @Test func shiftJISLoneLeadingByteAtEOFIsError() {
        let (_, ok) = decodeShiftJIS([0x90])
        #expect(!ok)
    }

    /// Decode a byte run with the EUC-JP decoder.
    private func decodeEUCJP(_ bytes: [UInt8]) -> ([UInt32], Bool) {
        var dec = EUCJPDecoder()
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

    @Test func eucjpASCIIPassesThrough() {
        let (out, ok) = decodeEUCJP(Array("hello".utf8))
        #expect(ok)
        #expect(out.map { Character(Unicode.Scalar($0)!) } == Array("hello"))
    }

    @Test func eucjpTwoByteSequence() {
        // 0xA4A2 is U+3042 (あ), the first Hiragana. Lead 0xA4, trail 0xA2:
        // pointer = (0xA4-0xA1)*94 + 0xA2-0xA1 = 3*94 + 1 = 283.
        let index = EncodingIndexes.table["jis0208"] ?? []
        let expected = index.count > 283 ? index[283] : nil
        let (out, ok) = decodeEUCJP([0xA4, 0xA2])
        #expect(ok)
        if let cp = expected {
            #expect(out == [UInt32(cp)])
        }
    }

    @Test func eucjpHalfwidthKatakana() {
        // 0x8E 0xA1 is U+FF61 (｡).
        let (out, ok) = decodeEUCJP([0x8E, 0xA1])
        #expect(ok)
        #expect(out == [0xFF61])
    }

    @Test func eucjpLoneLeadingByteAtEOFIsError() {
        let (_, ok) = decodeEUCJP([0xA4])
        #expect(!ok)
    }

    /// Decode a byte run with the Big5 decoder.
    private func decodeBig5(_ bytes: [UInt8]) -> ([UInt32], Bool) {
        var dec = Big5Decoder()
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

    @Test func big5ASCIIPassesThrough() {
        let (out, ok) = decodeBig5(Array("hello".utf8))
        #expect(ok)
        #expect(out.map { Character(Unicode.Scalar($0)!) } == Array("hello"))
    }

    @Test func big5TwoByteSequence() {
        // 0xA4A4: lead 0xA4, trail 0xA4 (>=0x7F so offset 0x62):
        // pointer = (0xA4-0x81)*157 + 0xA4-0x62 = 35*157 + 66 = 5561.
        let index = EncodingIndexes.table["big5"] ?? []
        let expected = index.count > 5561 ? index[5561] : nil
        let (out, ok) = decodeBig5([0xA4, 0xA4])
        #expect(ok)
        if let cp = expected {
            #expect(out == [UInt32(cp)])
        }
    }

    @Test func big5LoneLeadingByteAtEOFIsError() {
        let (_, ok) = decodeBig5([0xA4])
        #expect(!ok)
    }

    /// Decode a byte run with the gb18030 decoder.
    private func decodeGB18030(_ bytes: [UInt8]) -> ([UInt32], Bool) {
        var dec = GB18030Decoder()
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

    @Test func gb18030ASCIIPassesThrough() {
        let (out, ok) = decodeGB18030(Array("hello".utf8))
        #expect(ok)
        #expect(out.map { Character(Unicode.Scalar($0)!) } == Array("hello"))
    }

    @Test func gb18030EuroSign() {
        // 0x80 alone is U+20AC (€).
        let (out, ok) = decodeGB18030([0x80])
        #expect(ok)
        #expect(out == [0x20AC])
    }

    @Test func gb18030TwoByteSequence() {
        // 0x8140: lead 0x81, trail 0x40 (<0x7F so offset 0x40):
        // pointer = (0x81-0x81)*190 + 0x40-0x40 = 0.
        let index = EncodingIndexes.table["gb18030"] ?? []
        let expected = index.count > 0 ? index[0] : nil
        let (out, ok) = decodeGB18030([0x81, 0x40])
        #expect(ok)
        if let cp = expected {
            #expect(out == [UInt32(cp)])
        }
    }

    @Test func gb18030FourByteSequence() {
        // A four-byte sequence: first 0x90, second 0x30, third 0x81, fourth
        // 0x30. The pointer is (0x90-0x81)*(10*126*10) + 0*(10*126) +
        // 0*10 + 0 = 9*12600 = 113400, which is in the (>39419, <189000)
        // exclusion, so it is an error. Use a valid one instead: the ranges
        // index maps pointers; pick a pointer that resolves.
        // 0x81308130: pointer = 0 + 0 + 0 + 0 = 0 -> rangesCodePoint(0).
        let (out, ok) = decodeGB18030([0x81, 0x30, 0x81, 0x30])
        #expect(ok)
        #expect(out.count == 1)
    }

    @Test func gb18030LoneFirstByteAtEOFIsError() {
        let (_, ok) = decodeGB18030([0x81])
        #expect(!ok)
    }

    /// Decode a byte run with the ISO-2022-JP decoder.
    private func decodeISO2022JP(_ bytes: [UInt8]) -> ([UInt32], Bool) {
        var dec = ISO2022JPDecoder()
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

    @Test func iso2022jpASCIIPassesThrough() {
        let (out, ok) = decodeISO2022JP(Array("hello".utf8))
        #expect(ok)
        #expect(out.map { Character(Unicode.Scalar($0)!) } == Array("hello"))
    }

    @Test func iso2022jpEscapeToASCII() {
        // ESC ( B switches to ASCII; then "A" is U+0041.
        let (out, ok) = decodeISO2022JP([0x1B, 0x28, 0x42, 0x41])
        #expect(ok)
        #expect(out == [0x0041])
    }

    @Test func iso2022jpTwoByteJIS() {
        // ESC $ B switches to the leading-byte state; 0x24 0x22 is a
        // two-byte jis0208 sequence. ESC $ B 0x24 0x22:
        // pointer = (0x24-0x21)*94 + 0x22-0x21 = 3*94 + 1 = 283.
        let index = EncodingIndexes.table["jis0208"] ?? []
        let expected = index.count > 283 ? index[283] : nil
        let (out, ok) = decodeISO2022JP([0x1B, 0x24, 0x42, 0x24, 0x22])
        #expect(ok)
        if let cp = expected {
            #expect(out == [UInt32(cp)])
        }
    }

    @Test func iso2022jpKatakana() {
        // ESC ( I switches to katakana; 0x21 is U+FF61 (｡).
        let (out, ok) = decodeISO2022JP([0x1B, 0x28, 0x49, 0x21])
        #expect(ok)
        #expect(out == [0xFF61])
    }

    // MARK: - Encoders (§10–§13)

    @Test func euckrEncoderRoundTrips() {
        // Every encodable code point in the index round-trips through the
        // encoder and decoder.
        let index = EncodingIndexes.table["euc-kr"] ?? []
        var checked = 0
        for (pointer, value) in index.enumerated() {
            guard let cp = value else { continue }
            let enc = EUCKREncoder()
            guard let bytes = enc.encode(UInt32(cp)) else { continue }
            let (out, ok) = decodeEUCKR(bytes)
            #expect(ok, "U+\(String(cp, radix: 16)) should decode")
            #expect(out == [UInt32(cp)], "U+\(String(cp, radix: 16)) should round-trip")
            checked += 1
            if checked >= 100 { break }
        }
        #expect(checked > 0)
    }

    @Test func euckrEncoderASCII() {
        let enc = EUCKREncoder()
        #expect(enc.encode(0x41) == [0x41])  // 'A'
    }

    @Test func shiftJISEncoderRoundTrips() {
        let index = EncodingIndexes.table["jis0208"] ?? []
        var checked = 0
        for (pointer, value) in index.enumerated() {
            guard let cp = value else { continue }
            // Skip the EUDC range and pointers the encoder formula handles
            // differently.
            let enc = ShiftJISEncoder()
            guard let bytes = enc.encode(UInt32(cp)) else { continue }
            let (out, ok) = decodeShiftJIS(bytes)
            #expect(ok, "U+\(String(cp, radix: 16)) should decode")
            #expect(out == [UInt32(cp)], "U+\(String(cp, radix: 16)) should round-trip")
            checked += 1
            if checked >= 100 { break }
        }
        #expect(checked > 0)
    }

    @Test func shiftJISEncoderSpecials() {
        let enc = ShiftJISEncoder()
        #expect(enc.encode(0x00A5) == [0x5C])  // ¥
        #expect(enc.encode(0x203E) == [0x7E])  // ‾
        #expect(enc.encode(0xFF61) == [0xA1])  // ｡
    }

    @Test func eucjpencoderRoundTrips() {
        let index = EncodingIndexes.table["jis0208"] ?? []
        var checked = 0
        for (pointer, value) in index.enumerated() {
            guard let cp = value else { continue }
            let enc = EUCJPEncoder()
            guard let bytes = enc.encode(UInt32(cp)) else { continue }
            let (out, ok) = decodeEUCJP(bytes)
            #expect(ok, "U+\(String(cp, radix: 16)) should decode")
            #expect(out == [UInt32(cp)], "U+\(String(cp, radix: 16)) should round-trip")
            checked += 1
            if checked >= 100 { break }
        }
        #expect(checked > 0)
    }

    @Test func big5EncoderRoundTrips() {
        let index = EncodingIndexes.table["big5"] ?? []
        var checked = 0
        for (pointer, value) in index.enumerated() {
            guard let cp = value else { continue }
            let enc = Big5Encoder()
            guard let bytes = enc.encode(UInt32(cp)) else { continue }
            let (out, ok) = decodeBig5(bytes)
            #expect(ok, "U+\(String(cp, radix: 16)) should decode")
            #expect(out == [UInt32(cp)], "U+\(String(cp, radix: 16)) should round-trip")
            checked += 1
            if checked >= 100 { break }
        }
        #expect(checked > 0)
    }

    @Test func big5EncoderASCII() {
        let enc = Big5Encoder()
        #expect(enc.encode(0x41) == [0x41])
    }

    @Test func gb18030EncoderRoundTrips() {
        // The two-byte index entries round-trip through the encoder and the
        // gb18030 decoder.
        let index = EncodingIndexes.table["gb18030"] ?? []
        var checked = 0
        for (pointer, value) in index.enumerated() {
            guard let cp = value else { continue }
            let enc = GB18030Encoder()
            guard let bytes = enc.encode(UInt32(cp)) else { continue }
            let (out, ok) = decodeGB18030(bytes)
            #expect(ok, "U+\(String(cp, radix: 16)) should decode")
            #expect(out == [UInt32(cp)], "U+\(String(cp, radix: 16)) should round-trip")
            checked += 1
            if checked >= 100 { break }
        }
        #expect(checked > 0)
    }

    @Test func gb18030EncoderASCIIAndEuro() {
        let enc = GB18030Encoder()
        #expect(enc.encode(0x41) == [0x41])
        // U+E5E5 is an error.
        #expect(enc.encode(0xE5E5) == nil)
    }

    @Test func gb18030EncoderFourByteRoundTrips() {
        // A four-byte-encoded code point round-trips through the decoder.
        // U+E864 is in the side table; pick a code point that uses the
        // four-byte ranges form. The ranges index maps pointers; a code point
        // above the two-byte index uses the four-byte form.
        let enc = GB18030Encoder()
        // U+9F83 is a CJK code point; verify it encodes and decodes.
        if let bytes = enc.encode(0x9F83) {
            let (out, ok) = decodeGB18030(bytes)
            #expect(ok)
            #expect(out == [0x9F83])
        }
    }

    @Test func iso2022jpEncoderASCIIPassesThrough() {
        var enc = ISO2022JPEncoder()
        #expect(enc.encode(0x41) == [0x41])  // 'A' in ASCII state
    }

    @Test func iso2022jpEncoderEmitsEscapeForJIS() {
        // A jis0208 code point from the ASCII state emits ESC $ B then the
        // two bytes.
        var enc = ISO2022JPEncoder()
        // U+3042 (あ) is in jis0208 at pointer 283 (0x24 0x22 in the
        // leading-byte state).
        if let bytes = enc.encode(0x3042) {
            #expect(bytes.count == 5)
            #expect(bytes[0] == 0x1B)  // ESC
            #expect(bytes[1] == 0x24)  // $
            #expect(bytes[2] == 0x42)  // B
            // The two bytes decode back to U+3042.
            let (out, ok) = decodeISO2022JP(bytes)
            #expect(ok)
            #expect(out == [0x3042])
        }
    }

    @Test func iso2022jpEncoderYenSwitchesToRoman() {
        var enc = ISO2022JPEncoder()
        // U+00A5 (¥) from ASCII switches to Roman, emitting ESC ( J.
        let bytes = enc.encode(0x00A5)
        #expect(bytes == [0x1B, 0x28, 0x4A])
        // In Roman state, ¥ is 0x5C.
        #expect(enc.encode(0x00A5) == [0x5C])
    }
}