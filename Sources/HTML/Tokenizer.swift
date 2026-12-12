// The tokenizer (§13.2.5 of the HTML Standard): the state machine that
// turns the input stream into tokens. Each state is a function of the
// current code point, exactly as the spec's steps order them. This file
// holds the state machine's core, its input stream, and its dispatch;
// the states live in TokenizerStates.swift.

/// The tokenizer's input stream (§13.2.3's preprocessing already applied:
/// newlines normalized, controls replaced).
struct InputStream {
    private var chars: [Character]
    private var position: Int = 0
    /// The 1-based line and column of the current position. The spec
    /// tracks these as the parser walks the input; a line feed resets the
    /// column.
    private var line = 1
    private var column = 1

    init(_ string: String) {
        chars = Array(string)
    }

    var current: Character? {
        position < chars.count ? chars[position] : nil
    }

    /// The 1-based line of the current position.
    var currentLine: Int { line }
    /// The 1-based column of the current position.
    var currentColumn: Int { column }
    /// The 0-based position of the current character (for deduplicating
    /// input-stream errors across a reconsume).
    var currentPosition: Int { position }

    @discardableResult
    mutating func consume() -> Character? {
        guard position < chars.count else { return nil }
        let c = chars[position]
        position += 1
        if c == "\n" {
            line += 1
            column = 1
        } else {
            column += 1
        }
        return c
    }

    func peek(_ n: Int = 0) -> Character? {
        let i = position + n
        return i < chars.count ? chars[i] : nil
    }

    /// Advance the position by `n` code points (clamped to the end),
    /// updating the line and column.
    mutating func advance(by n: Int) {
        for _ in 0..<n where position < chars.count {
            _ = consume()
        }
    }

    /// Step the position back by one code point (the spec's "reconsume":
    /// the character was consumed but must be reprocessed by the next
    /// state). Clamped so it never goes before the start.
    mutating func reconsume() {
        if position > 0 { position -= 1 }
    }

    var isEOF: Bool { position >= chars.count }
}

/// The tokenizer's states (§13.2.5.5 through §13.2.5.78), named as the
/// spec names them.
enum TokenizerState: Equatable {
    case data
    case characterReferenceInData
    case rcdata
    case rawtext
    case scriptData
    case plaintext
    /// The CDATA section states (§13.2.5.69–§13.2.5.71): text until
    /// "]]>", for foreign content.
    case cdataSection
    case cdataSectionBracket
    case cdataSectionEnd
    /// The processing instruction states (§13.2.5.73–§13.2.5.76): "<?"
    /// produces a processing instruction token with a target and data.
    case processingInstructionOpen
    case processingInstructionTarget
    case processingInstructionData
    case processingInstructionQuestionable
    case tagOpen
    case endTagOpen
    case tagName
    case beforeAttributeName
    case attributeName
    case beforeAttributeValue
    case attributeValueDoubleQuoted
    case attributeValueSingleQuoted
    case attributeValueUnquoted
    case afterAttributeValueQuoted
    case selfClosingStartTag
    case bogusComment
    case doctype
    case beforeDoctypeName
    case doctypeName
    case afterDoctypeName
    case afterDoctypePublicKeyword
    case afterDoctypeSystemKeyword
    case beforeDoctypePublicIdentifier
    case doctypePublicIdentifierDoubleQuoted
    case doctypePublicIdentifierSingleQuoted
    case afterDoctypePublicIdentifier
    case betweenDoctypePublicAndSystemIdentifiers
    case beforeDoctypeSystemIdentifier
    case doctypeSystemIdentifierDoubleQuoted
    case doctypeSystemIdentifierSingleQuoted
    case afterDoctypeSystemIdentifier
    case commentStart
    case commentStartDash
    case comment
    case commentEnd
    case commentEndDash
    /// The end tag's skip-to-close state: everything until ">" is ignored
    /// (§13.2.5.7's end-tag path; the spec's "after attribute name" state
    /// reached without attributes).
    case endTagSkipToClose
    /// The comment end bang state (§13.2.5.52): a "!" inside a comment's
    /// end sequence.
    case commentEndBang
    /// The script data states (§13.2.5.4, §13.2.5.15–§13.2.5.31): text
    /// until "</script", with the HTML-comment-like escape and
    /// double-escape substates. The base `scriptData` state is declared
    /// above with the other content-model states.
    case scriptDataLessThanSign
    case scriptDataEndTagOpen
    case scriptDataEndTagName
    case scriptDataEscapeStart
    case scriptDataEscapeStartDash
    case scriptDataEscaped
    case scriptDataEscapedDash
    case scriptDataEscapedDashDash
    case scriptDataEscapedLessThanSign
    case scriptDataEscapedEndTagOpen
    case scriptDataEscapedEndTagName
    case scriptDataDoubleEscapeStart
    case scriptDataDoubleEscaped
    case scriptDataDoubleEscapedDash
    case scriptDataDoubleEscapedDashDash
    case scriptDataDoubleEscapedLessThanSign
    case scriptDataDoubleEscapeEnd
    /// The RCDATA and RAWTEXT content-model states (§13.2.5.2–§13.2.5.14):
    /// text until a "</" that names the element currently open.
    case rcdataLessThanSign
    case rcdataEndTagOpen
    case rcdataEndTagName
    case rawtextLessThanSign
    case rawtextEndTagOpen
    case rawtextEndTagName
}

