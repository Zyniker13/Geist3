import Testing
import Foundation
@testable import HTML

/// The tree construction conformance harness (M10 step 1: the former stub
/// and "real" harness are merged into this one). Every case is parsed and
/// rendered in the test's pipe-indented format; the harness fails on a
/// failing case the list does not hold AND on a listed case that now passes,
/// so the list only ever shrinks and can show a regression.
@Suite("Tree construction conformance")
struct TreeConstructionConformanceTests {
    @Test func everyCaseIsListedOrPasses() throws {
        let expected = Harness.expectedFailures()
        var unlistedFailures: [String] = []
        var newlyPassing: [String] = []
        var matched = 0
        var total = 0
        for url in Self.testFiles {
            let cases = try Harness.parseTreeConstruction(url)
            for (i, c) in cases.enumerated() {
                total += 1
                // Skip scripting cases for now (M4); fragment cases are
                // handled below.
                if c.scriptOn == true { continue }
                let key = "tree-construction/\(url.lastPathComponent): case \(i + 1): tree construction not implemented (M3)"
                let actual: String
                if c.isFragment {
                    actual = renderFragment(c.data, context: c.fragmentContext ?? "div")
                } else {
                    actual = renderTree(c.data)
                }
                if actual == c.document {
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
        print("tree-construction: \(matched) matched of \(total), \(expected.count) listed")
        if ProcessInfo.processInfo.environment["DUMPFAILS"] != nil {
            // Dump every actually-failing key (listed or not) so the list can
            // be regenerated from the real results.
            for url in Self.testFiles {
                let cases = try Harness.parseTreeConstruction(url)
                for (i, c) in cases.enumerated() {
                    if c.scriptOn == true { continue }
                    let actual: String
                    if c.isFragment {
                        actual = renderFragment(c.data, context: c.fragmentContext ?? "div")
                    } else {
                        actual = renderTree(c.data)
                    }
                    if actual != c.document {
                        print("FAILKEY: tree-construction/\(url.lastPathComponent): case \(i + 1): tree construction not implemented (M3)")
                    }
                }
            }
        }
        #expect(unlistedFailures.isEmpty, Comment(rawValue: "unlisted tree-construction failures: " + unlistedFailures.prefix(5).joined(separator: "; ")))
        #expect(newlyPassing.isEmpty, Comment(rawValue: "listed tree-construction cases now passing (remove from expected-failures.txt): " + newlyPassing.prefix(5).joined(separator: "; ")))
    }

    @Test func harnessParsesEveryTreeConstructionFile() throws {
        var total = 0
        for url in Self.testFiles {
            let cases = try Harness.parseTreeConstruction(url)
            total += cases.count
            print("tree-construction/\(url.lastPathComponent): \(cases.count) cases")
        }
        #expect(total > 500, "expected the vendored tree-construction suite to have many cases")
    }

    /// Render the parsed tree in the test's pipe-indented format.
    private func renderTree(_ data: String) -> String {
        let doc = HTMLParser.parse(data)
        var lines: [String] = []
        renderNode(.document(doc), depth: 0, into: &lines)
        return lines.joined(separator: "\n")
    }

    /// Render a parsed fragment's children in the test's pipe-indented format
    /// (§13.4). The fragment's children render at depth 0.
    private func renderFragment(_ data: String, context: String) -> String {
        // The fragment context can be "<namespace> <local name>" (e.g. "svg
        // path", "math ms") for foreign contexts, or just the local name for
        // HTML contexts.
        let contextElement: Element
        let parts = context.split(separator: " ", omittingEmptySubsequences: true)
        if parts.count == 2 {
            let ns: Namespace
            switch parts[0] {
            case "svg": ns = .svg
            case "math": ns = .mathML
            default: ns = .html
            }
            contextElement = Element(namespace: ns, localName: String(parts[1]))
        } else {
            contextElement = Element(namespace: .html, localName: context)
        }
        let nodes = HTMLParser.parseFragment(data, context: contextElement)
        var lines: [String] = []
        for node in nodes {
            renderNode(node, depth: 0, into: &lines)
        }
        return lines.joined(separator: "\n")
    }

    private func renderNode(_ node: Node, depth: Int, into lines: inout [String]) {
        // The test format prefixes every line with "| " and indents each
        // level by two more spaces: "| <html>", "|   <head>", "|     <p>".
        let indent = "|" + String(repeating: " ", count: 1 + 2 * depth)
        switch node {
        case .document(let doc):
            for child in doc.children { renderNode(child, depth: 0, into: &lines) }
        case .documentType(let dt):
            // The html5lib tree format prints the doctype's identifiers: when
            // the doctype has any identifier (public or system present, even
            // as an empty string), both are printed with "" for the missing
            // one; when it has none, only the name is printed.
            var dtLine = "\(indent)<!DOCTYPE \(dt.name)"
            if dt.publicID != nil || dt.systemID != nil {
                dtLine += " \"\(dt.publicID ?? "")\""
                dtLine += " \"\(dt.systemID ?? "")\""
            }
            dtLine += ">"
            lines.append(dtLine)
        case .element(let el):
            // A non-HTML-namespace element renders as "<namespace>
            // <localName>", e.g. "<svg svg>", "<svg g>", "<math mn>"
            // (§13.2.6.5's foreign content; the html5lib tree format).
            let nsPrefix: String
            switch el.namespace {
            case .html: nsPrefix = ""
            case .svg: nsPrefix = "svg "
            case .mathML: nsPrefix = "math "
            case .xlink: nsPrefix = "xlink "
            case .xml: nsPrefix = "xml "
            case .other(let s): nsPrefix = s + " "
            }
            lines.append("\(indent)<\(nsPrefix)\(el.localName)>")
            // Each attribute renders on its own line, indented one level
            // deeper than the element. The html5lib tree-construction format
            // lists an element's attributes sorted by name. A namespaced
            // attribute (xlink, xml) renders as "prefix localName" (e.g.
            // "xlink href"); an HTML-namespace attribute renders as its name.
            for a in el.attributes.sorted(by: { $0.name < $1.name }) {
                let displayName: String
                switch a.namespace {
                case .xlink: displayName = "xlink \(a.name)"
                case .xml: displayName = "xml \(a.name)"
                case .html: displayName = a.name
                default: displayName = a.name
                }
                lines.append("\(indent)  \(displayName)=\"\(a.value)\"")
            }
            // A template's children live in its content fragment.
            if let content = el.content {
                renderNode(.documentFragment(content), depth: depth + 1, into: &lines)
            }
            for child in el.children { renderNode(child, depth: depth + 1, into: &lines) }
        case .text(let t):
            lines.append("\(indent)\"\(t.data)\"")
        case .comment(let c):
            // html5lib renders a comment as "<!-- " + data + " -->".
            lines.append("\(indent)<!-- \(c.data) -->")
        case .documentFragment(let fragment):
            lines.append("\(indent)content")
            for child in fragment.children { renderNode(child, depth: depth + 1, into: &lines) }
        }
    }

    static var testFiles: [URL] {
        let dir = Harness.conformanceRoot.appendingPathComponent("html5lib-tests/tree-construction")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasSuffix(".dat") }
            .map { dir.appendingPathComponent($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}