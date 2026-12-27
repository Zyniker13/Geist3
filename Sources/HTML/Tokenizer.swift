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
    /// The foreign-content depth (§13.2.5.10's "[CDATA[" rule checks whether
    /// the adjusted current node is in a foreign namespace): incremented when
    /// the tokenizer emits an `<svg>` or `<math>` start tag and decremented
    /// when its end tag is emitted, so a `<![CDATA[` inside foreign content
    /// can switch to the CDATA section state.
    var foreignContentDepth = 0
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
             .afterDoctypeSystemIdentifier, .bogusDoctype:
            // An unclosed doctype: eof-in-doctype parse error, emit it as
            // incorrect.
            recordError("eof-in-doctype")
            emitDoctype(name: doctypeName, publicIdentifier: doctypePublic,
                        systemIdentifier: doctypeSystem, correct: false)
        case .cdataSection, .cdataSectionBracket, .cdataSectionEnd:
            // An unclosed CDATA section: eof-in-cdata parse error. The
            // brackets already consumed by the bracket and end states are
            // emitted as text (html5lib's behavior; the spec is silent on
            // the EOF of these two states).
            recordError("eof-in-cdata")
            if case .cdataSectionBracket = state {
                currentText.append("]")
            } else if case .cdataSectionEnd = state {
                currentText.append("]]")
            }
            flushText()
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

}