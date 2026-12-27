// The tokenizer's step dispatch and its emit/flush helpers, split from
// Tokenizer.swift (M10 step 2). No behavior change.

import Foundation

extension Tokenizer {
    /// One step of the state machine at code point `c` (consumes it).
    mutating func step(_ c: Character) {
        // The input stream reports control-character-in-input-stream for
        // control code points that are not ASCII whitespace and not NUL
        // (§13.2.3.2). The tokenizer sees the raw input, so it reports
        // them here, once per position (reconsume does not double-report).
        reportInputStreamErrorIfNeeded(c)
        switch state {
        case .data:
            stepData(c)
        case .tagOpen:
            stepTagOpen(c)
        case .endTagOpen:
            stepEndTagOpen(c)
        case .tagName:
            stepTagName(c)
        case .beforeAttributeName:
            stepBeforeAttributeName(c)
        case .attributeName:
            stepAttributeName(c)
        case .beforeAttributeValue:
            stepBeforeAttributeValue(c)
        case .attributeValueDoubleQuoted:
            stepAttributeValueDoubleQuoted(c)
        case .attributeValueSingleQuoted:
            stepAttributeValueSingleQuoted(c)
        case .attributeValueUnquoted:
            stepAttributeValueUnquoted(c)
        case .afterAttributeValueQuoted:
            stepAfterAttributeValueQuoted(c)
        case .selfClosingStartTag:
            stepSelfClosingStartTag(c)
        case .bogusComment:
            stepBogusComment(c)
        case .doctype:
            stepDoctype(c)
        case .beforeDoctypeName:
            stepBeforeDoctypeName(c)
        case .doctypeName:
            stepDoctypeName(c)
        case .afterDoctypeName:
            stepAfterDoctypeName(c)
        case .afterDoctypePublicKeyword:
            stepAfterDoctypePublicKeyword(c)
        case .afterDoctypeSystemKeyword:
            stepAfterDoctypeSystemKeyword(c)
        case .beforeDoctypePublicIdentifier:
            stepBeforeDoctypePublicIdentifier(c)
        case .doctypePublicIdentifierDoubleQuoted:
            stepDoctypePublicIdentifierDoubleQuoted(c)
        case .doctypePublicIdentifierSingleQuoted:
            stepDoctypePublicIdentifierSingleQuoted(c)
        case .afterDoctypePublicIdentifier:
            stepAfterDoctypePublicIdentifier(c)
        case .betweenDoctypePublicAndSystemIdentifiers:
            stepBetweenDoctypePublicAndSystemIdentifiers(c)
        case .beforeDoctypeSystemIdentifier:
            stepBeforeDoctypeSystemIdentifier(c)
        case .doctypeSystemIdentifierDoubleQuoted:
            stepDoctypeSystemIdentifierDoubleQuoted(c)
        case .doctypeSystemIdentifierSingleQuoted:
            stepDoctypeSystemIdentifierSingleQuoted(c)
        case .afterDoctypeSystemIdentifier:
            stepAfterDoctypeSystemIdentifier(c)
        case .bogusDoctype:
            stepBogusDoctype(c)
        case .commentStart, .commentStartDash, .comment, .commentEnd, .commentEndDash, .commentEndBang:
            stepComment(c)
        case .endTagSkipToClose:
            // Everything until ">" is ignored (§13.2.5.7's end-tag path).
            stream.consume()
            if c == ">" {
                emitTag()
                state = .data
            }
        case .rcdata, .rawtext:
            stepRcDataRawText(c, rcdata: state == .rcdata)
        case .rcdataLessThanSign:
            stepRcDataLikeLessThanSign(c, rcdata: true)
        case .rcdataEndTagOpen:
            stepRcDataLikeEndTagOpen(c, rcdata: true)
        case .rcdataEndTagName:
            stepRcDataLikeEndTagName(c, rcdata: true)
        case .rawtextLessThanSign:
            stepRcDataLikeLessThanSign(c, rcdata: false)
        case .rawtextEndTagOpen:
            stepRcDataLikeEndTagOpen(c, rcdata: false)
        case .rawtextEndTagName:
            stepRcDataLikeEndTagName(c, rcdata: false)
        case .characterReferenceInData:
            stepCharacterReferenceInData(c)
        case .scriptData:
            stepScriptData(c)
        case .scriptDataLessThanSign:
            stepScriptDataLikeLessThanSign(c)
        case .scriptDataEndTagOpen:
            stepScriptDataLikeEndTagOpen(c)
        case .scriptDataEndTagName:
            stepScriptDataLikeEndTagName(c)
        case .scriptDataEscapeStart:
            stepScriptDataEscapeStart(c)
        case .scriptDataEscapeStartDash:
            stepScriptDataEscapeStartDash(c)
        case .scriptDataEscaped:
            stepScriptDataEscaped(c)
        case .scriptDataEscapedDash, .scriptDataEscapedDashDash:
            stepScriptDataEscapedDash(c, doubleDash: state == .scriptDataEscapedDashDash)
        case .scriptDataEscapedLessThanSign:
            stepScriptDataEscapedLessThanSign(c)
        case .scriptDataEscapedEndTagOpen:
            stepScriptDataEscapedEndTagOpen(c)
        case .scriptDataEscapedEndTagName:
            stepScriptDataEscapedEndTagName(c)
        case .scriptDataDoubleEscapeStart:
            stepScriptDataDoubleEscapeStart(c)
        case .scriptDataDoubleEscaped:
            stepScriptDataDoubleEscaped(c)
        case .scriptDataDoubleEscapedDash, .scriptDataDoubleEscapedDashDash:
            stepScriptDataDoubleEscapedDash(c, doubleDash: state == .scriptDataDoubleEscapedDashDash)
        case .scriptDataDoubleEscapedLessThanSign:
            stepScriptDataDoubleEscapedLessThanSign(c)
        case .scriptDataDoubleEscapeEnd:
            stepScriptDataDoubleEscapeEnd(c)
        case .plaintext:
            // The PLAINTEXT state (§13.2.5.5): every character is text
            // until EOF; a NUL becomes U+FFFD.
            stream.consume()
            if c == "\u{00}" {
                currentText.append("\u{FFFD}")
            } else {
                currentText.append(c)
            }
        case .cdataSection:
            stepCDataSection(c)
        case .cdataSectionBracket:
            stepCDataSectionBracket(c)
        case .cdataSectionEnd:
            stepCDataSectionEnd(c)
        case .processingInstructionOpen:
            stepProcessingInstructionOpen(c)
        case .processingInstructionTarget:
            stepProcessingInstructionTarget(c)
        case .processingInstructionData:
            stepProcessingInstructionData(c)
        case .processingInstructionQuestionable:
            stepProcessingInstructionQuestionable(c)
        }
    }

