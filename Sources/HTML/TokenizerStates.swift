// The tokenizer's states (§13.2.5 of the HTML Standard), each written in
// the spec's own shape. The input stream, dispatch, and emit helpers live
// in Tokenizer.swift.

import Foundation

extension Tokenizer {
    // MARK: - Tag open state (§13.2.5.3)

    mutating func stepTagOpen(_ c: Character) {
        stream.consume()
        switch c {
        case "!":
            stepMarkupDeclarationOpen()
        case "/":
            state = .endTagOpen
        case ("a"..."z"), ("A"..."Z"):
            currentTagName = String(c).lowercased()
            currentAttributes = []
            isSelfClosing = false
            isEndTag = false
            state = .tagName
        case "?":
            // A processing instruction: the temporary buffer is cleared and
            // the processing instruction open state follows.
            scriptTempBuffer = ""
            state = .processingInstructionOpen
        default:
            recordError("invalid-first-character-of-tag-name")
            if c == "\u{00}" {
                recordError("unexpected-null-character")
            }
            // Invalid first character: emit "<" as text and reprocess the
            // character in data state. The character was already consumed
            // by this state, so append it directly instead of reconsuming.
            emitText("<")
            state = .data
            currentText.append(c)
        }
    }

    /// The markup declaration open state: after "<!", decide between a
    /// comment, a doctype, or a bogus comment. Not a stored state: the
    /// decision happens immediately, per the spec.
    mutating func stepMarkupDeclarationOpen() {
        guard let c = stream.current else {
            // EOF after "<!": an empty comment (the spec's
            // eof-before-doctype path emits a comment).
            emitComment("")
            state = .data
            return
        }
        // Two hyphen-minus characters: consume both and start a comment.
        if c == "-" && stream.peek(1) == "-" {
            stream.consume()  // first "-"
            stream.consume()  // second "-"
            currentComment = ""
            state = .commentStart
            return
        }
        if c.lowercased() == "d" {
            stream.consume()
            if readKeyword("OCTYPE") {
                doctypeName = nil
                doctypePublic = nil
                doctypeSystem = nil
                doctypeCorrect = true
                state = .doctype
                return
            }
        }
        // Bogus comment: incorrectly-opened-comment parse error. Set the
        // state and let the next step process the character (it is still
        // current, unconsumed).
        recordError("incorrectly-opened-comment")
        currentComment = ""
        state = .bogusComment
    }

    // MARK: - End tag open state (§13.2.5.4)

    mutating func stepEndTagOpen(_ c: Character) {
        stream.consume()
        switch c {
        case ("a"..."z"), ("A"..."Z"):
            currentTagName = String(c).lowercased()
            currentAttributes = []
            isEndTag = true
            state = .tagName
        case ">":
            recordError("missing-end-tag-name")
            // Missing end-tag name: parse error, ignore the token.
            state = .data
        default:
            recordError("invalid-first-character-of-tag-name")
            // Bogus comment: the character that triggered it starts the
            // data (it was already consumed, so seed with NUL replacement).
            var cc = ""
            appendReplacingNUL(c, to: &cc)
            currentComment = cc
            state = .bogusComment
        }
    }

    // MARK: - Tag name state (§13.2.5.7)

