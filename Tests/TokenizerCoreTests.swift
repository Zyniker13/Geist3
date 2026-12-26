import Testing
import Foundation
@testable import HTML

@Suite("Tokenizer core")
struct TokenizerCoreTests {
    @Test func dataStateText() {
        var t = Tokenizer("hello")
        #expect(t.tokenize() == [.character("hello")])
    }

    @Test func simpleStartTag() {
        var t = Tokenizer("<p>")
        #expect(t.tokenize() == [.startTag(name: "p", attributes: [], selfClosing: false)])
    }

    @Test func startTagWithAttributes() {
        var t = Tokenizer("<a href=\"x\" title='y'>")
        let tokens = t.tokenize()
        #expect(tokens.count == 1)
        if case let .startTag(name, attrs, _) = tokens[0] {
            #expect(name == "a")
            #expect(attrs.count == 2)
            #expect(attrs[0].name == "href" && attrs[0].value == "x")
            #expect(attrs[1].name == "title" && attrs[1].value == "y")
        } else {
            Issue.record("expected a start tag")
        }
    }

    @Test func endTag() {
        var t = Tokenizer("</p>")
        #expect(t.tokenize() == [.endTag(name: "p")])
    }

    @Test func comment() {
        var t = Tokenizer("<!-- hi -->")
        #expect(t.tokenize() == [.comment(" hi ")])
    }

    @Test func doctype() {
        var t = Tokenizer("<!DOCTYPE html>")
        #expect(t.tokenize() == [.doctype(name: "html", publicIdentifier: nil,
                                           systemIdentifier: nil, correct: true)])
    }

    @Test func processingInstruction() {
        // "<?php echo ?>" has a valid target "php", so it is a processing
        // instruction token with target "php" and data "echo " (§13.2.5.74):
        // the whitespace that ends the target is consumed, and the data runs
        // to the "?".
        var t = Tokenizer("<?php echo ?>")
        let tokens = t.tokenize()
        #expect(tokens == [.processingInstruction(target: "php", data: "echo ")])
    }

    @Test func bogusCommentFromInvalidPI() {
        // "<?\t" has an invalid target (a tab), so it becomes a bogus
        // comment whose data is "?\t" (§13.2.5.73).
        var t = Tokenizer("<?\t")
        let tokens = t.tokenize()
        #expect(tokens == [.comment("?\t")])
    }

    @Test func lessThanFollowedBySpaceIsText() {
        // Per the spec, "<" followed by a non-letter emits "<" as its own
        // character token; adjacent character tokens merge into one, so
        // "a < b" is a single character token.
        var t = Tokenizer("a < b")
        #expect(t.tokenize() == [.character("a < b")])
    }

    @Test func emptyStartTagIsText() {
        // "<>" emits "<>" as one character token (the spec's data state
        // after an invalid tag open).
        var t = Tokenizer("<>")
        #expect(t.tokenize() == [.character("<>")])
    }
}