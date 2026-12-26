// The tokenizer's DOCTYPE states, part 2 (§13.2.5.18–§13.2.5.22), split from TokenizerStates.swift (M10 step 2). No behavior change.

import Foundation

extension Tokenizer {
    // MARK: - Between DOCTYPE public and system identifiers (§13.2.5.18)

    mutating func stepBetweenDoctypePublicAndSystemIdentifiers(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            return
        case ">":
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: doctypeCorrect)
            state = .data
        case "\"":
            doctypeSystem = ""
            state = .doctypeSystemIdentifierDoubleQuoted
        case "'":
            doctypeSystem = ""
            state = .doctypeSystemIdentifierSingleQuoted
        default:
            // "Anything else": missing-quote-before-doctype-system-identifier
            // parse error; set force-quirks and reconsume in the bogus DOCTYPE
            // state (§13.2.5.62), which ignores everything until the ">".
            recordError("missing-quote-before-doctype-system-identifier")
            doctypeCorrect = false
            state = .bogusDoctype
            stream.reconsume()
        }
    }

    // MARK: - Before DOCTYPE system identifier state (§13.2.5.19)

    mutating func stepBeforeDoctypeSystemIdentifier(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            return
        case "\"":
            doctypeSystem = ""
            state = .doctypeSystemIdentifierDoubleQuoted
        case "'":
            doctypeSystem = ""
            state = .doctypeSystemIdentifierSingleQuoted
        case ">":
            recordError("missing-doctype-system-identifier")
            doctypeCorrect = false
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: doctypeCorrect)
            state = .data
        default:
            // "Anything else": missing-quote-before-doctype-system-identifier
            // parse error; set force-quirks and reconsume in the bogus DOCTYPE
            // state (§13.2.5.64), which ignores everything until the ">".
            recordError("missing-quote-before-doctype-system-identifier")
            doctypeCorrect = false
            state = .bogusDoctype
            stream.reconsume()
        }
    }

    // MARK: - DOCTYPE system identifier states (§13.2.5.20, §13.2.5.21)

    mutating func stepDoctypeSystemIdentifierDoubleQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "\"":
            state = .afterDoctypeSystemIdentifier
        case ">":
            recordError("abrupt-doctype-system-identifier")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        default:
            var s = doctypeSystem ?? ""
            appendReplacingNUL(c, to: &s)
            doctypeSystem = s
        }
    }

    mutating func stepDoctypeSystemIdentifierSingleQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "'":
            state = .afterDoctypeSystemIdentifier
        case ">":
            recordError("abrupt-doctype-system-identifier")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        default:
            var s = doctypeSystem ?? ""
            appendReplacingNUL(c, to: &s)
            doctypeSystem = s
        }
    }

    // MARK: - After DOCTYPE system identifier state (§13.2.5.22)

    mutating func stepAfterDoctypeSystemIdentifier(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            return
        case ">":
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: doctypeCorrect)
            state = .data
        default:
            recordError("unexpected-character-after-doctype-system-identifier")
            while let c = stream.current, c != ">" { stream.consume() }
            if stream.current == ">" { stream.consume() }
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: doctypeCorrect)
            state = .data
        }
    }

    /// The character reference in data state (§13.2.5.6): the "&" was
    /// already consumed by the data state, so this looks at the character
    /// after it. A "#" starts a numeric reference; otherwise a named
    /// reference is matched, longest first.
    mutating func stepCharacterReferenceInData(_ c: Character) {
        // Do NOT consume: the data state already consumed the "&", and
        // `c` is the character after it. The numeric and named paths read
        // from the stream directly.
        if c == "#" {
            stream.consume()  // consume the "#"
            stepNumericReference()
            return
        }
        // Named reference: try the longest match in the table.
        if let (entry, consumed) = matchNamedReference() {
            if !namedReferenceHadSemicolon {
                recordError("missing-semicolon-after-character-reference")
            }
            currentText.append(contentsOf: entry.characters)
            stream.advance(by: consumed)
            state = .data
            return
        }
        // No match: emit "&" and reconsume `c` in data state.
        currentText.append("&")
        state = .data
        stepData(c)
    }

    /// Try to match a named character reference at the current position.
    /// Returns the entry and the number of code points consumed (the name
    /// plus an optional ";"), or nil. The longest match wins; when several
    /// lengths match, the one with the semicolon is preferred, and the
    /// legacy semicolon-less forms are tried without one.
    mutating func matchNamedReference() -> (NamedCharacterReferences.EntityEntry, Int)? {
        let table = NamedCharacterReferences.table
        // Collect the identifier characters following the "&" (already
        // consumed): alphanumeric characters.
        var name = ""
        var i = 0
        while let c = stream.peek(i), c.isASCII, (c.isLetter || c.isNumber) {
            name.append(c)
            i += 1
        }
        if name.isEmpty { return nil }
        // Record the name and its length for the attribute rule. The
        // longest match wins: try the full run, then progressively shorter
        // prefixes, each with an optional semicolon.
        var prefix = name
        while !prefix.isEmpty {
            namedReferenceName = prefix
            namedReferenceNameLength = prefix.count
            // Try with the semicolon first (only when the input actually
            // has one right after this prefix), then without (the legacy
            // rule).
            if stream.peek(prefix.count) == ";" {
                let key = "&" + prefix + ";"
                if let entry = table[key] {
                    namedReferenceHadSemicolon = true
                    return (entry, prefix.count + 1)
                }
            }
            let keyNoSemi = "&" + prefix
            if let entry = table[keyNoSemi] {
                namedReferenceHadSemicolon = false
                return (entry, prefix.count)
            }
            // Drop the last character and try again.
            prefix.removeLast()
        }
        return nil
    }

    /// The numeric character reference (§13.2.5.6's numeric path): "#"
    /// followed by decimal or "x"/"X" hexadecimal digits.
    mutating func stepNumericReference() {
        // The "#" was consumed by the caller; read the digits.
        var hex = false
        var hexChar: Character = "x"
        if let c = stream.current, c == "x" || c == "X" {
            hex = true
            hexChar = c
            stream.consume()
        }
        var value: UInt32 = 0
        var digits = 0
        while let c = stream.current {
            let d: Int?
            if hex {
                d = c.hexDigitValue
            } else {
                d = c.wholeNumberValue.flatMap { $0 >= 0 && $0 <= 9 ? Int($0) : nil }
            }
            guard let d = d else { break }
            // Clamp so a long digit run cannot overflow UInt32.
            if value > (UInt32.max - UInt32(d)) / (hex ? 16 : 10) {
                value = UInt32.max
            } else {
                value = value * UInt32(hex ? 16 : 10) + UInt32(d)
            }
            digits += 1
            stream.consume()
        }
        // An optional ";" follows.
        let hadSemicolon = stream.current == ";"
        if hadSemicolon { stream.consume() }
        if digits == 0 {
            // Numeric reference with no digits: absence-of-digits parse
            // error; emit the "&#", the optional "x", and the optional ";"
            // as text (the ";" was already consumed above, so it is
            // re-emitted here when present — §13.2.5.38's "anything else").
            recordError("absence-of-digits-in-numeric-character-reference")
            currentText.append("&")
            currentText.append("#")
            if hex { currentText.append(hexChar) }
            if hadSemicolon { currentText.append(";") }
            state = .data
            return
        }
        recordNumericReferenceErrors(UInt32(value), hadSemicolon: hadSemicolon)
        // The replacement table maps the invalid code points to U+FFFD.
        let scalar = NumericCharacterReferences.replacement(UInt32(value))
        currentText.append(Character(scalar))
        state = .data
    }

    /// Report the numeric character reference end state's parse errors
    /// (§13.2.5.6): a missing semicolon, 0x00, above U+10FFFF, a surrogate,
    /// a noncharacter, or a control that is not ASCII whitespace.
    mutating func recordNumericReferenceErrors(_ value: UInt32, hadSemicolon: Bool) {
        if !hadSemicolon {
            recordError("missing-semicolon-after-character-reference")
        }
        if value == 0x00 {
            recordError("null-character-reference")
        } else if value > 0x10FFFF {
            recordError("character-reference-outside-unicode-range")
        } else if value >= 0xD800 && value <= 0xDFFF {
            recordError("surrogate-character-reference")
        } else if NumericCharacterReferences.isNoncharacter(value) {
            recordError("noncharacter-character-reference")
        } else if value == 0x0D || (NumericCharacterReferences.isControl(value)
                                   && !NumericCharacterReferences.isASCIIWhitespace(value)) {
            recordError("control-character-reference")
        }
    }

}
