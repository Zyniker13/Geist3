import Testing
import Foundation
@testable import HTML

@Suite("Tree construction conformance")
struct TreeConstructionRealConformanceTests {
    @Test func everyCaseIsListedOrPasses() throws {
        let expected = Harness.expectedFailures()
        var unlistedFailures: [String] = []
        var matched = 0
        var total = 0
        for url in Self.testFiles {
            let cases = try Harness.parseTreeConstruction(url)
            for (i, c) in cases.enumerated() {
                total += 1
                // Skip scripting cases for now (M4); fragment cases are
                // handled below.
                if c.scriptOn == true { continue }
                let actual: String
                if c.isFragment {
                    actual = renderFragment(c.data, context: c.fragmentContext ?? "div")
                } else {
                    actual = renderTree(c.data)
                }
                if actual == c.document {
                    matched += 1
                } else {
                    if ProcessInfo.processInfo.environment["DEBUGT"] == url.lastPathComponent {
                        print("DEBUGT case \(i+1): INPUT=\(c.data.prefix(70))")
                        print("DEBUGT EXPECTED=\(c.document.replacingOccurrences(of: "\n", with: " | ").prefix(240))")
                        print("DEBUGT ACTUAL=\(actual.replacingOccurrences(of: "\n", with: " | ").prefix(240))")
                    }
                    let key = "tree-construction/\(url.lastPathComponent): case \(i + 1): tree construction not implemented (M3)"
                    if !expected.contains(key) {
                        unlistedFailures.append(key)
                    }
                }
            }
        }
        print("tree-construction: \(matched) matched of \(total)")
        // Per-file breakdown.
        var perFile: [String: (Int, Int)] = [:]
        for url in Self.testFiles {
            let cases = try Harness.parseTreeConstruction(url)
            var m = 0, t = 0
            for c in cases {
                if c.scriptOn == true { continue }
                t += 1
                let actual: String
                if c.isFragment {
                    actual = renderFragment(c.data, context: c.fragmentContext ?? "div")
                } else {
                    actual = renderTree(c.data)
                }
                if actual == c.document { m += 1 }
            }
            perFile[url.lastPathComponent] = (m, t)
        }
        for (name, (m, t)) in perFile.sorted(by: { $0.value.1 > $1.value.1 }).prefix(14) {
            print("  \(name): \(m)/\(t)")
        }
        #expect(unlistedFailures.isEmpty, Comment(rawValue: "unlisted tree-construction failures: " + unlistedFailures.prefix(5).joined(separator: "; ")))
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
            lines.append("\(indent)<!DOCTYPE \(dt.name)>")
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
            // lists an element's attributes sorted by name.
            for a in el.attributes.sorted(by: { $0.name < $1.name }) {
                lines.append("\(indent)  \(a.name)=\"\(a.value)\"")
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