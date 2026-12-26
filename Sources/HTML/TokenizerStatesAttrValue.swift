// The tokenizer's attribute value states and the self-closing start tag state (§13.2.5.9), split from TokenizerStates.swift (M10 step 2). No behavior change.

import Foundation

extension Tokenizer {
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

}
