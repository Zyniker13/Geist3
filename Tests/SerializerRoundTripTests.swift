import Testing
import Foundation
@testable import HTML

/// The round-trip invariant (§13.3's serialization): serializing a document,
/// re-tokenizing the serialization, and serializing again produces the same
/// string — the serializer's output is a fixed point. The M5 "Done when"
/// criterion checks this for 10,000 seeded inputs.
struct SerializerRoundTripTests {

    /// Convert a tokenizer token stream into the serializer's token stream.
    /// Void elements become empty-tag tokens; self-closing start tags become
    /// empty-tag tokens; processing instructions become comments.
    static func serializerTokens(from tokens: [Token]) -> [SerializerToken] {
        var out: [SerializerToken] = []
        for token in tokens {
            switch token {
            case .character(let data):
                out.append(.characters(data))
            case .doctype(let name, let pub, let sys, _):
                out.append(.doctype(name: name, publicIdentifier: pub, systemIdentifier: sys))
            case .startTag(let name, let attrs, let selfClosing):
                let sa = attrs.map { SerializerAttribute(name: $0.name, value: $0.value) }
                if selfClosing {
                    out.append(.emptyTag(name: name, attributes: sa))
                } else {
                    out.append(.startTag(name: name, attributes: sa))
                }
            case .endTag(let name):
                out.append(.endTag(name: name))
            case .comment(let data):
                out.append(.comment(data))
            case .processingInstruction(let target, let data):
                // A processing instruction serializes as a comment.
                out.append(.comment("\(target) \(data)"))
            }
        }
        return out
    }

    /// Tokenize a string and convert to the serializer's tokens.
    static func tokensForRoundTrip(_ html: String) -> [SerializerToken] {
        var tokenizer = Tokenizer(html)
        let raw = tokenizer.tokenize()
        return serializerTokens(from: raw)
    }

    /// Serialize, re-tokenize, and re-serialize; return both serializations.
    static func roundTrip(_ html: String) -> (String, String) {
        let first = Serializer().serialize(tokensForRoundTrip(html))
        let second = Serializer().serialize(tokensForRoundTrip(first))
        return (first, second)
    }

    @Test func roundTripIsIdempotent() {
        // A fixed set of representative inputs; each must round-trip to the
        // same serialization.
        let inputs = [
            "<p>Hello</p>",
            "<div><p>Nested</p></div>",
            "<a href=\"http://example.com\">link</a>",
            "<img src=\"x.png\">",
            "<br>",
            "<ul><li>one</li><li>two</li></ul>",
            "<table><tr><td>cell</td></tr></table>",
            "<!-- comment -->",
            "<!DOCTYPE html>",
            "<script>var x = 1 < 2;</script>",
            "<style>a > b { color: red; }</style>",
            "<pre>  spaced  </pre>",
            "<textarea>  text  </textarea>",
            "<input type=\"text\" value=\"\" >",
            "<p>Text with <em>emphasis</em> and <strong>strong</strong>.</p>",
            "<div class=\"a b\" id=\"x\">content</div>",
            "<span data-value='single'>quoted</span>",
            "<hr>",
            "<meta charset=\"utf-8\">",
            "<title>Page</title>",
        ]
        for input in inputs {
            let (first, second) = Self.roundTrip(input)
            #expect(first == second, "round-trip not idempotent for \(input): \(first) vs \(second)")
        }
    }

    @Test func roundTripIsIdempotentForSeededInputs() {
        // 10,000 seeded inputs: a deterministic sequence of varied HTML
        // fragments. Each must round-trip to the same serialization.
        var mismatched = 0
        var firstMismatch: String?
        var seed: UInt64 = 0x243F6A8885A308D3
        func nextRandom() -> UInt64 {
            // xorshift64*
            seed ^= seed >> 12
            seed ^= seed << 25
            seed ^= seed >> 27
            return seed &* 0x2545F4914F6CDD1D
        }
        let tags = ["p", "div", "span", "a", "em", "strong", "ul", "li", "table", "tr", "td", "h1", "h2", "pre", "b", "i"]
        let voidTags = ["br", "hr", "img", "input", "meta", "link"]
        let attrs = ["class", "id", "href", "src", "title", "data-x"]
        let texts = ["hello", "world", "foo bar", "a<b", "x&y", "  spaces  ", "text"]

        func pick<T>(_ array: [T]) -> T {
            array[Int(nextRandom() % UInt64(array.count))]
        }

        for _ in 0..<10_000 {
            var html = ""
            let depth = Int(nextRandom() % 4)
            // Build a small nested structure.
            for _ in 0..<depth {
                let tag = pick(tags)
                html += "<\(tag)"
                if nextRandom() % 2 == 0 {
                    let attr = pick(attrs)
                    let val = pick(texts)
                    html += " \(attr)=\"\(val)\""
                }
                html += ">"
            }
            // Leaf content.
            switch nextRandom() % 3 {
            case 0:
                html += pick(texts)
            case 1:
                html += "<\(pick(voidTags))>"
            default:
                html += "<!--c-->"
            }
            // Close the open tags.
            for _ in 0..<depth {
                html += "</\(pick(tags))>"
            }

            let (first, second) = Self.roundTrip(html)
            if first != second {
                mismatched += 1
                if firstMismatch == nil { firstMismatch = html }
            }
        }
        #expect(mismatched == 0, "round-trip mismatched for \(mismatched) of 10000 seeded inputs; first: \(firstMismatch ?? "?")")
    }
}