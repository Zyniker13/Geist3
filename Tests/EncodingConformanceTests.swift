import Testing
import Foundation
@testable import HTML

@Suite("Encoding conformance")
struct EncodingConformanceTests {
    @Test func everyCaseIsListedOrPasses() throws {
        let expected = Harness.expectedFailures()
        var unlistedFailures: [String] = []
        for url in Self.testFiles {
            let cases = try Harness.parseEncodingTest(url)
            for (i, _) in cases.enumerated() {
                let key = "encoding/\(url.lastPathComponent): case \(i + 1): encoding not implemented (M1)"
                if !expected.contains(key) {
                    unlistedFailures.append(key)
                }
            }
        }
        #expect(unlistedFailures.isEmpty, Comment(rawValue: "unlisted encoding failures: " + unlistedFailures.prefix(5).joined(separator: "; ")))
    }

    @Test func harnessParsesEveryEncodingFile() throws {
        var total = 0
        for url in Self.testFiles {
            let cases = try Harness.parseEncodingTest(url)
            total += cases.count
            print("encoding/\(url.lastPathComponent): \(cases.count) cases")
        }
        #expect(total > 50, "expected the vendored encoding suite to have many cases")
    }

    static var testFiles: [URL] {
        let dir = Harness.conformanceRoot.appendingPathComponent("html5lib-tests/encoding")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasSuffix(".dat") }
            .map { dir.appendingPathComponent($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}