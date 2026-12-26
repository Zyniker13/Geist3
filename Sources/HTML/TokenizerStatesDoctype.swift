// The tokenizer's DOCTYPE states, part 1 (§13.2.5.10–§13.2.5.17), split from TokenizerStates.swift (M10 step 2). No behavior change.

import Foundation

extension Tokenizer {
    // MARK: - DOCTYPE state (§13.2.5.10)

    /// The DOCTYPE state, entered right after "<!DOCTYPE": the next
    /// character decides before-name, name, or the missing-whitespace
    /// path.
    mutating func stepDoctype(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            state = .beforeDoctypeName
        case ">":
            recordError("missing-doctype-name")
            emitDoctype(name: nil, publicIdentifier: nil, systemIdentifier: nil,
                        correct: false)
            state = .data
        default:
            // Missing whitespace before the name: a parse error, but it
            // does not affect the token's correctness.
            recordError("missing-whitespace-before-doctype-name")
            // The character was already consumed: start the name with it.
            state = .doctypeName
            var n = ""
            appendReplacingNUL(c, to: &n)
            doctypeName = n.lowercased()
        }
    }

    // MARK: - Before DOCTYPE name state (§13.2.5.11)

    mutating func stepBeforeDoctypeName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            return
        case ">":
            recordError("missing-doctype-name")
            emitDoctype(name: nil, publicIdentifier: nil, systemIdentifier: nil,
                        correct: false)
            state = .data
        case "\u{00}":
            recordError("unexpected-null-character")
            state = .doctypeName
            doctypeName = "\u{FFFD}"
        default:
            // The character was already consumed: start the name with it.
            state = .doctypeName
            var n = ""
            appendReplacingNUL(c, to: &n)
            doctypeName = n.lowercased()
        }
    }

    // MARK: - DOCTYPE name state (§13.2.5.12)

    mutating func stepDoctypeName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            state = .afterDoctypeName
        case ">":
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: doctypeCorrect)
            state = .data
        case "\u{00}":
            recordError("unexpected-null-character")
            var n = doctypeName ?? ""
            n.append("\u{FFFD}")
            doctypeName = n.lowercased()
        default:
            var n = doctypeName ?? ""
            appendReplacingNUL(c, to: &n)
            doctypeName = n.lowercased()
        }
    }

    mutating func stepAfterDoctypeName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            return
        case ">":
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: doctypeCorrect)
            state = .data
        default:
            if c == "\u{00}" {
                recordError("unexpected-null-character")
            }
            if c.lowercased() == "p" {
                if readKeyword("UBLIC") {
                    state = .afterDoctypePublicKeyword
                    return
                }
            }
            if c.lowercased() == "s" {
                if readKeyword("YSTEM") {
                    state = .afterDoctypeSystemKeyword
                    return
                }
            }
            // Unexpected character: invalid-character-sequence-after-
            // doctype-name parse error. The spec (§13.2.5.16) sets the
            // force-quirks flag and reconsumes in the bogus DOCTYPE state,
            // which ignores everything until the tag's ">".
            recordError("invalid-character-sequence-after-doctype-name")
            doctypeCorrect = false
            state = .bogusDoctype
            stream.reconsume()
        }
    }

    /// Read a keyword case-insensitively; returns whether it matched
    /// (consuming it when it did).
    mutating func readKeyword(_ keyword: String) -> Bool {
        for r in keyword {
            guard let c = stream.current, c.lowercased() == r.lowercased() else { return false }
            stream.consume()
        }
        return true
    }

    /// True when the stream's next `keyword.count` code points match
    /// `keyword` case-insensitively, without consuming anything.
    func peekKeyword(_ keyword: String) -> Bool {
        for (i, r) in keyword.enumerated() {
            guard let c = stream.peek(i), c.lowercased() == r.lowercased() else { return false }
        }
        return true
    }

    /// Consume `keyword` (case-insensitively) when the stream's next code
    /// points match it; returns whether they matched. Unlike `readKeyword`,
    /// a failed match consumes nothing, so the caller can fall through
    /// without losing the input.
    mutating func consumeKeywordIfMatching(_ keyword: String) -> Bool {
        guard peekKeyword(keyword) else { return false }
        for _ in keyword { stream.consume() }
        return true
    }

    // MARK: - After DOCTYPE public/system keyword states (§13.2.5.17, §13.2.5.20)

    /// The after DOCTYPE public keyword state (§13.2.5.17).
    mutating func stepAfterDoctypePublicKeyword(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            state = .beforeDoctypePublicIdentifier
        case "\"":
            recordError("missing-whitespace-after-doctype-public-keyword")
            doctypePublic = ""
            state = .doctypePublicIdentifierDoubleQuoted
        case "'":
            recordError("missing-whitespace-after-doctype-public-keyword")
            doctypePublic = ""
            state = .doctypePublicIdentifierSingleQuoted
        case ">":
            recordError("missing-doctype-public-identifier")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        default:
            // "Anything else": missing-quote-before-doctype-public-identifier
            // parse error; reconsume in the bogus DOCTYPE state (§13.2.5.57).
            // There is no NUL rule here — a NUL falls into this case.
            recordError("missing-quote-before-doctype-public-identifier")
            state = .bogusDoctype
            stream.reconsume()
        }
    }

    /// The after DOCTYPE system keyword state (§13.2.5.20).
    mutating func stepAfterDoctypeSystemKeyword(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            state = .beforeDoctypeSystemIdentifier
        case "\"":
            recordError("missing-whitespace-after-doctype-system-keyword")
            doctypeSystem = ""
            state = .doctypeSystemIdentifierDoubleQuoted
        case "'":
            recordError("missing-whitespace-after-doctype-system-keyword")
            doctypeSystem = ""
            state = .doctypeSystemIdentifierSingleQuoted
        case ">":
            recordError("missing-doctype-system-identifier")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        default:
            // "Anything else": missing-quote-before-doctype-system-identifier
            // parse error; reconsume in the bogus DOCTYPE state (§13.2.5.63).
            // There is no NUL rule here — a NUL falls into this case.
            recordError("missing-quote-before-doctype-system-identifier")
            state = .bogusDoctype
            stream.reconsume()
        }
    }

    // MARK: - Before DOCTYPE public identifier state (§13.2.5.14)

    mutating func stepBeforeDoctypePublicIdentifier(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            return
        case "\"":
            doctypePublic = ""
            state = .doctypePublicIdentifierDoubleQuoted
        case "'":
            doctypePublic = ""
            state = .doctypePublicIdentifierSingleQuoted
        case ">":
            recordError("missing-doctype-public-identifier")
            doctypeCorrect = false
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: doctypeCorrect)
            state = .data
        default:
            // "Anything else": missing-quote-before-doctype-public-identifier
            // parse error; set force-quirks and reconsume in the bogus DOCTYPE
            // state (§13.2.5.58), which ignores everything until the ">".
            recordError("missing-quote-before-doctype-public-identifier")
            doctypeCorrect = false
            state = .bogusDoctype
            stream.reconsume()
        }
    }

    // MARK: - DOCTYPE public identifier states (§13.2.5.15, §13.2.5.16)

    mutating func stepDoctypePublicIdentifierDoubleQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "\"":
            state = .afterDoctypePublicIdentifier
        case ">":
            recordError("abrupt-doctype-public-identifier")
            // Abrupt doctype public identifier: emit as incorrect.
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        default:
            var p = doctypePublic ?? ""
            appendReplacingNUL(c, to: &p)
            doctypePublic = p
        }
    }

    mutating func stepDoctypePublicIdentifierSingleQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "'":
            state = .afterDoctypePublicIdentifier
        case ">":
            recordError("abrupt-doctype-public-identifier")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        default:
            var p = doctypePublic ?? ""
            appendReplacingNUL(c, to: &p)
            doctypePublic = p
        }
    }

    // MARK: - After DOCTYPE public identifier state (§13.2.5.17)

    mutating func stepAfterDoctypePublicIdentifier(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            state = .betweenDoctypePublicAndSystemIdentifiers
        case "\"":
            recordError("missing-whitespace-between-doctype-public-and-system-identifiers")
            doctypeSystem = ""
            state = .doctypeSystemIdentifierDoubleQuoted
        case "'":
            recordError("missing-whitespace-between-doctype-public-and-system-identifiers")
            doctypeSystem = ""
            state = .doctypeSystemIdentifierSingleQuoted
        case ">":
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: doctypeCorrect)
            state = .data
        default:
            // "Anything else": missing-quote-before-doctype-system-identifier
            // parse error; set force-quirks and reconsume in the bogus DOCTYPE
            // state (§13.2.5.61), which ignores everything until the ">".
            if c == "\u{00}" {
                recordError("unexpected-null-character")
            }
            recordError("missing-quote-before-doctype-system-identifier")
            doctypeCorrect = false
            state = .bogusDoctype
            stream.reconsume()
        }
    }

}

// MARK: - Bogus DOCTYPE state (§13.2.5.68)

extension Tokenizer {
    /// The bogus DOCTYPE state (§13.2.5.68): everything is ignored until the
    /// tag's ">", at which point the current (incorrect) DOCTYPE token is
    /// emitted. A NUL is an unexpected-null-character parse error and is
    /// ignored; EOF emits the token.
    mutating func stepBogusDoctype(_ c: Character) {
        stream.consume()
        switch c {
        case ">":
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        case "\u{00}":
            recordError("unexpected-null-character")
        default:
            // Anything else (including EOF's nil handled by the caller):
            // ignore the character.
            break
        }
    }
}
