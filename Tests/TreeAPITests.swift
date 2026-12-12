import Testing
@testable import HTML

/// The tree API (the ROADMAP's M7): navigation, attribute lookup by namespace
/// and name, text content, and the streaming token API.
@Suite("Tree API")
struct TreeAPITests {

    @Test func textContentConcatenatesDescendantText() {
        let doc = HTMLParser.parse("<p>Hello <b>world</b>!</p>")
        #expect(doc.textContent == "Hello world!")
    }

    @Test func navigationFindsElementsByName() {
        let doc = HTMLParser.parse("<div><p>one</p><p>two</p></div>")
        let html = doc.rootElement
        #expect(html != nil)
        let paragraphs = html!.elements(withLocalName: "p")
        #expect(paragraphs.count == 2)
        #expect(paragraphs[0].textContent == "one")
        #expect(paragraphs[1].textContent == "two")
    }

    @Test func attributeLookupByName() {
        let doc = HTMLParser.parse("<a href=\"http://example.com\">link</a>")
        let links = doc.rootElement!.elements(withLocalName: "a")
        #expect(links.count == 1)
        #expect(links[0].attribute("href") == "http://example.com")
    }

    @Test func attributeLookupByNamespace() {
        // An SVG element's xlink:href attribute is adjusted into the xlink
        // namespace with the name "href" (§13.2.6.5's adjust foreign
        // attributes); the HTML-namespace lookup misses it, the xlink-namespace
        // lookup finds it.
        let doc = HTMLParser.parse("<svg><a xlink:href=\"http://example.com\"/></svg>")
        let svg = doc.rootElement!.elements(withLocalName: "svg")
        #expect(svg.count == 1)
        let anchors = svg[0].elements(withLocalName: "a")
        #expect(anchors.count == 1)
        #expect(anchors[0].attribute("href", namespace: .xlink) == "http://example.com")
        // The HTML-namespace lookup misses the xlink-namespaced attribute.
        #expect(anchors[0].attribute("href") == nil)
    }

    @Test func firstElementChildAndDescendants() {
        let doc = HTMLParser.parse("<div><span><b>deep</b></span></div>")
        let div = doc.rootElement!.elements(withLocalName: "div")[0]
        #expect(div.firstElementChild?.localName == "span")
        let descendants = div.descendantElements
        #expect(descendants.contains { $0.localName == "b" })
    }

    @Test func streamingTokenAPI() {
        // The streaming token API returns the tokenizer's output without
        // building a tree.
        let tokens = HTMLParser.tokenize("<p>Hello</p>")
        #expect(!tokens.isEmpty)
        // The token stream has a start tag, a character, and an end tag.
        let hasStartTag = tokens.contains {
            if case .startTag(let name, _, _) = $0 { return name == "p" }
            return false
        }
        let hasCharacter = tokens.contains {
            if case .character(let data) = $0 { return data == "Hello" }
            return false
        }
        #expect(hasStartTag)
        #expect(hasCharacter)
    }

    @Test func streamingTokenAPIFromBytes() {
        let tokens = HTMLParser.tokenize(Array("<br>".utf8))
        #expect(!tokens.isEmpty)
    }
}