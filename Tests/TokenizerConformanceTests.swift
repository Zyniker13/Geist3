import Testing
import Foundation
@testable import HTML

/// The tokenizer conformance harness (M10 step 1: the former stub and
/// "real" harness are merged into this one). Every case is compared against
/// html5lib in every initial state it lists; the harness fails on a failing
/// case the list does not hold AND on a listed case that now passes, so the
/// list only ever shrinks and can show a regression.
@Suite("Tokenizer conformance")
struct TokenizerConformanceTests {
    @Test func everyCaseIsListedOrPasses() throws {
        let expected = Harness.expectedFailures()
        var matched = 0
        var total = 0
        var unlistedFailures: [String] = []
        var newlyPassing: [String] = []
        for url in Self.testFiles {
            let cases = try Harness.parseTokenizerTest(url)
            for c in cases {
                total += 1
                let key = "tokenizer/\(url.lastPathComponent): \(c.description): tokenizer not implemented (M2)"
                let expectedTokens = expectedTokens(c)
                // A case passes when it matches in every initial state it
                // lists (the spec's requirement); an empty list means the
                // data state.
                let states: [String?] = c.initialStates?.isEmpty == false ? c.initialStates! : [nil]
                var allMatch = true
                for st in states {
                    if tokenizeToStrings(c.input, initialState: st) != expectedTokens {
                        allMatch = false
                        break
                    }
                }
                if allMatch {
                    matched += 1
                    if expected.contains(key) {
                        // A listed case that passes: the list is stale.
                        newlyPassing.append(key)
                    }
                } else if !expected.contains(key) {
                    unlistedFailures.append(key)
                }
            }
        }
        print("tokenizer: \(matched)/\(total) cases match html5lib, \(expected.count) listed")
        if ProcessInfo.processInfo.environment["DUMPFAILS"] != nil {
            // Dump every actually-failing key (listed or not) so the list can
            // be regenerated from the real results.
            for url in Self.testFiles {
                let cases = try Harness.parseTokenizerTest(url)
                for c in cases {
                    let expectedTokens = expectedTokens(c)
                    let states: [String?] = c.initialStates?.isEmpty == false ? c.initialStates! : [nil]
                    var allMatch = true
                    for st in states {
                        if tokenizeToStrings(c.input, initialState: st) != expectedTokens {
                            allMatch = false
                            break
                        }
                    }
                    if !allMatch {
                        print("FAILKEY: tokenizer/\(url.lastPathComponent): \(c.description): tokenizer not implemented (M2)")
                    }
                }
            }
        }
        #expect(unlistedFailures.isEmpty, Comment(rawValue: "unlisted tokenizer failures (add them to expected-failures.txt): " + unlistedFailures.prefix(5).joined(separator: "; ")))
        #expect(newlyPassing.isEmpty, Comment(rawValue: "listed tokenizer cases now passing (remove from expected-failures.txt): " + newlyPassing.prefix(5).joined(separator: "; ")))
    }

    @Test func harnessParsesEveryTokenizerFile() throws {
        var total = 0
        for url in Self.testFiles {
            let cases = try Harness.parseTokenizerTest(url)
            total += cases.count
            print("tokenizer/\(url.lastPathComponent): \(cases.count) cases")
        }
        #expect(total > 1000, "expected the vendored tokenizer suite to have many cases")
    }

    /// Tokenize and render each token the way the test data spells it.
    /// The input goes through newline normalization first, as the real
    /// parser's input stream does (§13.2.3.2): CR and CRLF become LF.
    private func tokenizeToStrings(_ input: String, initialState: String? = nil) -> [[String]] {
        let normalized = HTMLParser.normalizeNewlines(input)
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
                // when empty ({}), and a self-closing flag when true. The
                // attributes render sorted by name, matching the expected
                // side's rendering of the test data's attribute dict.
                let parts = attrs.sorted { $0.name < $1.name }.map { "\"\($0.name)\": \"\($0.value)\"" }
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

    static var testFiles: [URL] {
        let dir = Harness.conformanceRoot.appendingPathComponent("html5lib-tests/tokenizer")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasSuffix(".test") }
            .map { dir.appendingPathComponent($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}