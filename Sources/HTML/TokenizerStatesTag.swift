// The tokenizer's tag open, end tag open, tag name, and attribute name states (§13.2.5.3–§13.2.5.8), split from TokenizerStates.swift (M10 step 2). No behavior change.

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
        // "[CDATA[": consume those characters. If the adjusted current node
        // is in a foreign namespace (the tokenizer's foreign-content depth is
        // positive), switch to the CDATA section state; otherwise this is a
        // cdata-in-html-content parse error and a bogus comment whose data is
        // "[CDATA[" is created (§13.2.5.10).
        if c == "[" && stream.peek(1) == "C" && stream.peek(2) == "D"
            && stream.peek(3) == "A" && stream.peek(4) == "T"
            && stream.peek(5) == "A" && stream.peek(6) == "[" {
            for _ in 0..<7 { stream.consume() }
            if foreignContentDepth > 0 {
                state = .cdataSection
            } else {
                recordError("cdata-in-html-content")
                currentComment = "[CDATA["
                state = .bogusComment
            }
            return
        }
        if c.lowercased() == "d" {
            // Check for the whole "DOCTYPE" keyword by peeking (without
            // consuming), so a failed match leaves the stream untouched and
            // the "d" (and the rest of "<!d...") becomes the bogus comment's
            // data (§13.2.5.10's "anything else").
            if consumeKeywordIfMatching("DOCTYPE") {
                doctypeName = nil
                doctypePublic = nil
                doctypeSystem = nil
                doctypeCorrect = true
                state = .doctype
                return
            }
            // Not a doctype: the "d" is still current (unconsumed); fall
            // through to the bogus comment, which re-reads it.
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

}