/// The tokenizer: the state machine and its output.
struct Tokenizer {
    var stream: InputStream
    var state: TokenizerState = .data
    var tokens: [Token] = []
    // Token being built.
    var currentTagName: String = ""
    var currentAttributes: [Attribute] = []
    var currentAttribute: Attribute? = nil
    var currentText: String = ""
    var currentComment: String = ""
    var doctypeName: String? = nil
    var doctypePublic: String? = nil
    var doctypeSystem: String? = nil
    var doctypeCorrect = true
    var isSelfClosing = false
    /// Whether the current tag token is an end tag (§13.2.5.4 sets it).
    var isEndTag = false
    /// The name of the last start tag the tokenizer emitted, for the
    /// "appropriate end tag token" check (§13.2.5.11).
    var lastEmittedStartTagName: String = ""
    /// The end tag name buffered during the RCDATA/RAWTEXT end tag name
    /// state.
    var rcdataEndTagBuffer: String = ""
    /// Whether the buffered end tag name matches the last start tag.
    var rcdataEndTagIsAppropriate = false
    /// The end tag name the skip-to-close state is closing.
    var currentEndTagSkipName: String = ""
    /// The temporary buffer the script data states use for the end tag
    /// name and the double-escape "script" check (§13.2.5.15–§13.2.5.31).
    var scriptTempBuffer: String = ""
    /// The end tag name buffered during the script data end tag name
    /// states.
    var scriptEndTagName: String = ""
    /// The script end tag name with its original case, for emitting the
    /// "</name" as text when the name is not "script" (§13.2.5.17).
    var scriptEndTagNameOriginal: String = ""
    /// The name matched by the last `matchNamedReference` call, and its
    /// length, for the attribute rule's semicolon check.
    var namedReferenceName: String = ""
    var namedReferenceNameLength: Int = 0
    /// Whether the last `matchNamedReference` match ended with a semicolon.
    var namedReferenceHadSemicolon = false
    /// The processing instruction's target and data.
    var piTarget: String = ""
    var piData: String = ""
    /// Set by emitTag when it switches to a content-model state, so the
    /// caller does not override it with the data state.
    var didSwitchContentModelState = false
    /// The parse errors collected so far, each with its spec code and the
    /// 1-based line and column where it was detected (§13.2.5's parse
    /// errors).
    var errors: [ParseError] = []

    /// Record a parse error at the current position.
    mutating func recordError(_ code: String) {
        errors.append(ParseError(code: code, line: stream.currentLine,
                                column: stream.currentColumn))
    }

