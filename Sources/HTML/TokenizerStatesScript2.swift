// The tokenizer's script data states, part 2 (§13.2.5.27–§13.2.5.31), split from TokenizerStates.swift (M10 step 2). No behavior change.

import Foundation

extension Tokenizer {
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

}