    mutating func stepTagName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            // End tags take no attributes: skip to a state that only
            // looks for ">" (§13.2.5.7's end-tag path).
            if isEndTag {
                recordError("end-tag-with-attributes")
                state = .endTagSkipToClose
            } else {
                state = .beforeAttributeName
            }
        case "/":
            if isEndTag {
                // An end tag with a solidus: parse error, ignore it and
                // wait for ">".
                return
            }
            state = .selfClosingStartTag
        case ">":
            emitTag()
            if !didSwitchContentModelState {
                state = .data
                didSwitchContentModelState = false
            }
        default:
            var tn = currentTagName
            // Tag names are ASCII; lowercase the character (a single ASCII
            // letter lowercases to a single Character).
            appendReplacingNUL(c, to: &tn, lowercased: true)
            currentTagName = tn
        }
    }

    // MARK: - Before attribute name state (§13.2.5.7's continuation)

    mutating func stepBeforeAttributeName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            return
        case "/":
            // A solidus here starts the self-closing start tag state.
            state = .selfClosingStartTag
        case ">":
            emitTag()
            if !didSwitchContentModelState {
                state = .data
                didSwitchContentModelState = false
            }
        case "=":
            recordError("unexpected-equals-sign-before-attribute-name")
            // Start a new attribute whose name is the "=" character (the
            // spec sets the name to the current input character); the
            // attribute name state continues with the next character.
            currentAttribute = Attribute(name: "=", value: "")
            state = .attributeName
        default:
            // Start a new attribute with an empty name and value, then
            // reconsume the character in the attribute name state (the
            // spec's "anything else").
            currentAttribute = Attribute(name: "", value: "")
            state = .attributeName
            stream.reconsume()
        }
    }

    // MARK: - Attribute name state (§13.2.5.7's continuation)

    mutating func stepAttributeName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ", "/":
            // End of the name. The spec reconsumes in the after attribute
            // name state, which treats whitespace as a separator, "/" as
            // the self-closing marker, and a letter as the start of the
            // next attribute; beforeAttributeName handles all of those.
            if c == ">" {
                if let attr = currentAttribute { appendAttributeDroppingDuplicates(attr) }
                currentAttribute = nil
                emitTag()
                if !didSwitchContentModelState {
                    state = .data
                    didSwitchContentModelState = false
                }
                return
            }
            if c == "/" {
                // The attribute name ends here; flush it before the
                // self-closing marker so it is not lost.
                if let attr = currentAttribute { appendAttributeDroppingDuplicates(attr) }
                currentAttribute = nil
                state = .selfClosingStartTag
                return
            }
            // Whitespace: the attribute ends here with no value; the next
            // attribute starts after the whitespace. The whitespace is
            // consumed; beforeAttributeName skips any further whitespace.
            if let attr = currentAttribute { appendAttributeDroppingDuplicates(attr) }
            currentAttribute = nil
            state = .beforeAttributeName
            return
        case ">":
            if let attr = currentAttribute { appendAttributeDroppingDuplicates(attr) }
            currentAttribute = nil
            emitTag()
            if !didSwitchContentModelState {
                state = .data
                didSwitchContentModelState = false
            }
        case "=":
            state = .beforeAttributeValue
        case "\"", "'", "<":
            recordError("unexpected-character-in-attribute-name")
            if currentAttribute != nil {
                var an = currentAttribute!.name
                an.append(c)
                currentAttribute?.name = an
            }
        default:
            if currentAttribute != nil {
                var an = currentAttribute!.name
                appendReplacingNUL(c, to: &an)
                currentAttribute?.name = an.lowercased()
            }
        }
    }

    // MARK: - Before attribute value state (§13.2.5.7's continuation)

    mutating func stepBeforeAttributeValue(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            return
        case "\"":
            currentAttribute?.value = ""
            state = .attributeValueDoubleQuoted
        case "&":
            currentAttribute?.value = ""
            state = .attributeValueUnquoted
            appendCharacterReferenceToAttributeValue()
        case "'":
            currentAttribute?.value = ""
            state = .attributeValueSingleQuoted
        case ">":
            recordError("missing-attribute-value")
            if let attr = currentAttribute { appendAttributeDroppingDuplicates(attr) }
            currentAttribute = nil
            emitTag()
            if !didSwitchContentModelState {
                state = .data
                didSwitchContentModelState = false
            }
        default:
            // The character starts the unquoted value: append it here
            // rather than re-entering a step function (which would consume
            // the next character too).
            currentAttribute?.value = ""
            state = .attributeValueUnquoted
            if currentAttribute != nil {
                var av = ""
                appendReplacingNUL(c, to: &av)
                currentAttribute?.value = av
            }
        }
    }

    // MARK: - Attribute value states (§13.2.5.7's continuations)

    mutating func stepAttributeValueDoubleQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "\"":
            if let attr = currentAttribute { appendAttributeDroppingDuplicates(attr) }
            currentAttribute = nil
            state = .afterAttributeValueQuoted
        case "&":
            appendCharacterReferenceToAttributeValue()
        default:
            if currentAttribute != nil {
                var av = currentAttribute!.value
                appendReplacingNUL(c, to: &av)
                currentAttribute?.value = av
            }
        }
    }

    mutating func stepAttributeValueSingleQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "'":
            if let attr = currentAttribute { appendAttributeDroppingDuplicates(attr) }
            currentAttribute = nil
            state = .afterAttributeValueQuoted
        case "&":
            appendCharacterReferenceToAttributeValue()
        default:
            if currentAttribute != nil {
                var av = currentAttribute!.value
                appendReplacingNUL(c, to: &av)
                currentAttribute?.value = av
            }
        }
    }

    mutating func stepAttributeValueUnquoted(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            if let attr = currentAttribute { appendAttributeDroppingDuplicates(attr) }
            currentAttribute = nil
            state = .beforeAttributeName
        case ">":
            if let attr = currentAttribute { appendAttributeDroppingDuplicates(attr) }
            currentAttribute = nil
            emitTag()
            if !didSwitchContentModelState {
                state = .data
                didSwitchContentModelState = false
            }
        case "&":
            appendCharacterReferenceToAttributeValue()
        case "\"", "'", "<", "=", "`":
            recordError("unexpected-character-in-unquoted-attribute-value")
            if currentAttribute != nil {
                var av = currentAttribute!.value
                av.append(c)
                currentAttribute?.value = av
            }
        default:
            if currentAttribute != nil {
                var av = currentAttribute!.value
                appendReplacingNUL(c, to: &av)
                currentAttribute?.value = av
            }
        }
    }

    /// A character reference inside an attribute value: the "&" was
    /// consumed; match a named or numeric reference and append its
    /// characters to the current attribute's value. In an attribute, a
    /// semicolon-less named reference followed by "=" or an alphanumeric
    /// is NOT applied (the spec's "consumed as part of an attribute"
    /// rule): the "&" and name are kept as literal text.
    mutating func appendCharacterReferenceToAttributeValue() {
        if stream.current == "#" {
            stream.consume()
            appendNumericReferenceToAttributeValue()
            return
        }
        if let (entry, consumed) = matchNamedReference() {
            // The attribute rule: if the match had no semicolon and the
            // next character is "=" or an ASCII alphanumeric, do not apply
            // the reference.
            let hadSemicolon = stream.peek(namedReferenceNameLength) == ";"
            if !hadSemicolon {
                if let next = stream.peek(namedReferenceNameLength),
                   next == "=" || (next.isASCII && (next.isLetter || next.isNumber)) {
                    // The reference is not applied: the "&" and the name
                    // are flushed as literal text. The "&" was already
                    // consumed by the caller, so advance past just the
                    // name.
                    if currentAttribute != nil {
                        currentAttribute?.value.append("&")
                        currentAttribute?.value.append(namedReferenceName)
                    }
                    stream.advance(by: namedReferenceNameLength)
                    return
                }
            }
            if currentAttribute != nil {
                currentAttribute?.value.append(contentsOf: entry.characters)
            }
            stream.advance(by: consumed)
            return
        }
        // No match: the "&" is literal.
        if currentAttribute != nil {
            currentAttribute?.value.append("&")
        }
    }

    /// A numeric reference inside an attribute value.
    mutating func appendNumericReferenceToAttributeValue() {
        var hex = false
        if let c = stream.current, c == "x" || c == "X" {
            hex = true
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
            if value > (UInt32.max - UInt32(d)) / (hex ? 16 : 10) {
                value = UInt32.max
            } else {
                value = value * UInt32(hex ? 16 : 10) + UInt32(d)
            }
            digits += 1
            stream.consume()
        }
        if stream.current == ";" { stream.consume() }
        if digits == 0 {
            if currentAttribute != nil {
                currentAttribute?.value.append("#")
                if hex { currentAttribute?.value.append("x") }
            }
            return
        }
        if currentAttribute != nil {
            currentAttribute?.value.append(Character(NumericCharacterReferences.replacement(value)))
        }
    }

    mutating func stepAfterAttributeValueQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            state = .beforeAttributeName
        case "/":
            state = .selfClosingStartTag
        case ">":
            emitTag()
            if !didSwitchContentModelState {
                state = .data
                didSwitchContentModelState = false
            }
        default:
            recordError("missing-whitespace-between-attributes")
            // Missing whitespace between attributes: parse error, but the
            // attribute still starts. The character was already consumed,
            // so start the attribute name with it here.
            state = .beforeAttributeName
            var name = ""
            appendReplacingNUL(c, to: &name)
            currentAttribute = Attribute(name: name.lowercased(), value: "")
            state = .attributeName
        }
    }

    /// Append an attribute, dropping it when an attribute with the same
    /// name is already present (the spec's duplicate-attribute parse
    /// error keeps the first).
    mutating func appendAttributeDroppingDuplicates(_ attr: Attribute) {
        if currentAttributes.contains(where: { $0.name == attr.name }) {
            recordError("duplicate-attribute")
            return
        }
        currentAttributes.append(attr)
    }

    // MARK: - Self-closing start tag state (§13.2.5.9)

    mutating func stepSelfClosingStartTag(_ c: Character) {
        stream.consume()
        switch c {
        case ">":
            isSelfClosing = true
            emitTag()
            if !didSwitchContentModelState {
                state = .data
                didSwitchContentModelState = false
            }
        default:
            recordError("unexpected-solidus-in-tag")
            // Not a self-closing tag: the character was already consumed,
            // so start a new attribute name with it here.
            state = .beforeAttributeName
            var name = ""
            appendReplacingNUL(c, to: &name)
            currentAttribute = Attribute(name: name.lowercased(), value: "")
            state = .attributeName
        }
    }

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
            // doctype-name parse error, ignore until ">".
            recordError("invalid-character-sequence-after-doctype-name")
            while let c = stream.current, c != ">" { stream.consume() }
            if stream.current == ">" { stream.consume() }
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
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
        case "\u{00}":
            recordError("missing-whitespace-after-doctype-public-keyword")
            recordError("unexpected-null-character")
            doctypePublic = "\u{FFFD}"
            state = .doctypePublicIdentifierDoubleQuoted
        default:
            recordError("missing-quote-before-doctype-public-identifier")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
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
        case "\u{00}":
            recordError("missing-whitespace-after-doctype-system-keyword")
            recordError("unexpected-null-character")
            doctypeSystem = "\u{FFFD}"
            state = .doctypeSystemIdentifierDoubleQuoted
        default:
            recordError("missing-quote-before-doctype-system-identifier")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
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
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        default:
            recordError("missing-quote-before-doctype-public-identifier")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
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
            if c == "\u{00}" {
                recordError("unexpected-null-character")
            }
            recordError("missing-quote-before-doctype-system-identifier")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        }
    }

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
            recordError("missing-quote-before-doctype-system-identifier")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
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
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        default:
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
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
            // error; emit the "&#" (the "&" was consumed by the data state
            // without being emitted) and the optional "x" as text.
            recordError("absence-of-digits-in-numeric-character-reference")
            currentText.append("&")
            currentText.append("#")
            if hex { currentText.append(hexChar) }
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

    // MARK: - Processing instruction states (§13.2.5.73–§13.2.5.76)

    /// The processing instruction open state (§13.2.5.73).
    mutating func stepProcessingInstructionOpen(_ c: Character) {
        stream.consume()
        if isASCIILetter(c) || c == "_" {
            scriptTempBuffer = String(c)
            state = .processingInstructionTarget
            return
        }
        recordError("invalid-first-character-of-processing-instruction-target")
        convertTempBufferToComment()
        state = .bogusComment
        stepBogusComment(c)
    }

    /// The processing instruction target state (§13.2.5.74).
    mutating func stepProcessingInstructionTarget(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", " ", "?", ">":
            finishProcessingInstructionTarget(c)
        default:
            if isASCIILetter(c) || c == "_" {
                scriptTempBuffer.append(c)
            } else {
                finishProcessingInstructionTarget(c)
            }
        }
    }

    /// End the target: a non-xml target becomes a processing instruction
    /// token and continues in the data state; an xml target or the
    /// invalid-first-character path becomes a comment.
    mutating func finishProcessingInstructionTarget(_ c: Character) {
        let target = scriptTempBuffer.lowercased()
        if target == "xml" || target == "xml-stylesheet" {
            recordError("disallowed-processing-instruction-target")
            convertTempBufferToComment()
            state = .bogusComment
            stream.reconsume()
            stepBogusComment(c)
            return
        }
        piTarget = scriptTempBuffer
        piData = ""
        scriptTempBuffer = ""
        state = .processingInstructionData
        // The terminating character: whitespace ends the target and is
        // consumed (the data state starts at the next character); "?" and
        // ">" are reconsumed in the data state.
        if c == " " || c == "\t" || c == "\n" || c == "\u{0C}" {
            return
        }
        stream.reconsume()
        stepProcessingInstructionData(c)
    }

    /// The processing instruction data state (§13.2.5.75).
    mutating func stepProcessingInstructionData(_ c: Character) {
        stream.consume()
        switch c {
        case "?":
            state = .processingInstructionQuestionable
        case ">":
            tokens.append(.processingInstruction(target: piTarget, data: piData))
            piTarget = ""
            piData = ""
            state = .data
        default:
            piData.append(c)
        }
    }

    /// The processing instruction questionable state (§13.2.5.76).
    mutating func stepProcessingInstructionQuestionable(_ c: Character) {
        stream.consume()
        switch c {
        case ">":
            tokens.append(.processingInstruction(target: piTarget, data: piData))
            piTarget = ""
            piData = ""
            state = .data
        default:
            piData.append("?")
            state = .processingInstructionData
            stream.reconsume()
            stepProcessingInstructionData(c)
        }
    }

    /// Convert the temporary buffer to a comment: the comment's data is
    /// "?", followed by the buffer's code points (§13.2.5.73's
    /// "convert the temporary buffer to a comment").
    mutating func convertTempBufferToComment() {
        currentComment = "?" + scriptTempBuffer
        scriptTempBuffer = ""
    }

    // MARK: - CDATA section states (§13.2.5.69–§13.2.5.71)

    /// The CDATA section state (§13.2.5.69): text until "]]>".
    mutating func stepCDataSection(_ c: Character) {
        stream.consume()
        switch c {
        case "]":
            state = .cdataSectionBracket
        default:
            emitText(String(c))
        }
    }

    /// The CDATA section bracket state (§13.2.5.70).
    mutating func stepCDataSectionBracket(_ c: Character) {
        stream.consume()
        switch c {
        case "]":
            state = .cdataSectionEnd
        default:
            emitText("]")
            state = .cdataSection
            stream.reconsume()
        }
    }

    /// The CDATA section end state (§13.2.5.71).
    mutating func stepCDataSectionEnd(_ c: Character) {
        stream.consume()
        switch c {
        case "]":
            emitText("]")
        case ">":
            state = .data
        default:
            emitText("]")
            emitText("]")
            state = .cdataSection
            stream.reconsume()
        }
    }

    // MARK: - Script data states (§13.2.5.4, §13.2.5.15–§13.2.5.31)

    /// The script data state (§13.2.5.4): text until "</script". Each
    /// character is emitted as a character token immediately.
    mutating func stepScriptData(_ c: Character) {
        stream.consume()
        switch c {
        case "<":
            state = .scriptDataLessThanSign
        case "\u{00}":
            recordError("unexpected-null-character")
            emitText("\u{FFFD}")
        default:
            emitText(String(c))
        }
    }

    /// The script data less-than sign state (§13.2.5.15).
    mutating func stepScriptDataLikeLessThanSign(_ c: Character) {
        stream.consume()
        switch c {
        case "/":
            scriptTempBuffer = ""
            state = .scriptDataEndTagOpen
        case "!":
            state = .scriptDataEscapeStart
            emitText("<")
            emitText("!")
        default:
            emitText("<")
            state = .scriptData
            stream.reconsume()
        }
    }

    /// The script data end tag open state (§13.2.5.16).
    mutating func stepScriptDataLikeEndTagOpen(_ c: Character) {
        stream.consume()
        if isASCIILetter(c) {
            scriptEndTagName = String(c).lowercased()
            scriptEndTagNameOriginal = String(c)
            state = .scriptDataEndTagName
            return
        }
        emitText("<")
        emitText("/")
        state = .scriptData
        stream.reconsume()
    }

    /// The script data end tag name state (§13.2.5.17). An end tag is
    /// appropriate when its name is "script".
    mutating func stepScriptDataLikeEndTagName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            if scriptEndTagName == "script" {
                currentEndTagSkipName = scriptEndTagName
                state = .endTagSkipToClose
            } else {
                flushScriptEndTagAsText(then: c)
            }
        case "/":
            if scriptEndTagName == "script" {
                currentEndTagSkipName = scriptEndTagName
                state = .endTagSkipToClose
            } else {
                flushScriptEndTagAsText(then: c)
            }
        case ">":
            if scriptEndTagName == "script" {
                tokens.append(.endTag(name: scriptEndTagName))
                scriptEndTagName = ""
                state = .data
            } else {
                flushScriptEndTagAsText(then: c)
            }
        default:
            if isASCIILetter(c) {
                scriptEndTagName += c.lowercased()
                scriptEndTagNameOriginal.append(c)
            } else {
                flushScriptEndTagAsText(then: c)
            }
        }
    }

    /// Emit the buffered "</name..." plus the character that ended the name
    /// as text (the end tag was not "script"), then continue in the script
    /// data state (§13.2.5.17). The name is emitted with its original case.
    mutating func flushScriptEndTagAsText(then c: Character) {
        emitText("<")
        emitText("/")
        emitText(scriptEndTagNameOriginal)
        emitText(String(c))
        scriptEndTagName = ""
        scriptEndTagNameOriginal = ""
        state = .scriptData
    }

    /// The script data escape start state (§13.2.5.18).
    mutating func stepScriptDataEscapeStart(_ c: Character) {
        stream.consume()
        if c == "-" {
            state = .scriptDataEscapeStartDash
            emitText("-")
            return
        }
        state = .scriptData
        stream.reconsume()
    }

    /// The script data escape start dash state (§13.2.5.19).
    mutating func stepScriptDataEscapeStartDash(_ c: Character) {
        stream.consume()
        if c == "-" {
            state = .scriptDataEscapedDashDash
            emitText("-")
            return
        }
        state = .scriptData
        stream.reconsume()
    }

    /// The script data escaped state (§13.2.5.20).
    mutating func stepScriptDataEscaped(_ c: Character) {
        stream.consume()
        switch c {
        case "-":
            state = .scriptDataEscapedDash
            emitText("-")
        case "<":
            state = .scriptDataEscapedLessThanSign
        case "\u{00}":
            recordError("unexpected-null-character")
            emitText("\u{FFFD}")
        default:
            emitText(String(c))
        }
    }

    /// The script data escaped dash and double dash states (§13.2.5.21,
    /// §13.2.5.22).
    mutating func stepScriptDataEscapedDash(_ c: Character, doubleDash: Bool) {
        stream.consume()
        switch c {
        case "-":
            if doubleDash {
                state = .scriptDataEscaped
            } else {
                state = .scriptDataEscapedDashDash
            }
            emitText("-")
        case "<":
            state = .scriptDataEscapedLessThanSign
        case "\u{00}":
            recordError("unexpected-null-character")
            emitText("\u{FFFD}")
        case ">":
            // The escaped dash dash state closes the comment on ">"; the
            // single dash state treats it as data.
            if doubleDash {
                state = .scriptData
            } else {
                state = .scriptDataEscaped
            }
            emitText(">")
        default:
            // The character is data in the escaped state; emit it here
            // rather than re-entering a step function (which would consume
            // it twice).
            state = .scriptDataEscaped
            emitText(String(c))
        }
    }

    /// The script data escaped less-than sign state (§13.2.5.23).
    mutating func stepScriptDataEscapedLessThanSign(_ c: Character) {
        stream.consume()
        switch c {
        case "/":
            scriptTempBuffer = ""
            state = .scriptDataEscapedEndTagOpen
        default:
            if isASCIILetter(c) {
                scriptTempBuffer = ""
                emitText("<")
                state = .scriptDataDoubleEscapeStart
                stream.reconsume()
            } else {
                emitText("<")
                state = .scriptDataEscaped
                stream.reconsume()
            }
        }
    }

    /// The script data escaped end tag open state (§13.2.5.24).
    mutating func stepScriptDataEscapedEndTagOpen(_ c: Character) {
        stream.consume()
        if isASCIILetter(c) {
            scriptEndTagName = String(c).lowercased()
            scriptEndTagNameOriginal = String(c)
            state = .scriptDataEscapedEndTagName
            return
        }
        emitText("<")
        emitText("/")
        state = .scriptDataEscaped
        stream.reconsume()
    }

    /// The script data escaped end tag name state (§13.2.5.25).
    mutating func stepScriptDataEscapedEndTagName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            if scriptEndTagName == "script" {
                currentEndTagSkipName = scriptEndTagName
                state = .endTagSkipToClose
            } else {
                flushScriptEscapedEndTagAsText(then: c)
            }
        case "/":
            if scriptEndTagName == "script" {
                currentEndTagSkipName = scriptEndTagName
                state = .endTagSkipToClose
            } else {
                flushScriptEscapedEndTagAsText(then: c)
            }
        case ">":
            if scriptEndTagName == "script" {
                tokens.append(.endTag(name: scriptEndTagName))
                scriptEndTagName = ""
                state = .data
            } else {
                flushScriptEscapedEndTagAsText(then: c)
            }
        default:
            if isASCIILetter(c) {
                scriptEndTagName += c.lowercased()
                scriptEndTagNameOriginal.append(c)
            } else {
                flushScriptEscapedEndTagAsText(then: c)
            }
        }
    }

    /// Emit the buffered "</name..." plus the character that ended the name
    /// as text (the end tag was not "script"), then continue in the escaped
    /// script data state (§13.2.5.24). The name is emitted with its original
    /// case.
    mutating func flushScriptEscapedEndTagAsText(then c: Character) {
        emitText("<")
        emitText("/")
        emitText(scriptEndTagNameOriginal)
        emitText(String(c))
        scriptEndTagName = ""
        scriptEndTagNameOriginal = ""
        state = .scriptDataEscaped
    }

    /// The script data double escape start state (§13.2.5.26). The
    /// temporary buffer collects the tag name; if it is "script", the
    /// tokenizer switches to the double escaped state.
    mutating func stepScriptDataDoubleEscapeStart(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ", "/", ">":
            if scriptTempBuffer == "script" {
                state = .scriptDataDoubleEscaped
            } else {
                state = .scriptDataEscaped
            }
            emitText(String(c))
        default:
            if isASCIILetter(c) {
                scriptTempBuffer += c.lowercased()
                emitText(String(c))
            } else {
                // "Anything else" (§13.2.5.26): reconsume in the script data
                // escaped state without emitting or appending.
                state = .scriptDataEscaped
                stream.reconsume()
            }
        }
    }

    /// The script data double escaped state (§13.2.5.27).
    mutating func stepScriptDataDoubleEscaped(_ c: Character) {
        stream.consume()
        switch c {
        case "-":
            state = .scriptDataDoubleEscapedDash
            emitText("-")
        case "<":
            state = .scriptDataDoubleEscapedLessThanSign
            emitText("<")
        case "\u{00}":
            recordError("unexpected-null-character")
            emitText("\u{FFFD}")
        default:
            emitText(String(c))
        }
    }

    /// The script data double escaped dash and double dash states
    /// (§13.2.5.28, §13.2.5.29).
    mutating func stepScriptDataDoubleEscapedDash(_ c: Character, doubleDash: Bool) {
        stream.consume()
        switch c {
        case "-":
            if doubleDash {
                state = .scriptDataDoubleEscaped
            } else {
                state = .scriptDataDoubleEscapedDashDash
            }
            emitText("-")
        case "<":
            state = .scriptDataDoubleEscapedLessThanSign
            emitText("<")
        case "\u{00}":
            recordError("unexpected-null-character")
            emitText("\u{FFFD}")
        case ">":
            // The double escaped dash dash state closes the comment-like
            // sequence on ">" and returns to the script data state
            // (§13.2.5.29); the single dash state treats it as data.
            if doubleDash {
                state = .scriptData
            } else {
                state = .scriptDataDoubleEscaped
            }
            emitText(">")
        default:
            // The character is data; emit it here rather than re-entering
            // a step function (which would consume it twice).
            state = .scriptDataDoubleEscaped
            emitText(String(c))
        }
    }

    /// The script data double escaped less-than sign state (§13.2.5.30).
    mutating func stepScriptDataDoubleEscapedLessThanSign(_ c: Character) {
        stream.consume()
        if c == "/" {
            scriptTempBuffer = ""
            state = .scriptDataDoubleEscapeEnd
            emitText("/")
            return
        }
        state = .scriptDataDoubleEscaped
        stream.reconsume()
    }

    /// The script data double escape end state (§13.2.5.31).
    mutating func stepScriptDataDoubleEscapeEnd(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ", "/", ">":
            if scriptTempBuffer == "script" {
                state = .scriptDataEscaped
            } else {
                state = .scriptDataDoubleEscaped
            }
            emitText(String(c))
        default:
            if isASCIILetter(c) {
                scriptTempBuffer += c.lowercased()
                emitText(String(c))
            } else {
                // "Anything else" (§13.2.5.31): reconsume in the script data
                // double escaped state without emitting or appending.
                state = .scriptDataDoubleEscaped
                stream.reconsume()
            }
        }
    }

    /// The end tag name buffered during the script data end tag name
    /// states.
    /// (Moved to the Tokenizer struct; see Tokenizer.swift.)

    /// The RCDATA (§13.2.5.2) and RAWTEXT (§13.2.5.3) states: text until
    /// a "</" that names the element currently open. RCDATA also handles
    /// character references; RAWTEXT does not.
    mutating func stepRcDataRawText(_ c: Character, rcdata: Bool) {
        stream.consume()
        if c == "\u{00}" {
            // Unexpected NULL: parse error, emit U+FFFD.
            recordError("unexpected-null-character")
            currentText.append("\u{FFFD}")
            return
        }
        if c == "&" && rcdata {
            // Character reference in RCDATA: the same named and numeric
            // matching as the data state. The "&" is consumed; the next
            // character decides.
            if stream.current == "#" {
                stream.consume()
                stepNumericReferenceInText()
                return
            }
            if let (entry, consumed) = matchNamedReference() {
                currentText.append(contentsOf: entry.characters)
                stream.advance(by: consumed)
                return
            }
            currentText.append(c)
            return
        }
        if c == "<" {
            state = rcdata ? .rcdataLessThanSign : .rawtextLessThanSign
            return
        }
        currentText.append(c)
    }

    /// A numeric reference inside RCDATA text: read the digits and append
    /// the replacement, staying in the text state.
    mutating func stepNumericReferenceInText() {
        var hex = false
        if let c = stream.current, c == "x" || c == "X" {
            hex = true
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
            if value > (UInt32.max - UInt32(d)) / (hex ? 16 : 10) {
                value = UInt32.max
            } else {
                value = value * UInt32(hex ? 16 : 10) + UInt32(d)
            }
            digits += 1
            stream.consume()
        }
        if stream.current == ";" { stream.consume() }
        if digits == 0 {
            currentText.append("#")
            if hex { currentText.append("x") }
            return
        }
        currentText.append(Character(NumericCharacterReferences.replacement(value)))
    }

    /// The RCDATA (§13.2.5.9) and RAWTEXT (§13.2.5.12) less-than sign
    /// states.
    mutating func stepRcDataLikeLessThanSign(_ c: Character, rcdata: Bool) {
        stream.consume()
        if c == "/" {
            // Temporary buffer cleared; the end tag name follows.
            rcdataEndTagBuffer = ""
            rcdataEndTagIsAppropriate = false
            state = rcdata ? .rcdataEndTagOpen : .rawtextEndTagOpen
            return
        }
        // Emit "<" and reconsume in the text state.
        currentText.append("<")
        state = rcdata ? .rcdata : .rawtext
        stream.reconsume()
    }

    /// The RCDATA (§13.2.5.10) and RAWTEXT (§13.2.5.13) end tag open
    /// states.
    mutating func stepRcDataLikeEndTagOpen(_ c: Character, rcdata: Bool) {
        stream.consume()
        if isASCIILetter(c) {
            rcdataEndTagBuffer = String(c).lowercased()
            state = rcdata ? .rcdataEndTagName : .rawtextEndTagName
            return
        }
        // Emit "<" and "/" and reconsume in the text state.
        currentText.append("<")
        currentText.append("/")
        state = rcdata ? .rcdata : .rawtext
        stream.reconsume()
    }

    /// The RCDATA (§13.2.5.11) and RAWTEXT (§13.2.5.14) end tag name
    /// states. An end tag is appropriate when its name matches the last
    /// start tag the tokenizer emitted.
    mutating func stepRcDataLikeEndTagName(_ c: Character, rcdata: Bool) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            if rcdataEndTagIsAppropriate {
                // The end tag is appropriate: skip its (ignored)
                // attributes to the ">".
                currentEndTagSkipName = rcdataEndTagBuffer
                state = .endTagSkipToClose
            } else {
                flushRcDataEndTagAsText(rcdata: rcdata, current: c)
            }
        case "/":
            if rcdataEndTagIsAppropriate {
                currentEndTagSkipName = rcdataEndTagBuffer
                state = .endTagSkipToClose
            } else {
                flushRcDataEndTagAsText(rcdata: rcdata, current: c)
            }
        case ">":
            if rcdataEndTagIsAppropriate {
                flushText()
                tokens.append(.endTag(name: rcdataEndTagBuffer))
                rcdataEndTagBuffer = ""
                state = .data
            } else {
                flushRcDataEndTagAsText(rcdata: rcdata, current: c)
            }
        default:
            if isASCIILetter(c) {
                rcdataEndTagBuffer += c.lowercased()
                rcdataEndTagIsAppropriate =
                    rcdataEndTagBuffer == lastEmittedStartTagName
            } else {
                flushRcDataEndTagAsText(rcdata: rcdata, current: c)
            }
        }
    }

    /// Whether `c` is an ASCII letter (the spec's "ASCII alpha").
    func isASCIILetter(_ c: Character) -> Bool {
        ("a"..."z").contains(c) || ("A"..."Z").contains(c)
    }

    /// Append `c` to `text`, replacing a NUL with U+FFFD (the spec's
    /// unexpected-null-character parse error in comments, doctypes, tag
    /// names, and attributes).
    mutating func appendReplacingNUL(_ c: Character, to text: inout String, lowercased: Bool = false) {
        if c == "\u{00}" {
            recordError("unexpected-null-character")
            text.append("\u{FFFD}")
        } else if lowercased {
            // Tag names are ASCII; a single ASCII letter lowercases to a
            // single Character.
            text.append(c.lowercased().first ?? c)
        } else {
            text.append(c)
        }
    }

    /// Emit the buffered "</name..." as text (the end tag was not
    /// appropriate), then append the current character and continue in
    /// the text state (§13.2.5.11's "anything else": emit "<", "/", the
    /// buffer, and the current character, then reconsume in the text
    /// state — the current character was already consumed, so it is
    /// appended here).
    mutating func flushRcDataEndTagAsText(rcdata: Bool, current: Character) {
        currentText.append("<")
        currentText.append("/")
        currentText.append(contentsOf: rcdataEndTagBuffer)
        currentText.append(current)
        rcdataEndTagBuffer = ""
        state = rcdata ? .rcdata : .rawtext
    }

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
                // Append a dash and reconsume in comment state: the dash
                // is data, and another dash may follow.
                currentComment.append("-")
                state = .comment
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