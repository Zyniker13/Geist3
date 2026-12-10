import Testing
@testable import HTML

@Suite("Public API skeleton")
struct PublicAPITests {
    @Test func parseReturnsADocument() {
        let doc = HTMLParser.parse("<p>hello</p>")
        #expect(doc.children.isEmpty) // the tokenizer is not built yet (M2)
    }

    @Test func parseBytesReturnsADocument() {
        let doc = HTMLParser.parse(Array("<p>hello</p>".utf8))
        #expect(doc.children.isEmpty)
    }

    @Test func parseFragmentReturnsNodes() {
        let context = Element(namespace: .html, localName: "div")
        let nodes = HTMLParser.parseFragment("<p>hi</p>", context: context)
        #expect(nodes.isEmpty)
    }
}