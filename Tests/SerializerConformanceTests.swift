import Testing
import Foundation
@testable import HTML

@Suite("Serializer conformance")
struct SerializerConformanceTests {
    @Test func everyCaseIsListedOrPasses() throws {
        let expected = Harness.expectedFailures()
        var unlistedFailures: [String] = []
        var newlyPassing: [String] = []
        var matched = 0
        var total = 0
        for url in Self.testFiles {
            let cases = try Harness.parseSerializerTest(url)
            for c in cases {
                total += 1
                let tokens = Self.convert(c.input)
                let options = Self.options(from: c)
                let serializer = Serializer(options: options)
                let actual = serializer.serialize(tokens)
                // The expected is a list of pieces that concatenate to the
                // full output (the html5lib format splits long outputs).
                let expectedString = c.expected.joined()
                let key = "serializer/\(url.lastPathComponent): \(c.description): serializer mismatch (M5)"
                if actual == expectedString {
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
        print("serializer: \(matched) matched of \(total), \(expected.count) listed")
        if ProcessInfo.processInfo.environment["DUMPFAILS"] != nil {
            // Dump every actually-failing key (listed or not) so the list can
            // be regenerated from the real results.
            for url in Self.testFiles {
                let cases = try Harness.parseSerializerTest(url)
                for c in cases {
                    let tokens = Self.convert(c.input)
                    let options = Self.options(from: c)
                    let serializer = Serializer(options: options)
                    let actual = serializer.serialize(tokens)
                    let expectedString = c.expected.joined()
                    if actual != expectedString {
                        print("FAILKEY: serializer/\(url.lastPathComponent): \(c.description): serializer mismatch (M5)")
                    }
                }
            }
        }
        #expect(unlistedFailures.isEmpty, Comment(rawValue: "unlisted serializer failures: " + unlistedFailures.prefix(5).joined(separator: "; ")))
        #expect(newlyPassing.isEmpty, Comment(rawValue: "listed serializer cases now passing (remove from expected-failures.txt): " + newlyPassing.prefix(5).joined(separator: "; ")))
    }

    /// Convert an html5lib serializer test's token input into SerializerToken
    /// values.
    static func convert(_ input: [[Any?]]) -> [SerializerToken] {
        var tokens: [SerializerToken] = []
        for tok in input {
            guard let kind = tok.first as? String else { continue }
            switch kind {
            case "StartTag":
                // ["StartTag", namespace, name, attrs?]
                let name = tok.count > 2 ? (tok[2] as? String ?? "") : ""
                var attrs: [SerializerAttribute] = []
                if tok.count > 3, let attrList = tok[3] as? [[String: Any]] {
                    for a in attrList {
                        let n = a["name"] as? String ?? ""
                        let v = a["value"] as? String ?? ""
                        attrs.append(SerializerAttribute(name: n, value: v))
                    }
                }
                tokens.append(.startTag(name: name, attributes: attrs))
            case "EndTag":
                let name = tok.count > 2 ? (tok[2] as? String ?? "") : ""
                tokens.append(.endTag(name: name))
            case "EmptyTag":
                // ["EmptyTag", name, attrs?]
                let name = tok.count > 1 ? (tok[1] as? String ?? "") : ""
                var attrs: [SerializerAttribute] = []
                if tok.count > 2, let attrList = tok[2] as? [[String: Any]] {
                    for a in attrList {
                        let n = a["name"] as? String ?? ""
                        let v = a["value"] as? String ?? ""
                        attrs.append(SerializerAttribute(name: n, value: v))
                    }
                }
                tokens.append(.emptyTag(name: name, attributes: attrs))
            case "Characters":
                let text = tok.count > 1 ? (tok[1] as? String ?? "") : ""
                tokens.append(.characters(text))
            case "Comment":
                let data = tok.count > 1 ? (tok[1] as? String ?? "") : ""
                tokens.append(.comment(data))
            case "Doctype":
                // ["Doctype", name, publicId, systemId]
                let name = tok.count > 1 ? tok[1] as? String : nil
                let pub = tok.count > 2 ? tok[2] as? String : nil
                let sys = tok.count > 3 ? tok[3] as? String : nil
                tokens.append(.doctype(name: name, publicIdentifier: pub, systemIdentifier: sys))
            default:
                break
            }
        }
        return tokens
    }

    /// Build SerializerOptions from a test case's "options" dictionary.
    static func options(from c: Harness.SerializerCase) -> SerializerOptions {
        var opts = SerializerOptions.default
        guard let dict = c.optionsRaw as? [String: Any] else {
            return opts
        }
        if let qc = dict["quote_char"] as? String, let ch = qc.first {
            opts.quoteChar = ch
        }
        if let qav = dict["quote_attr_values"] as? Bool {
            opts.quoteAttrValues = qav
        }
        if let uts = dict["use_trailing_solidus"] as? Bool {
            opts.useTrailingSolidus = uts
        }
        if let mba = dict["minimize_boolean_attributes"] as? Bool {
            opts.minimizeBooleanAttributes = mba
        }
        if let elta = dict["escape_lt_in_attrs"] as? Bool {
            opts.escapeLtInAttrs = elta
        }
        if let erc = dict["escape_rcdata"] as? Bool {
            opts.escapeRcdata = erc
        }
        if let sw = dict["strip_whitespace"] as? Bool {
            opts.stripWhitespace = sw
        }
        if let imc = dict["inject_meta_charset"] as? Bool {
            opts.injectMetaCharset = imc
        }
        if let enc = dict["encoding"] as? String {
            opts.encoding = enc
        }
        return opts
    }

    @Test func harnessParsesEverySerializerFile() throws {
        var total = 0
        for url in Self.testFiles {
            let cases = try Harness.parseSerializerTest(url)
            total += cases.count
            print("serializer/\(url.lastPathComponent): \(cases.count) cases")
        }
        #expect(total > 100, "expected the vendored serializer suite to have many cases")
    }

    static var testFiles: [URL] {
        let dir = Harness.conformanceRoot.appendingPathComponent("html5lib-tests/serializer")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasSuffix(".test") }
            .map { dir.appendingPathComponent($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
