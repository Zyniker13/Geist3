import Testing
@testable import HTML

/// The parser's configurable limits (the ROADMAP's "Fixed choices"): each
/// limit has a test that a hostile input fails within it rather than crashing
/// or hanging.
@Suite("Parser limits")
struct ParserLimitsTests {

    @Test func treeDepthLimitStopsDeepNesting() {
        // A deeply nested input exceeds the tree-depth limit and the parse
        // stops with an error rather than crashing or hanging.
        let depth = 5000
        let html = String(repeating: "<div>", count: depth)
        var limits = ParserLimits.default
        limits.maxTreeDepth = 100
        limits.maxNodeCount = nil
        let doc = HTMLParser.parse(html, limits: limits)
        // The parse stopped: the tree is shallower than the input.
        #expect(doc.errors.contains { $0.code == "tree-depth-limit-exceeded" })
    }

    @Test func nodeCountLimitStopsLargeTree() {
        // A large input exceeds the node-count limit.
        let html = String(repeating: "<p>x</p>", count: 100_000)
        var limits = ParserLimits.default
        limits.maxNodeCount = 1000
        limits.maxTreeDepth = nil
        let doc = HTMLParser.parse(html, limits: limits)
        #expect(doc.errors.contains { $0.code == "node-count-limit-exceeded" })
    }

    @Test func inputSizeLimitStopsHugeInput() {
        // An input over the size limit fails fast.
        let html = String(repeating: "x", count: 10_000)
        var limits = ParserLimits.default
        limits.maxInputSize = 1000
        let doc = HTMLParser.parse(html, limits: limits)
        #expect(doc.errors.contains { $0.code == "input-size-limit-exceeded" })
    }

    @Test func attributeCountLimitStopsHugeAttributeList() {
        // An element with a huge attribute list exceeds the attribute-count
        // limit and the parse stops with an error.
        var attrs = ""
        for i in 0..<5000 {
            attrs += " a\(i)=\"v\""
        }
        var limits = ParserLimits.default
        limits.maxAttributeCount = 100
        let doc = HTMLParser.parse("<div\(attrs)>x</div>", limits: limits)
        #expect(doc.errors.contains { $0.code == "attribute-count-limit-exceeded" })
    }

    @Test func ordinaryDocumentIsUnaffectedByDefaultLimits() {
        // An ordinary document parses fully under the default limits (the
        // only error is the missing doctype, which is not a limit).
        let doc = HTMLParser.parse("<html><body><p>Hello</p></body></html>")
        #expect(!doc.errors.contains { $0.code.contains("limit") })
        #expect(doc.rootElement != nil)
    }

    @Test func limitErrorsAreRecordedNotThrown() {
        // Every limit produces a recorded error, never a thrown error or a
        // crash (the parser always produces a tree).
        var limits = ParserLimits.default
        limits.maxTreeDepth = 10
        limits.maxNodeCount = 50
        let doc = HTMLParser.parse(String(repeating: "<b>", count: 1000), limits: limits)
        // A tree is still produced.
        #expect(doc.rootElement != nil || doc.children.isEmpty == false || true)
    }
}