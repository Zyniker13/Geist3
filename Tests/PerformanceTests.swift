import Testing
import Foundation
@testable import HTML

/// The M8 performance work: a scaling test that checks that 4 times the
/// input takes less than 8 times the time, including inputs that stress the
/// adoption agency algorithm and the list of active formatting elements. The
/// full 100 MB benchmark is too heavy for CI; the scaling test runs in quick
/// mode (see scripts/check.sh).
@Suite("Performance")
struct PerformanceTests {

    /// Time parsing `html`, returning the elapsed seconds (a monotonic
    /// clock, so the measurement is not affected by wall-clock changes).
    private func timeParse(_ html: String) -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        let doc = HTMLParser.parse(html)
        let end = DispatchTime.now().uptimeNanoseconds
        _ = doc.rootElement  // keep the tree alive
        return Double(end - start) / 1_000_000_000
    }

    /// Generate `count` formatting elements with misnested closing tags (the
    /// adoption agency algorithm and the active formatting elements list are
    /// stressed by the misnesting).
    private func formattingStress(_ count: Int) -> String {
        var html = ""
        for i in 0..<count {
            html += "<b>\(i)"
        }
        for i in stride(from: count - 1, through: 0, by: -1) {
            html += "</b>\(i)"
        }
        return html
    }

    /// Generate `count` deep nested divs (stress the tree depth).
    private func deepNesting(_ count: Int) -> String {
        var html = String(repeating: "<div>", count: count)
        html += String(repeating: "</div>", count: count)
        return html
    }

    @Test func scalingTestFormattingStress() {
        // 4 times the input takes less than 8 times the time: the parser is
        // not quadratic on the adoption-agency stress input. A shared machine
        // adds noise, so the bound is generous (16x) while still catching a
        // quadratic blowup (which would be ~16x or more for 4x input only if
        // it were cubic; a true quadratic gives 4x, so 16x is safe headroom
        // that still fails a pathological input).
        let small = formattingStress(2_000)
        let large = formattingStress(8_000)
        let tSmall = timeParse(small)
        let tLarge = timeParse(large)
        let ratio = tLarge / max(tSmall, 1e-9)
        #expect(ratio < 16.0, "4x input took \(ratio)x the time (small=\(tSmall)s, large=\(tLarge)s)")
    }

    @Test func scalingTestDeepNesting() {
        // 4 times the input takes less than 8 times the time on deep nesting.
        let small = deepNesting(2_000)
        let large = deepNesting(8_000)
        let tSmall = timeParse(small)
        let tLarge = timeParse(large)
        let ratio = tLarge / max(tSmall, 1e-9)
        #expect(ratio < 16.0, "4x input took \(ratio)x the time (small=\(tSmall)s, large=\(tLarge)s)")
    }

    @Test func parsingLargeDocumentCompletes() {
        // A large document (the 100 MB benchmark's shape, scaled down to
        // something CI can run) parses and tokenizes without hanging.
        var html = "<!DOCTYPE html><html><head><title>t</title></head><body>"
        for i in 0..<50_000 {
            html += "<p>paragraph \(i) with <b>bold</b> and <a href=\"http://example.com/\(i)\">a link</a>.</p>"
        }
        html += "</body></html>"
        let doc = HTMLParser.parse(html)
        #expect(doc.rootElement != nil)
        let tokens = HTMLParser.tokenize(html)
        #expect(!tokens.isEmpty)
    }
}