    /// The stream position of the last input-stream error reported, so a
    /// reconsume does not report the same position twice.
    var lastInputStreamErrorPosition = -1

    /// Report the input stream's control-character and noncharacter parse
    /// errors (§13.2.3.2) for the code point about to be consumed, once
    /// per position.
    mutating func reportInputStreamErrorIfNeeded(_ c: Character) {
        let position = stream.currentPosition
        if position == lastInputStreamErrorPosition { return }
        let v = c.unicodeScalars.first!.value
        // A control that is not ASCII whitespace (tab, LF, FF, CR, space)
        // and not NUL.
        let isControlNotWhitespaceNotNUL =
            (v < 0x20 && v != 0x00 && v != 0x09 && v != 0x0A && v != 0x0C && v != 0x0D)
            || (v >= 0x7F && v <= 0x9F)
        if isControlNotWhitespaceNotNUL {
            lastInputStreamErrorPosition = position
            recordError("control-character-in-input-stream")
            return
        }
        // A noncharacter (a parse error, kept as-is).
        if NumericCharacterReferences.isNoncharacter(v) {
            lastInputStreamErrorPosition = position
            recordError("noncharacter-in-input-stream")
        }
    }

    init(_ string: String) {
        stream = InputStream(string)
    }

    /// Create a tokenizer that starts in `state`, as the conformance
    /// tests' `initialStates` require.
    init(_ string: String, startState: TokenizerState,
          lastStartTag: String? = nil) {
        stream = InputStream(string)
        state = startState
        lastEmittedStartTagName = lastStartTag ?? ""
    }

    /// Tokenize the whole input.
    mutating func tokenize() -> [Token] {
        while !stream.isEOF {
            step(stream.current!)
        }
        flushAtEOF()
        return mergeCharacters(tokens)
    }

    /// Tokenize and return both the tokens and the parse errors.
    mutating func tokenizeWithErrors() -> ([Token], [ParseError]) {
        let tokens = tokenize()
        return (tokens, errors)
    }