    // MARK: - Data state (§13.2.5.5)

    mutating func stepData(_ c: Character) {
        stream.consume()
        switch c {
        case "<":
            flushText()
            state = .tagOpen
        case "&":
            flushText()
            state = .characterReferenceInData
        case "\u{00}":
            // The data state keeps a NUL but reports the parse error.
            recordError("unexpected-null-character")
            currentText.append(c)
        default:
            currentText.append(c)
        }
    }

    mutating func flushText() {
        if !currentText.isEmpty {
            tokens.append(.character(currentText))
            currentText = ""
        }
    }

    // MARK: - Emit helpers

    mutating func emitTag() {
        didSwitchContentModelState = false
        if currentTagName.isEmpty {
            // "<>" or similar: emit "<" as text (the spec's data state
            // handles "<>" by emitting "<" and then ">" as text).
            emitText("<")
            return
        }
        if isEndTag {
            // End tags carry no attributes; any parsed ones are ignored
            // (a parse error the tree builder reports).
            tokens.append(.endTag(name: currentTagName))
            // Leave foreign content when an <svg> or <math> end tag is seen
            // (§13.2.5.10's foreign-content depth).
            if (currentTagName == "svg" || currentTagName == "math"),
               foreignContentDepth > 0 {
                foreignContentDepth -= 1
            }
        } else {
            // An "image" start tag is adjusted to "img" (§13.2.5.7's tag
            // name state: "if the tag name is image, this is a parse error;
            // change it to img").
            var tagName = currentTagName
            if tagName == "image" {
                recordError("image-tag-adjusted-to-img")
                tagName = "img"
            }
            tokens.append(.startTag(name: tagName, attributes: currentAttributes,
                                    selfClosing: isSelfClosing))
            lastEmittedStartTagName = tagName
            // Track the foreign-content depth for the CDATA-in-foreign-content
            // rule (§13.2.5.10): an <svg> or <math> start tag enters foreign
            // content; its end tag leaves it.
            if (tagName == "svg" || tagName == "math"), !isSelfClosing {
                foreignContentDepth += 1
            }
            // Switch to the content-model state (§13.2.5.4's "the
            // appropriate end tag token"): a non-self-closing script, style,
            // or other rawtext/RCDATA element switches the tokenizer out of
            // the data state.
            if !isSelfClosing {
                switch currentTagName {
                case "script":
                    state = .scriptData
                    didSwitchContentModelState = true
                case "style", "xmp", "iframe", "noembed", "noframes":
                    state = .rawtext
                    didSwitchContentModelState = true
                case "textarea", "title":
                    state = .rcdata
                    didSwitchContentModelState = true
                case "plaintext":
                    // The PLAINTEXT state (§13.2.5.5): every character is
                    // text until EOF; there is no way to switch back.
                    state = .plaintext
                    didSwitchContentModelState = true
                default:
                    break
                }
            }
        }
        currentTagName = ""
        currentAttributes = []
        isSelfClosing = false
        isEndTag = false
    }

    mutating func emitComment(_ data: String) {
        tokens.append(.comment(data))
        currentComment = ""
    }

    mutating func emitText(_ text: String) {
        tokens.append(.character(text))
    }

    mutating func emitDoctype(name: String?, publicIdentifier: String?,
                              systemIdentifier: String?, correct: Bool) {
        tokens.append(.doctype(name: name, publicIdentifier: publicIdentifier,
                               systemIdentifier: systemIdentifier, correct: correct))
    }
}
