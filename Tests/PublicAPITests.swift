import Testing
@testable import HTML

@Suite("Public API skeleton")
struct PublicAPITests {
    @Test func parseReturnsADocument() {
        let doc = HTMLParser.parse("<p>hello</p>")
        // The parser builds a real tree: html > head + body > p > "hello".
        #expect(!doc.children.isEmpty)
        if case .element(let html) = doc.children.first {
            #expect(html.localName == "html")
        } else {
            Issue.record("expected an html element")
        }
    }

    @Test func parseBytesReturnsADocument() {
        let doc = HTMLParser.parse(Array("<p>hello</p>".utf8))
        #expect(!doc.children.isEmpty)
    }

    @Test func parseFragmentReturnsNodes() {
        let context = Element(namespace: .html, localName: "div")
        let nodes = HTMLParser.parseFragment("<p>hi</p>", context: context)
        // §13.4: the fragment holds the parsed nodes, not an empty list.
        #expect(!nodes.isEmpty)
        if case .element(let p) = nodes.first, p.localName == "p" {
            #expect(p.children.count == 1)
        } else {
            Issue.record("expected a <p> element in the fragment")
        }
    }
}