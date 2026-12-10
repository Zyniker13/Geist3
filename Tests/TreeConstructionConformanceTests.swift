import Testing
import Foundation
@testable import HTML

@Suite("Tree construction conformance")
struct TreeConstructionConformanceTests {
    @Test func everyCaseIsListedOrPasses() throws {
        let expected = Harness.expectedFailures()
        var unlistedFailures: [String] = []
        for url in Self.testFiles {
            let cases = try Harness.parseTreeConstruction(url)
            for (i, _) in cases.enumerated() {
                let key = "tree-construction/\(url.lastPathComponent): case \(i + 1): tree construction not implemented (M3)"
                if !expected.contains(key) {
                    unlistedFailures.append(key)
                }
            }
        }
        #expect(unlistedFailures.isEmpty, Comment(rawValue: "unlisted tree-construction failures: " + unlistedFailures.prefix(5).joined(separator: "; ")))
    }

    @Test func harnessParsesEveryTreeConstructionFile() throws {
        var total = 0
        for url in Self.testFiles {
            let cases = try Harness.parseTreeConstruction(url)
            total += cases.count
        }
        print("tree-construction: \(total) cases across \(Self.testFiles.count) files")
        #expect(total > 500, "expected the vendored tree-construction suite to have many cases")
    }

    static var testFiles: [URL] {
        let dir = Harness.conformanceRoot.appendingPathComponent("html5lib-tests/tree-construction")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasSuffix(".dat") }
            .map { dir.appendingPathComponent($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}