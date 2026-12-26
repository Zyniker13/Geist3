// The tokenizer's script data states, part 1 (§13.2.5.15–§13.2.5.26), split from TokenizerStates.swift (M10 step 2). No behavior change.

import Foundation

extension Tokenizer {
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
}
