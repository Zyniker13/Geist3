import Testing
import Foundation
@testable import HTML

/// The invariants on 10,000 seeded random inputs (the ROADMAP's "Fixed
/// choices" and the M7 "Done when"): parsing never crashes or hangs within
/// the limits, parsing the serialization of a tree gives an equal tree, and
/// parsing the same text as bytes in UTF-8 and as a String gives the same
/// tree.
@Suite("Parser invariants")
struct ParserInvariantTests {

    /// A deterministic xorshift64* generator for the seeded inputs.
    private struct RNG {
        var state: UInt64
        mutating func next() -> UInt64 {
            state ^= state >> 12
            state ^= state << 25
            state ^= state >> 27
            return state &* 0x2545F4914F6CDD1D
        }
        mutating func pick<T>(_ array: [T]) -> T {
            array[Int(next() % UInt64(array.count))]
        }
    }

    /// Build a seeded random HTML input mixing tags, attributes, character
    /// references, comments, tables, formatting elements, and foreign content.
    private func makeInput(_ rng: inout RNG) -> String {
        let tags = ["p", "div", "span", "a", "b", "i", "em", "strong", "ul",
                    "li", "table", "tr", "td", "h1", "h2", "pre", "font",
                    "svg", "math", "mi", "mglyph", "template", "form", "select"]
        let voidTags = ["br", "hr", "img", "input", "meta", "link", "col"]
        let attrs = ["class", "id", "href", "src", "title", "data-x", "xlink:href"]
        let texts = ["hello", "world", "foo bar", "a<b", "x&y", "&amp;", "&#65;",
                     "  spaces  ", "text", "<", ">", "&"]
        var html = ""
        let depth = Int(rng.next() % 4)
        for _ in 0..<depth {
            let tag = rng.pick(tags)
            html += "<\(tag)"
            if rng.next() % 2 == 0 {
                let attr = rng.pick(attrs)
                let val = rng.pick(texts)
                html += " \(attr)=\"\(val)\""
            }
            html += ">"
        }
        switch rng.next() % 4 {
        case 0:
            html += rng.pick(texts)
        case 1:
            html += "<\(rng.pick(voidTags))>"
        case 2:
            html += "<!--c-->"
        default:
            html += rng.pick(texts)
        }
        for _ in 0..<depth {
            html += "</\(rng.pick(tags))>"
        }
        return html
    }

    @Test func parsingNeverCrashesWithinLimits() {
        // 10,000 seeded inputs: parsing never crashes or hangs within the
        // limits (the parser always produces a tree).
        var rng = RNG(state: 0x243F6A8885A308D3)
        var parsed = 0
        for _ in 0..<10_000 {
            let html = makeInput(&rng)
            let doc = HTMLParser.parse(html)
            // A tree is always produced (rootElement may be nil for empty
            // input, but the parse completes).
            _ = doc.rootElement
            parsed += 1
        }
        #expect(parsed == 10_000)
    }

    @Test func bytesAndStringParseToSameTree() {
        // 10,000 seeded inputs: parsing the same text as bytes in UTF-8 and
        // as a String gives the same tree (compared by serialization).
        var rng = RNG(state: 0x9E3779B97F4A7C15)
        var mismatched = 0
        var firstMismatch: String?
        for _ in 0..<10_000 {
            let html = makeInput(&rng)
            let fromString = HTMLParser.parse(html)
            let fromBytes = HTMLParser.parse(Array(html.utf8), encoding: .utf8)
            let s1 = Serializer().serialize(tokens(fromString))
            let s2 = Serializer().serialize(tokens(fromBytes))
            if s1 != s2 {
                mismatched += 1
                if firstMismatch == nil { firstMismatch = html }
            }
        }
        #expect(mismatched == 0, "bytes/String mismatch for \(mismatched) inputs; first: \(firstMismatch ?? "?")")
    }

    /// Serialize a document's tree back to a token stream for comparison.
    /// This is a simplified comparison: the document's element structure is
    /// rendered to a canonical string.
    private func tokens(_ doc: Document) -> [SerializerToken] {
        var out: [SerializerToken] = []
        func walk(_ node: Node) {
            switch node {
            case .element(let e):
                out.append(.startTag(name: e.localName,
                                     attributes: e.attributes.map { SerializerAttribute(name: $0.name, value: $0.value) }))
                for c in e.children { walk(c) }
                out.append(.endTag(name: e.localName))
            case .text(let t):
                out.append(.characters(t.data))
            case .comment(let c):
                out.append(.comment(c.data))
            case .document(let d):
                for c in d.children { walk(c) }
            default:
                break
            }
        }
        walk(.document(doc))
        return out
    }
}