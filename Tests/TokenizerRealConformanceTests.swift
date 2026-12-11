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
                let expected = expectedTokens(c)
                // A case passes when it matches in every initial state it
                // lists (the spec's requirement); an empty list means the
                // data state.
                let states: [String?] = c.initialStates?.isEmpty == false ? c.initialStates! : [nil]
                var allMatch = true
                for st in states {
                    if tokenizeToStrings(c.input, initialState: st) != expected {
                        allMatch = false
                        break
                    }
                }
                if allMatch {
                    matched += 1
                } else if mismatches.count < 5 {
                    mismatches.append("\(name): \(c.description)\n  input: \(c.input.prefix(60))\n  expected: \(expected)\n  actual:   \(tokenizeToStrings(c.input, initialState: states.first ?? nil))")
                }
            }
        }

        print("tokenizer: \(matched)/\(total) cases match html5lib")
        // Break the failures down by the first token type expected, to
        // show which states are missing.
        var byExpected = [String: Int]()
        var byFile = [String: Int]()
        var doctypeMismatches: [String] = []
        var characterMismatches: [String] = []
        var startTagMismatches: [String] = []
        var test3Mismatches: [String] = []
        var numericMismatches: [String] = []
        var entityMismatches: [String] = []
        for name in files {
            let url = dir.appendingPathComponent(name)
            let cases = try Harness.parseTokenizerTest(url)
            for c in cases {
                let actual = tokenizeToStrings(c.input, initialState: c.initialStates?.first)
                let expected = expectedTokens(c)
                if actual != expected, let first = expected.first {
                    byExpected[first[0], default: 0] += 1
                    byFile[name, default: 0] += 1
                    if first[0] == "DOCTYPE" && doctypeMismatches.count < 6 {
                        doctypeMismatches.append("\(name): \(c.description)\n  input: \(c.input.prefix(50))\n  expected: \(expected)\n  actual:   \(actual)")
                    }
                    if first[0] == "Character" && characterMismatches.count < 8 {
                        characterMismatches.append("\(name): \(c.description)\n  input: \(c.input.prefix(50))\n  expected: \(expected)\n  actual:   \(actual)")
                    }
                    if first[0] == "StartTag" && startTagMismatches.count < 8 {
                        startTagMismatches.append("\(name): \(c.description)\n  input: \(c.input.prefix(50))\n  expected: \(expected)\n  actual:   \(actual)")
                    }
                    if name == "test3.test" && test3Mismatches.count < 8 {
                        test3Mismatches.append("\(name): \(c.description)\n  input: \(c.input.prefix(50))\n  expected: \(expected)\n  actual:   \(actual)")
                    }
                    if name == "numericEntities.test" && numericMismatches.count < 8 {
                        numericMismatches.append("\(name): \(c.description)\n  input: \(c.input.prefix(50))\n  expected: \(expected)\n  actual:   \(actual)")
                    }
                    if name == "entities.test" && entityMismatches.count < 8 {
                        entityMismatches.append("\(name): \(c.description)\n  input: \(c.input.prefix(50))\n  expected: \(expected)\n  actual:   \(actual)")
                    }
                }
            }
        }
        let sorted = byExpected.sorted { $0.value > $1.value }
        print("failures by expected first token: \(sorted.prefix(10))")
        print("failures by file: \(byFile.sorted { $0.value > $1.value }.prefix(8))")
        for m in doctypeMismatches { print("DOCTYPE-MISMATCH " + m) }
        for m in characterMismatches { print("CHAR-MISMATCH " + m) }
        for m in startTagMismatches { print("STARTTAG-MISMATCH " + m) }
        for m in test3Mismatches { print("TEST3-MISMATCH " + m) }
        for m in numericMismatches { print("NUMERIC-MISMATCH " + m) }
        for m in entityMismatches { print("ENTITY-MISMATCH " + m) }
        for m in mismatches { print(m) }
        // Not an assertion yet: this reports progress until M2 is done.
        #expect(total > 1000)
    }

    /// Tokenize and render each token the way the test data spells it.
    /// The input goes through newline normalization first, as the real
    /// parser's input stream does (§13.2.3.2): CR and CRLF become LF.
    private func tokenizeToStrings(_ input: String, initialState: String? = nil) -> [[String]] {
        let normalized = normalizeNewlines(input)
        var t: Tokenizer
        switch initialState {
        case "RCDATA state":
            t = Tokenizer(normalized, startState: .rcdata, lastStartTag: "xmp")
        case "RAWTEXT state":
            t = Tokenizer(normalized, startState: .rawtext, lastStartTag: "xmp")
        case "PLAINTEXT state":
            t = Tokenizer(normalized, startState: .plaintext)
        case "Script data state":
            t = Tokenizer(normalized, startState: .scriptData)
        case "CDATA section state":
            t = Tokenizer(normalized, startState: .cdataSection)
        default:
            t = Tokenizer(normalized)
        }
        return t.tokenize().map { token in
            switch token {
            case .character(let s):
                return ["Character", s]
            case .doctype(let name, let pub, let sys, let correct):
                return ["DOCTYPE", name ?? "<null>", pub ?? "<null>", sys ?? "<null>",
                        correct ? "True" : "False"]
            case .startTag(let name, let attrs, let selfClosing):
                var out = ["StartTag", name]
                // The test data always includes the attributes dict, even
                // when empty ({}), and a self-closing flag when true.
                let parts = attrs.map { "\"\($0.name)\": \"\($0.value)\"" }
                out.append("{" + parts.joined(separator: ", ") + "}")
                if selfClosing {
                    out.append("True")
                }
                return out
            case .endTag(let name):
                return ["EndTag", name]
            case .comment(let s):
                return ["Comment", s]
            case .processingInstruction(let target, let data):
                return ["ProcessingInstruction", target, data]
            }
        }
    }

    /// Normalize newlines as the input stream does: CR and CRLF become LF.
    private func normalizeNewlines(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        var iter = s.makeIterator()
        var pendingCR = false
        while let c = iter.next() {
            if pendingCR {
                pendingCR = false
                if c == "\r" { continue }  // CRLF: skip the CR's LF partner
                out.append("\n")
            }
            if c == "\r" {
                pendingCR = true
                continue
            }
            out.append(c == "\n" ? "\n" : c)
        }
        if pendingCR { out.append("\n") }  // trailing CR
        return out
    }

    /// The expected tokens from a test case, rendered the same way.
    private func expectedTokens(_ c: Harness.TokenizerCase) -> [[String]] {
        c.output.map { token in
            var out: [String] = []
            for (i, field) in token.enumerated() {
                if i == 0 {
                    // The token type.
                    out.append(field as? String ?? String(describing: field ?? ""))
                    continue
                }
                if let s = field as? String {
                    out.append(s)
                } else if field == nil {
                    out.append("<null>")
                } else if let b = field as? Bool {
                    out.append(b ? "True" : "False")
                } else if let dict = field as? [String: String] {
                    // Attributes: render as {"name": "value", ...}.
                    let parts = dict.sorted { $0.key < $1.key }.map { "\"\($0.key)\": \"\($0.value)\"" }
                    out.append("{" + parts.joined(separator: ", ") + "}")
                } else {
                    out.append(String(describing: field!))
                }
            }
            return out
        }
    }
}