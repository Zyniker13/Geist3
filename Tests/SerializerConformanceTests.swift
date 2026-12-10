import Testing
import Foundation
@testable import HTML

@Suite("Serializer conformance")
struct SerializerConformanceTests {
    @Test func everyCaseIsListedOrPasses() throws {
        let expected = Harness.expectedFailures()
        var unlistedFailures: [String] = []
        for url in Self.testFiles {
            let cases = try Harness.parseSerializerTest(url)
            for c in cases {
                let key = "serializer/\(url.lastPathComponent): \(c.description): serializer not implemented (M5)"
                if !expected.contains(key) {
                    unlistedFailures.append(key)
                }
            }
        }
        #expect(unlistedFailures.isEmpty, Comment(rawValue: "unlisted serializer failures: " + unlistedFailures.prefix(5).joined(separator: "; ")))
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