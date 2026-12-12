import Testing
import Foundation
@testable import HTML

/// The README's API examples, verified against the real API (the M9 "Done
/// when": "README API guide with examples verified against the real API by a
/// test"). Each example in README.md is reproduced here and its result
/// checked, so the guide cannot drift from the API.
@Suite("README examples")
struct READMEExampleTests {

    @Test func parsingADocument() {
        let doc = HTMLParser.parse("""
            <!DOCTYPE html>
            <html><body><p>Hello <b>world</b></p></body></html>
            """)
        #expect(doc.rootElement?.localName == "html")
        #expect(doc.textContent == "Hello world")
    }

    @Test func parsingFromBytes() {
        let bytes = Array("<p>Hi</p>".utf8)
        let doc = HTMLParser.parse(bytes, encoding: .utf8)
        #expect(doc.rootElement != nil)
    }

    @Test func navigatingTheTree() {
        let doc = HTMLParser.parse("<div><p>one</p><p>two</p></div>")
        let div = doc.rootElement!.elements(withLocalName: "div")[0]
        #expect(div.childElements.count == 2)
        #expect(div.firstElementChild?.localName == "p")
        #expect(div.elements(withLocalName: "p").count == 2)
        #expect(div.descendantElements.count == 2)
    }

    @Test func attributeLookup() {
        let doc = HTMLParser.parse("<a href=\"http://example.com\">link</a>")
        let link = doc.rootElement!.elements(withLocalName: "a")[0]
        #expect(link.attribute("href") == "http://example.com")
    }

    @Test func foreignAttributeNamespace() {
        let doc = HTMLParser.parse("<svg><a xlink:href=\"http://example.com\"/></svg>")
        let svgA = doc.rootElement!.elements(withLocalName: "svg")[0]
            .elements(withLocalName: "a")[0]
        #expect(svgA.attribute("href", namespace: .xlink) == "http://example.com")
    }

    @Test func textContent() {
        let doc = HTMLParser.parse("<p>Hello <b>world</b>!</p>")
        #expect(doc.textContent == "Hello world!")
    }

    @Test func fragments() {
        let context = Element(namespace: .html, localName: "div")
        let nodes = HTMLParser.parseFragment("<b>bold</b> text", context: context)
        #expect(!nodes.isEmpty)
    }

    @Test func serialization() {
        let tokens = HTMLParser.tokenize("<div>Hello</div>")
        let html = Serializer().serialize(SerializerToken.from(tokens))
        #expect(html == "<div>Hello</div>")
    }

    @Test func limits() {
        let limits = ParserLimits(maxTreeDepth: 1024, maxNodeCount: 4 * 1024 * 1024)
        let doc = HTMLParser.parse("<p>x</p>", limits: limits)
        #expect(doc.rootElement != nil)
    }

    @Test func streamingTokens() {
        let tokens = HTMLParser.tokenize("<p>Hello</p>")
        #expect(!tokens.isEmpty)
    }
}