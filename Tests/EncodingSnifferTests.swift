import Testing
@testable import HTML

@Suite("Encoding sniffer")
struct EncodingSnifferTests {
    @Test func bomSniffing() {
        #expect(EncodingSniffer.bomSniff([0xEF, 0xBB, 0xBF, 0x41]) == "UTF-8")
        #expect(EncodingSniffer.bomSniff([0xFE, 0xFF, 0x00, 0x41]) == "UTF-16BE")
        #expect(EncodingSniffer.bomSniff([0xFF, 0xFE, 0x41, 0x00]) == "UTF-16LE")
        #expect(EncodingSniffer.bomSniff([0x41, 0x42]) == nil)
    }

    @Test func bomWinsWithCertainConfidence() {
        let r = EncodingSniffer.sniff([0xEF, 0xBB, 0xBF])
        #expect(r.encoding == "UTF-8")
        #expect(r.certain)
    }

    @Test func prescanFindsMetaCharset() {
        let doc = Array("<!DOCTYPE HTML>\n<meta charset=\"iso-8859-2\">".utf8)
        let r = EncodingSniffer.sniff(doc)
        #expect(r.encoding == "ISO-8859-2")
        #expect(!r.certain)
    }

    @Test func prescanFindsPragmaContentType() {
        let doc = Array("<meta http-equiv=\"Content-Type\" content=\"text/html; charset=windows-1252\">".utf8)
        let r = EncodingSniffer.sniff(doc)
        #expect(r.encoding == "windows-1252")
    }

    @Test func prescanIgnoresCharsetWithoutPragma() {
        // A charset= in content without http-equiv=content-type is ignored
        // unless it is the only meta (need pragma rules).
        let doc = Array("<meta name=\"x\" content=\"charset=utf-8\">".utf8)
        let r = EncodingSniffer.sniff(doc)
        #expect(r.encoding == nil)
    }

    @Test func prescanSkipsCommentsAndTags() {
        let doc = Array("<!-- <meta charset=\"utf-8\"> --><meta charset=\"iso-8859-15\">".utf8)
        let r = EncodingSniffer.sniff(doc)
        #expect(r.encoding == "ISO-8859-15")
    }

    @Test func prescanStopsAt1024Bytes() {
        var doc = [UInt8](repeating: 0x20, count: 1024)
        doc.append(contentsOf: Array("<meta charset=\"utf-8\">".utf8))
        let r = EncodingSniffer.sniff(doc)
        // The meta is past the prescan limit: not found.
        #expect(r.encoding == nil)
    }

    @Test func utf16InPrescanBecomesUTF8() {
        let doc = Array("<meta charset=\"utf-16\">".utf8)
        let r = EncodingSniffer.sniff(doc)
        #expect(r.encoding == "UTF-8")
    }

    @Test func getUserDefinedBecomesWindows1252() {
        let doc = Array("<meta charset=\"x-user-defined\">".utf8)
        let r = EncodingSniffer.sniff(doc)
        #expect(r.encoding == "windows-1252")
    }

    @Test func getAnEncodingTrimsAndMatchesCaseInsensitively() {
        #expect(EncodingSniffer.getEncoding(from: "  UTF-8 ") == "UTF-8")
        #expect(EncodingSniffer.getEncoding(from: "Windows-1252") == "windows-1252")
        #expect(EncodingSniffer.getEncoding(from: "nonsense") == nil)
    }

    @Test func extractEncodingFromMetaContent() {
        #expect(EncodingSniffer.extractEncoding(fromMetaContent: "text/html; charset=iso-8859-5") == "ISO-8859-5")
        #expect(EncodingSniffer.extractEncoding(fromMetaContent: "text/html") == nil)
    }
}