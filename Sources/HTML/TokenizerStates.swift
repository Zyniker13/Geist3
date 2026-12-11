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
            // Bogus comment: the "?" starts the comment's data. The
            // character was already consumed, so seed the data with it.
            currentComment = String(c)
            state = .bogusComment
        default:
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
            // EOF: the spec's eof-before-doctype path emits nothing.
            return
        }
        if c == "-" {
            stream.consume()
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
        // Bogus comment: the character that triggered it starts the data.
        currentComment = String(c)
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
            // Missing end-tag name: parse error, ignore the token.
            state = .data
        default:
            // Bogus comment: the character that triggered it starts the
            // data (it was already consumed).
            currentComment = String(c)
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
            state = .data
        default:
            currentTagName.append(c)
        }
    }

    // MARK: - Before attribute name state (§13.2.5.7's continuation)

    mutating func stepBeforeAttributeName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ", "/":
            return
        case ">":
            emitTag()
            state = .data
        default:
            currentAttribute = Attribute(name: String(c), value: "")
            state = .attributeName
        }
    }

    // MARK: - Attribute name state (§13.2.5.7's continuation)

    mutating func stepAttributeName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ", "/", ">":
            // End of the name: a value may follow.
            if c == ">" {
                if let attr = currentAttribute { currentAttributes.append(attr) }
                currentAttribute = nil
                emitTag()
                state = .data
                return
            }
            state = .beforeAttributeValue
            if c == "/" {
                // "/" inside a tag: self-closing start tag follows.
                state = .selfClosingStartTag
            }
        case "=":
            state = .beforeAttributeValue
        default:
            currentAttribute?.name.append(c)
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
            // Character references in unquoted values are handled by the
            // character reference states; for now the raw "&" goes in.
            currentAttribute?.value.append(c)
        case "'":
            currentAttribute?.value = ""
            state = .attributeValueSingleQuoted
        case ">":
            if let attr = currentAttribute { currentAttributes.append(attr) }
            currentAttribute = nil
            emitTag()
            state = .data
        default:
            currentAttribute?.value = ""
            state = .attributeValueUnquoted
            stepAttributeValueUnquoted(c)
        }
    }

    // MARK: - Attribute value states (§13.2.5.7's continuations)

    mutating func stepAttributeValueDoubleQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "\"":
            if let attr = currentAttribute { currentAttributes.append(attr) }
            currentAttribute = nil
            state = .afterAttributeValueQuoted
        default:
            currentAttribute?.value.append(c)
        }
    }

    mutating func stepAttributeValueSingleQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "'":
            if let attr = currentAttribute { currentAttributes.append(attr) }
            currentAttribute = nil
            state = .afterAttributeValueQuoted
        default:
            currentAttribute?.value.append(c)
        }
    }

    mutating func stepAttributeValueUnquoted(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            if let attr = currentAttribute { currentAttributes.append(attr) }
            currentAttribute = nil
            state = .beforeAttributeName
        case ">":
            if let attr = currentAttribute { currentAttributes.append(attr) }
            currentAttribute = nil
            emitTag()
            state = .data
        default:
            currentAttribute?.value.append(c)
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
            state = .data
        default:
            // Missing whitespace between attributes: parse error, but the
            // attribute still starts.
            state = .beforeAttributeName
            stepBeforeAttributeName(c)
        }
    }

    // MARK: - Self-closing start tag state (§13.2.5.9)

    mutating func stepSelfClosingStartTag(_ c: Character) {
        stream.consume()
        switch c {
        case ">":
            isSelfClosing = true
            emitTag()
            state = .data
        default:
            state = .beforeAttributeName
            stepBeforeAttributeName(c)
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
            emitDoctype(name: nil, publicIdentifier: nil, systemIdentifier: nil,
                        correct: false)
            state = .data
        default:
            doctypeCorrect = false
            // The character was already consumed: start the name with it.
            state = .doctypeName
            doctypeName = String(c).lowercased()
        }
    }

    // MARK: - Before DOCTYPE name state (§13.2.5.11)

    mutating func stepBeforeDoctypeName(_ c: Character) {
        stream.consume()
        switch c {
        case "\t", "\n", "\u{0C}", "\r", " ":
            return
        case ">":
            emitDoctype(name: nil, publicIdentifier: nil, systemIdentifier: nil,
                        correct: false)
            state = .data
        default:
            // The character was already consumed: start the name with it.
            state = .doctypeName
            doctypeName = String(c).lowercased()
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
        default:
            doctypeName = (doctypeName ?? "") + String(c).lowercased()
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
            if c.lowercased() == "p" {
                stream.consume()
                if readKeyword("UBLIC") {
                    state = .beforeDoctypePublicIdentifier
                    return
                }
            }
            if c.lowercased() == "s" {
                stream.consume()
                if readKeyword("YSTEM") {
                    state = .beforeDoctypeSystemIdentifier
                    return
                }
            }
            // Unexpected character: parse error, ignore until ">".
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
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
            state = .data
        default:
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
        case "\t", "\n", "\u{0C}", "\r", " ":
            doctypePublic = (doctypePublic ?? "") + " "
        default:
            doctypePublic = (doctypePublic ?? "") + String(c)
        }
    }

    mutating func stepDoctypePublicIdentifierSingleQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "'":
            state = .afterDoctypePublicIdentifier
        case "\t", "\n", "\u{0C}", "\r", " ":
            doctypePublic = (doctypePublic ?? "") + " "
        default:
            doctypePublic = (doctypePublic ?? "") + String(c)
        }
    }

    // MARK: - After DOCTYPE public identifier state (§13.2.5.17)

    mutating func stepAfterDoctypePublicIdentifier(_ c: Character) {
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
                        systemIdentifier: doctypeSystem, correct: doctypeCorrect)
            state = .data
        default:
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
        case "\t", "\n", "\u{0C}", "\r", " ":
            doctypeSystem = (doctypeSystem ?? "") + " "
        default:
            doctypeSystem = (doctypeSystem ?? "") + String(c)
        }
    }

    mutating func stepDoctypeSystemIdentifierSingleQuoted(_ c: Character) {
        stream.consume()
        switch c {
        case "'":
            state = .afterDoctypeSystemIdentifier
        case "\t", "\n", "\u{0C}", "\r", " ":
            doctypeSystem = (doctypeSystem ?? "") + " "
        default:
            doctypeSystem = (doctypeSystem ?? "") + String(c)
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
            while let c = stream.current, c != ">" { stream.consume() }
            if stream.current == ">" { stream.consume() }
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: doctypeCorrect)
            state = .data
        }
    }

    // MARK: - Bogus comment state (§13.2.5.78's bogus comment)

    mutating func stepBogusComment(_ c: Character) {
        stream.consume()
        if c == ">" {
            emitComment(currentComment)
            state = .data
            return
        }
        currentComment.append(c)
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
                // Abrupt closing of an empty comment: parse error.
                emitComment("")
                state = .data
            } else {
                currentComment.append(c)
                state = .comment
            }
        case .commentStartDash:
            // §13.2.5.49 comment start dash state.
            if c == "-" {
                state = .commentEnd
            } else if c == ">" {
                emitComment("")
                state = .data
            } else {
                // The dash was part of the opening "--"; it is not data.
                currentComment.append(c)
                state = .comment
            }
        case .comment:
            // §13.2.5.50 comment state.
            if c == "-" {
                state = .commentEndDash
            } else {
                currentComment.append(c)
            }
        case .commentEnd:
            // §13.2.5.51 comment end state.
            if c == ">" {
                emitComment(currentComment)
                state = .data
            } else if c == "-" {
                // Append a dash and reconsume in comment state: the dash
                // is data, and another dash may follow.
                currentComment.append("-")
                state = .comment
            } else {
                currentComment.append("-")
                currentComment.append(c)
                state = .comment
            }
        case .commentEndDash:
            // §13.2.5.50's comment end dash state: a second dash switches
            // to comment end state; anything else is data.
            if c == "-" {
                state = .commentEnd
            } else if c == ">" {
                // Incorrectly closed comment (a "-->" with only one dash
                // before it): still ends the comment.
                currentComment.append("-")
                emitComment(currentComment)
                state = .data
            } else {
                currentComment.append("-")
                currentComment.append(c)
                state = .comment
            }
        default:
            break
        }
    }
}