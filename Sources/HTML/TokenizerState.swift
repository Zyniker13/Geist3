// The tokenizer's states (§13.2.5.5 through §13.2.5.78), named as the spec
// names them. Split from Tokenizer.swift (M10 step 2). No behavior change.

import Foundation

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
    case bogusDoctype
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
