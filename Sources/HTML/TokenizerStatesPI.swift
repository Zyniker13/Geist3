// The tokenizer's processing instruction and CDATA section states (§13.2.5.69–§13.2.5.76), split from TokenizerStates.swift (M10 step 2). No behavior change.

import Foundation

extension Tokenizer {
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
        // `c` was already consumed above; stepBogusComment consumes its own
        // character, so reconsume `c` for it to reprocess (otherwise it eats
        // the next character). §13.2.5.72's "anything else".
        stream.reconsume()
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

}
