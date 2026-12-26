// The tokenizer's bogus comment and comment states (§13.2.5.78), split from TokenizerStates.swift (M10 step 2). No behavior change.

import Foundation

extension Tokenizer {
    // MARK: - Bogus comment state (§13.2.5.78's bogus comment)

    mutating func stepBogusComment(_ c: Character) {
        stream.consume()
        if c == ">" {
            emitComment(currentComment)
            state = .data
            return
        }
        var cc = currentComment
        appendReplacingNUL(c, to: &cc)
        currentComment = cc
    }

    // MARK: - Comment states (§13.2.5.12's comment, §13.2.5.78's friends)

    /// The comment states, dispatched from the tokenizer's step function.
    /// Comment start, comment start dash, comment, comment end, and
    /// comment end dash share one entry point that reads the current
    /// state (§13.2.5.48–§13.2.5.51).
    mutating func stepComment(_ c: Character) {
        stream.consume()
        switch state {
        case .commentStart:
            // §13.2.5.48 comment start state.
            if c == "-" {
                state = .commentStartDash
            } else if c == ">" {
                recordError("abrupt-closing-of-empty-comment")
                // Abrupt closing of an empty comment: parse error.
                emitComment("")
                state = .data
            } else {
                var cc = currentComment
                appendReplacingNUL(c, to: &cc)
                currentComment = cc
                state = .comment
            }
        case .commentStartDash:
            // §13.2.5.49 comment start dash state.
            if c == "-" {
                state = .commentEnd
            } else if c == ">" {
                recordError("abrupt-closing-of-empty-comment")
                emitComment("")
                state = .data
            } else {
                // Append a dash and the current character, then continue
                // in the comment state (the dash is data here).
                var cc = currentComment
                cc.append("-")
                appendReplacingNUL(c, to: &cc)
                currentComment = cc
                state = .comment
            }
        case .comment:
            // §13.2.5.50 comment state.
            if c == "-" {
                state = .commentEndDash
            } else {
                var cc = currentComment
                appendReplacingNUL(c, to: &cc)
                currentComment = cc
            }
        case .commentEnd:
            // §13.2.5.51 comment end state.
            if c == ">" {
                emitComment(currentComment)
                state = .data
            } else if c == "!" {
                state = .commentEndBang
            } else if c == "-" {
                // §13.2.5.51: append a dash to the comment's data and stay
                // in the comment end state (no state switch); another dash
                // may follow.
                currentComment.append("-")
            } else {
                // "Anything else": append two dashes and the current
                // character, then continue in the comment state.
                var cc = currentComment
                cc.append("-")
                cc.append("-")
                appendReplacingNUL(c, to: &cc)
                currentComment = cc
                state = .comment
            }
        case .commentEndBang:
            // §13.2.5.52 comment end bang state.
            if c == "-" {
                var cc = currentComment
                cc.append("--!")
                currentComment = cc
                state = .commentEndDash
            } else if c == ">" {
                // Incorrectly closed comment: emit it.
                emitComment(currentComment)
                state = .data
            } else {
                var cc = currentComment
                cc.append("--!")
                appendReplacingNUL(c, to: &cc)
                currentComment = cc
                state = .comment
            }
        case .commentEndDash:
            // §13.2.5.50's comment end dash state: a second dash switches
            // to comment end state; anything else (including ">") appends
            // a dash and the current character, then continues in the
            // comment state.
            if c == "-" {
                state = .commentEnd
            } else {
                var cc = currentComment
                cc.append("-")
                appendReplacingNUL(c, to: &cc)
                currentComment = cc
                state = .comment
            }
        default:
            break
        }
    }
}