    /// End of input: flush any buffered RCDATA/RAWTEXT end tag as text
    /// (§13.2.5.11's EOF entry) and any open character token.
    mutating func flushAtEOF() {
        switch state {
        case .rcdataEndTagName, .rawtextEndTagName:
            // The end tag never reached ">": emit the buffer as text.
            currentText.append("<")
            currentText.append("/")
            currentText.append(contentsOf: rcdataEndTagBuffer)
            rcdataEndTagBuffer = ""
        case .rcdataEndTagOpen, .rawtextEndTagOpen:
            // "</" with no name: emit "<" and "/".
            currentText.append("<")
            currentText.append("/")
        case .rcdataLessThanSign, .rawtextLessThanSign:
            currentText.append("<")
        case .characterReferenceInData:
            // An unterminated "&": emit it as text.
            currentText.append("&")
            flushText()
        case .tagOpen:
            // A lone "<": emit it as text.
            recordError("eof-before-tag-name")
            currentText.append("<")
            flushText()
        case .endTagOpen:
            // A lone "</": emit it as text.
            recordError("eof-before-tag-name")
            currentText.append("<")
            currentText.append("/")
            flushText()
        case .tagName, .beforeAttributeName, .attributeName,
             .beforeAttributeValue, .attributeValueDoubleQuoted,
             .attributeValueSingleQuoted, .attributeValueUnquoted,
             .afterAttributeValueQuoted, .selfClosingStartTag:
            // An unclosed tag (§13.2.5's EOF): an eof-in-tag parse error;
            // the incomplete tag is discarded (not emitted), and an
            // end-of-file token is emitted.
            recordError("eof-in-tag")
            if case .tagName = state {
                recordError("eof-in-tag-name")
            }
            currentAttribute = nil
        case .bogusComment:
            // An unclosed bogus comment: emit it without an error (the
            // bogus comment state's EOF entry has no parse error).
            emitComment(currentComment)
        case .comment, .commentStart, .commentStartDash,
             .commentEnd, .commentEndDash, .commentEndBang:
            // An unclosed comment: eof-in-comment parse error, emit what
            // was collected.
            recordError("eof-in-comment")
            emitComment(currentComment)
        case .doctype, .beforeDoctypeName, .doctypeName, .afterDoctypeName,
             .afterDoctypePublicKeyword, .afterDoctypeSystemKeyword,
             .beforeDoctypePublicIdentifier, .doctypePublicIdentifierDoubleQuoted,
             .doctypePublicIdentifierSingleQuoted, .afterDoctypePublicIdentifier,
             .betweenDoctypePublicAndSystemIdentifiers, .beforeDoctypeSystemIdentifier,
             .doctypeSystemIdentifierDoubleQuoted, .doctypeSystemIdentifierSingleQuoted,
             .afterDoctypeSystemIdentifier:
            // An unclosed doctype: eof-in-doctype parse error, emit it as
            // incorrect.
            recordError("eof-in-doctype")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
        case .cdataSection, .cdataSectionBracket, .cdataSectionEnd:
            // An unclosed CDATA section: eof-in-cdata parse error.
            recordError("eof-in-cdata")
        case .processingInstructionOpen, .processingInstructionTarget,
             .processingInstructionData, .processingInstructionQuestionable:
            // An unclosed processing instruction: eof-in-processing-instruction
            // parse error; the spec emits an end-of-file token (no comment
            // or PI token), so record the error and emit nothing.
            recordError("eof-in-processing-instruction")
        case .scriptDataEscaped, .scriptDataEscapedDash, .scriptDataEscapedDashDash,
             .scriptDataDoubleEscaped, .scriptDataDoubleEscapedDash,
             .scriptDataDoubleEscapedDashDash:
            // An unclosed script HTML comment: eof-in-script-html-comment-like-text
            // parse error. Only the states that hold comment-like text fire
            // this; the end-tag states are a different path.
            recordError("eof-in-script-html-comment-like-text")
        case .scriptDataEndTagOpen:
            // EOF in the script data end tag open state: emit the "<" and
            // "/" as text (§13.2.5.16's EOF).
            emitText("<")
            emitText("/")
        case .scriptDataLessThanSign:
            // EOF in the script data less-than sign state: emit the "<" as
            // text (§13.2.5.15's EOF).
            emitText("<")
        case .scriptDataEndTagName:
            // EOF in the script data end tag name state: the name is not a
            // complete "</script>", so emit the "<", "/", and name as text
            // with its original case (§13.2.5.17's EOF).
            emitText("<")
            emitText("/")
            emitText(scriptEndTagNameOriginal)
            scriptEndTagName = ""
            scriptEndTagNameOriginal = ""
        case .scriptDataEscapedLessThanSign:
            // EOF in the script data escaped less-than sign state: the "<"
            // was not emitted on the transition, so emit it here
            // (§13.2.5.23's EOF). The double escaped less-than sign state
            // already emits its "<", so it is not listed.
            emitText("<")
        case .scriptDataEscapedEndTagOpen:
            // EOF in the script data escaped end tag open state: emit the
            // "<" and "/" as text (§13.2.5.24's EOF).
            emitText("<")
            emitText("/")
        case .scriptDataEscapedEndTagName:
            // EOF in the script data escaped end tag name state: emit the
            // "<", "/", and name as text (§13.2.5.25's EOF).
            emitText("<")
            emitText("/")
            emitText(scriptEndTagNameOriginal)
            scriptEndTagName = ""
            scriptEndTagNameOriginal = ""
        default:
            break
        }
        flushText()
    }

    /// Merge adjacent character tokens into one, as html5lib's output does
    /// (the spec emits "<" and ">" separately for "<>"; the test suite
    /// expects them combined).
    func mergeCharacters(_ tokens: [Token]) -> [Token] {
        var out: [Token] = []
        for token in tokens {
            if case let .character(text) = token, case let .character(prev)? = out.last {
                out[out.count - 1] = .character(prev + text)
            } else {
                out.append(token)
            }
        }
        return out
    }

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