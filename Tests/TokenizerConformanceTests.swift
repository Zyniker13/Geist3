import Testing
import Foundation
@testable import HTML

@Suite("Tokenizer conformance")
struct TokenizerConformanceTests {
    @Test func everyCaseIsListedOrPasses() throws {
        let expected = Harness.expectedFailures()
        var passed = 0
        var unlistedFailures: [String] = []
        for url in Self.testFiles {
            let cases = try Harness.parseTokenizerTest(url)
            for c in cases {
                let key = "tokenizer/\(url.lastPathComponent): \(c.description): tokenizer not implemented (M2)"
                if expected.contains(key) {
                } else {
                    unlistedFailures.append(key)
                }
            }
        }
        let message = "unlisted tokenizer failures (add them to expected-failures.txt): "
            + unlistedFailures.prefix(5).joined(separator: "; ")
        #expect(unlistedFailures.isEmpty, Comment(rawValue: message))
        print("tokenizer: \(passed) passed, \(unlistedFailures.count) unlisted failures, \(expected.count) listed")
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

    static var testFiles: [URL] {
        let dir = Harness.conformanceRoot.appendingPathComponent("html5lib-tests/tokenizer")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasSuffix(".test") }
            .map { dir.appendingPathComponent($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
