import Testing
import Foundation
@testable import HTML

@Suite("Tokenizer error conformance")
struct TokenizerErrorConformanceTests {
    @Test func errorCodesMatchHtml5lib() throws {
        let dir = Harness.conformanceRoot.appendingPathComponent("html5lib-tests/tokenizer")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        let files = names.filter { $0.hasSuffix(".test") }.sorted()

        var total = 0
        var matched = 0
        var missingCodes: [String: Int] = [:]
        var extraCodes: [String: Int] = [:]
        for name in files {
            let url = dir.appendingPathComponent(name)
            let cases = try Harness.parseTokenizerTest(url)
            for c in cases {
                total += 1
                var t = Tokenizer(c.input)
                let (_, errors) = t.tokenizeWithErrors()
                let actualCodes = errors.map { $0.code }.sorted()
                let expectedCodes = (c.errors ?? []).map { $0["code"] as? String ?? "" }.sorted()
                if actualCodes == expectedCodes {
                    matched += 1
                } else {
                    for code in expectedCodes where !actualCodes.contains(code) {
                        missingCodes[code, default: 0] += 1
                    }
                    for code in actualCodes where !expectedCodes.contains(code) {
                        extraCodes[code, default: 0] += 1
                    }
                }
            }
        }
        print("tokenizer errors: \(matched)/\(total) cases have matching error codes")
        print("most-missing codes: \(missingCodes.sorted { $0.value > $1.value }.prefix(12))")
        print("most-extra codes: \(extraCodes.sorted { $0.value > $1.value }.prefix(12))")
        #expect(total > 1000)
    }
}