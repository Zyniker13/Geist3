// The tokenizer's output tokens (§13.2.5 of the HTML Standard). Each
// token matches the html5lib-tests' output format: a type name and its
// fields, in the order the tests list them.

/// One tokenizer output token.
public enum Token: Equatable {
    /// A character token: its data (§13.2.5.5's data state and friends).
    case character(String)
    /// A DOCTYPE token: name, public identifier, system identifier, and
    /// whether it is correct (§13.2.5.10).
    case doctype(name: String?, publicIdentifier: String?, systemIdentifier: String?, correct: Bool)
    /// A start tag: name and attributes (§13.2.5.7).
    case startTag(name: String, attributes: [Attribute], selfClosing: Bool)
    /// An end tag: name (§13.2.5.8).
    case endTag(name: String)
    /// A comment token: its data (§13.2.5.11).
    case comment(String)
    /// A processing instruction token: its target and data
    /// (§13.2.5.33–§13.2.5.36).
    case processingInstruction(target: String, data: String)
}