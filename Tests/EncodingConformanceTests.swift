import Testing
import Foundation
@testable import HTML

@Suite("Encoding conformance")
struct EncodingConformanceTests {
    @Test func everyCaseIsListedOrPasses() throws {
        let expected = Harness.expectedFailures()
        var unlistedFailures: [String] = []
        var newlyPassing: [String] = []
        for url in Self.testFiles {
            let cases = try Harness.parseEncodingTest(url)
            for (i, c) in cases.enumerated() {
                let key = "encoding/\(url.lastPathComponent): case \(i + 1): encoding not implemented (M1)"
                let ok = resolves(c, expectedDefault: "Windows-1252")
                if ok {
                    if expected.contains(key) { newlyPassing.append(key) }
                } else if !expected.contains(key) {
                    unlistedFailures.append(key)
                }
            }
        }
        #expect(unlistedFailures.isEmpty, Comment(rawValue: "unlisted encoding failures: " + unlistedFailures.prefix(5).joined(separator: "; ")))
        if ProcessInfo.processInfo.environment["DUMPFAILS"] != nil {
            // Dump every actually-failing key (listed or not) so the list can
            // be regenerated from the real results.
            for url in Self.testFiles {
                let cases = try Harness.parseEncodingTest(url)
                for (i, c) in cases.enumerated() {
                    if !resolves(c, expectedDefault: "Windows-1252") {
                        print("FAILKEY: encoding/\(url.lastPathComponent): case \(i + 1): encoding not implemented (M1)")
                    }
                }
            }
        }
        #expect(newlyPassing.isEmpty, Comment(rawValue: "listed encoding cases now passing (remove from expected-failures.txt): " + newlyPassing.prefix(5).joined(separator: "; ")))
    }

    /// Whether the sniffer resolves this case to the expected encoding.
    /// A case with no BOM, meta, or pragma resolves to the parser's
    /// default (Windows-1252 in these tests).
    private func resolves(_ c: Harness.EncodingCase, expectedDefault: String) -> Bool {
        // An empty encoding label means the case expects the parser's
        // default (the .dat format leaves the label empty when the expected
        // encoding is the default).
        let expectedName = c.encoding.isEmpty ? expectedDefault : c.encoding
        let expected = EncodingSniffer.getEncoding(from: expectedName.lowercased())
        guard let expected = expected else { return false }
        if let sniffed = EncodingSniffer.sniff(c.data).encoding {
            let got = EncodingSniffer.getEncoding(from: sniffed.lowercased())
            return got == expected
        }
        // Nothing sniffed: the default must be the expected encoding.
        return EncodingSniffer.getEncoding(from: expectedDefault.lowercased()) == expected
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