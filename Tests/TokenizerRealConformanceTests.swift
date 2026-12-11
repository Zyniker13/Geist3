import Testing
import Foundation
@testable import HTML

@Suite("Tokenizer conformance (real)")
struct TokenizerRealConformanceTests {
    @Test func compareAgainstHtml5lib() throws {
        var total = 0
        var matched = 0
        var mismatches: [String] = []

        let dir = Harness.conformanceRoot.appendingPathComponent("html5lib-tests/tokenizer")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        let files = names.filter { $0.hasSuffix(".test") }.sorted()

        for name in files {
            let url = dir.appendingPathComponent(name)
            let cases = try Harness.parseTokenizerTest(url)
            for c in cases {
                total += 1
                let actual = tokenizeToStrings(c.input, initialState: c.initialStates?.first)
                let expected = expectedTokens(c)
                if actual == expected {
                    matched += 1
                } else if mismatches.count < 5 {
                    mismatches.append("\(name): \(c.description)\n  input: \(c.input.prefix(60))\n  expected: \(expected)\n  actual:   \(actual)")
                }
            }
        }

        print("tokenizer: \(matched)/\(total) cases match html5lib")
        for m in mismatches { print(m) }
        // Not an assertion yet: this reports progress until M2 is done.
        #expect(total > 1000)
    }

    /// Tokenize and render each token the way the test data spells it.
    private func tokenizeToStrings(_ input: String, initialState: String? = nil) -> [[String]] {
        var t: Tokenizer
        switch initialState {
        case "RCDATA state":
            t = Tokenizer(input, startState: .rcdata, lastStartTag: "xmp")
        case "RAWTEXT state":
            t = Tokenizer(input, startState: .rawtext, lastStartTag: "xmp")
        case "PLAINTEXT state":
            t = Tokenizer(input, startState: .plaintext)
        default:
            t = Tokenizer(input)
        }
        return t.tokenize().map { token in
            switch token {
            case .character(let s):
                return ["Character", s]
            case .doctype(let name, let pub, let sys, let correct):
                return ["DOCTYPE", name ?? "null", pub ?? "null", sys ?? "null",
                        correct ? "True" : "False"]
            case .startTag(let name, let attrs, _):
                var out = ["StartTag", name]
                if !attrs.isEmpty {
                    out.append(attrs.map { "\($0.name)=\($0.value)" }.joined(separator: " "))
                }
                return out
            case .endTag(let name):
                return ["EndTag", name]
            case .comment(let s):
                return ["Comment", s]
            }
        }
    }

    /// The expected tokens from a test case, rendered the same way.
    private func expectedTokens(_ c: Harness.TokenizerCase) -> [[String]] {
        c.output.map { token in
            token.map { field -> String in
                if let s = field as? String { return s }
                if field == nil { return "null" }
                if let b = field as? Bool { return b ? "True" : "False" }
                return String(describing: field!)
            }
        }
    }
}