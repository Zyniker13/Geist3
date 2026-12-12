// The HTML fragment serialization algorithm (§13.3), as the html5lib
// serializer implements it with the options the conformance tests use. The
// serializer takes a stream of tokens and produces an HTML string.

import Foundation

/// The serializer options (§13.3 and the html5lib serializer's options).
public struct SerializerOptions: Sendable, Equatable {
    /// The character used to quote attribute values: `"`, `'`, or nil to
    /// choose automatically (the `quote_char` option; nil means "auto").
    public var quoteChar: Character?
    /// Whether to always quote attribute values (`quote_attr_values`):
    /// true always quotes, false never quotes when safe, nil chooses
    /// automatically.
    public var quoteAttrValues: Bool?
    /// Whether to add a trailing solidus to void elements
    /// (`use_trailing_solidus`).
    public var useTrailingSolidus: Bool
    /// Whether to minimize boolean attributes (`minimize_boolean_attributes`):
    /// when true, a boolean attribute is written as just its name.
    public var minimizeBooleanAttributes: Bool
    /// Whether to escape `<` and `>` in attribute values
    /// (`escape_lt_in_attrs`).
    public var escapeLtInAttrs: Bool
    /// Whether to escape `<`, `>`, and `&` in RCDATA elements like script
    /// (`escape_rcdata`).
    public var escapeRcdata: Bool
    /// Whether to strip leading and trailing whitespace from text outside
    /// `<pre>`, `<textarea>`, and `<script>` (`strip_whitespace`).
    public var stripWhitespace: Bool
    /// Whether to inject a meta charset element (`inject_meta_charset`).
    public var injectMetaCharset: Bool
    /// The encoding for the injected meta charset (`encoding`).
    public var encoding: String?

    public init(quoteChar: Character? = nil,
                quoteAttrValues: Bool? = nil,
                useTrailingSolidus: Bool = false,
                minimizeBooleanAttributes: Bool = true,
                escapeLtInAttrs: Bool = false,
                escapeRcdata: Bool = false,
                stripWhitespace: Bool = false,
                injectMetaCharset: Bool = false,
                encoding: String? = nil) {
        self.quoteChar = quoteChar
        self.quoteAttrValues = quoteAttrValues
        self.useTrailingSolidus = useTrailingSolidus
        self.minimizeBooleanAttributes = minimizeBooleanAttributes
        self.escapeLtInAttrs = escapeLtInAttrs
        self.escapeRcdata = escapeRcdata
        self.stripWhitespace = stripWhitespace
        self.injectMetaCharset = injectMetaCharset
        self.encoding = encoding
    }

    /// The default options: no escaping beyond the mandatory, auto quoting,
    /// minimized boolean attributes.
    public static let `default` = SerializerOptions()
}

/// A token in the html5lib serializer's input stream.
public enum SerializerToken: Sendable, Equatable {
    case startTag(name: String, attributes: [SerializerAttribute])
    case endTag(name: String)
    case emptyTag(name: String, attributes: [SerializerAttribute])
    case characters(String)
    case comment(String)
    case doctype(name: String?, publicIdentifier: String?, systemIdentifier: String?)
}

/// An attribute of a serializer token.
public struct SerializerAttribute: Sendable, Equatable {
    public var name: String
    public var value: String
    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

/// The HTML fragment serializer (§13.3, the html5lib serializer with options).
public struct Serializer: Sendable {
    public var options: SerializerOptions

    public init(options: SerializerOptions = .default) {
        self.options = options
    }

    /// The HTML void elements (§13.3's "void elements"), which serialize as
    /// `<name ...>` with no end tag.
    static let voidElements: Set<String> = [
        "area", "base", "basefont", "bgsound", "br", "col", "embed", "frame",
        "hr", "img", "input", "keygen", "link", "meta", "param", "source",
        "track", "wbr",
    ]

    /// The RCDATA elements whose text is escaped when `escape_rcdata` is set.
    static let rcdataElements: Set<String> = ["script", "style", "xmp", "iframe", "noembed", "noframes"]

    /// The elements whose text is not whitespace-stripped.
    static let noStripElements: Set<String> = ["pre", "textarea"]

    /// Serialize a token stream to an HTML string.
    public func serialize(_ tokens: [SerializerToken]) -> String {
        var out = ""
        var lastWasTag = false
        // Whether the current position is inside an RCDATA element (script,
        // style, and the others), whose character data is escaped only when
        // escape_rcdata is set.
        var inRcdata = false
        // The nesting depth of the elements whose text is not whitespace-
        // stripped (pre, textarea, and the RCDATA elements). Whitespace is
        // stripped only when this is zero, so a pre or textarea disables
        // stripping for all of its descendants.
        var noStripDepth = 0
        var i = 0
        while i < tokens.count {
            let token = tokens[i]
            // The next token, for the optional-tag omission lookahead.
            let next: SerializerToken? = i + 1 < tokens.count ? tokens[i + 1] : nil
            switch token {
            case .startTag(let name, let attrs):
                // Omit optional start tags (§13.3's optional-tag omission):
                // the html, head, and body start tags are omitted in the
                // contexts the html5lib serializer omits them.
                if shouldOmitStartTag(name, attrs: attrs, next: next) {
                    i += 1
                    continue
                }
                if noStripDepth == 0, options.stripWhitespace, lastWasTag {
                    out = stripTrailing(out)
                }
                out += serializeStartTag(name, attrs)
                lastWasTag = true
                inRcdata = Self.rcdataElements.contains(name)
                // Whitespace is not stripped inside pre, textarea, or the
                // RCDATA elements, nor in any of their descendants.
                if Self.noStripElements.contains(name) || Self.rcdataElements.contains(name) {
                    noStripDepth += 1
                }
            case .endTag(let name):
                // Omit optional end tags: the head and body end tags are
                // omitted in the contexts the html5lib serializer omits them.
                if shouldOmitEndTag(name, next: next) {
                    i += 1
                    continue
                }
                if noStripDepth == 0, options.stripWhitespace {
                    out = stripTrailing(out)
                }
                out += "</\(name)>"
                lastWasTag = true
                if Self.noStripElements.contains(name) || Self.rcdataElements.contains(name) {
                    noStripDepth = max(0, noStripDepth - 1)
                }
                inRcdata = false
            case .emptyTag(let name, let attrs):
                if noStripDepth == 0, options.stripWhitespace, lastWasTag {
                    out = stripTrailing(out)
                }
                out += serializeEmptyTag(name, attrs)
                lastWasTag = true
            case .characters(let text):
                var t = text
                if options.stripWhitespace, noStripDepth == 0 {
                    t = stripWhitespaceText(t)
                }
                // Character data escapes &, <, and > except inside an RCDATA
                // element when escape_rcdata is off.
                if inRcdata && !options.escapeRcdata {
                    out += t
                } else {
                    out += escapeCharacterData(t)
                }
                lastWasTag = false
            case .comment(let data):
                out += "<!--\(data)-->"
                lastWasTag = true
            case .doctype(let name, let pub, let sys):
                out += serializeDoctype(name, pub, sys)
                lastWasTag = true
            }
            i += 1
        }
        return out
    }

    /// Whether an optional start tag is omitted (§13.3's optional-tag
    /// omission, the html5lib serializer's rules). The html, head, and body
    /// start tags are omitted in the contexts listed here; a start tag with
    /// attributes is never omitted.
    func shouldOmitStartTag(_ name: String, attrs: [SerializerAttribute], next: SerializerToken?) -> Bool {
        // A start tag with attributes is always kept.
        if !attrs.isEmpty { return false }
        switch name {
        case "html":
            // Omit the html start tag unless the next token is a comment or a
            // character token with leading whitespace.
            switch next {
            case .comment: return false
            case .characters(let text):
                return !hasLeadingWhitespace(text)
            default: return true
            }
        case "head":
            // Omit the head start tag before a start tag, an empty-tag token,
            // or the end of the input; keep it otherwise.
            switch next {
            case .startTag, .emptyTag, nil: return true
            default: return false
            }
        case "body":
            // Omit the body start tag before plain character data, a start
            // tag, an end tag, an empty-tag token, or the end of the input;
            // keep it before a comment or whitespace-leading character data.
            switch next {
            case .comment: return false
            case .characters(let text):
                return !hasLeadingWhitespace(text)
            default: return true
            }
        default:
            return false
        }
    }

    /// Whether an optional end tag is omitted (§13.3's optional-tag omission,
    /// the html5lib serializer's rules). The head and body end tags are
    /// omitted before plain character data, a start tag, an end tag, an
    /// empty-tag token, or the end of the input; kept before a comment or
    /// whitespace-leading character data.
    func shouldOmitEndTag(_ name: String, next: SerializerToken?) -> Bool {
        switch name {
        case "html", "head", "body":
            switch next {
            case .comment: return false
            case .characters(let text):
                return !hasLeadingWhitespace(text)
            default: return true
            }
        case "li":
            // The li end tag is omitted before an li start tag, any end tag,
            // or the end of the input.
            switch next {
            case .startTag(let n, _) where n == "li": return true
            case .endTag: return true
            case nil: return true
            default: return false
            }
        case "dt":
            // The dt end tag is omitted before a dt or dd start tag.
            switch next {
            case .startTag(let n, _) where n == "dt" || n == "dd": return true
            default: return false
            }
        case "dd":
            // The dd end tag is omitted before a dd or dt start tag, any end
            // tag, or the end of the input.
            switch next {
            case .startTag(let n, _) where n == "dd" || n == "dt": return true
            case .endTag: return true
            case nil: return true
            default: return false
            }
        case "p":
            // The p end tag is omitted before a block-level start tag (the p
            // cannot contain it, so the p is implicitly closed), before an
            // empty-tag token, any end tag, or the end of the input.
            if case .startTag(let n, _) = next, Self.blockElements.contains(n) {
                return true
            }
            switch next {
            case .emptyTag, .endTag, nil: return true
            default: return false
            }
        case "optgroup":
            // The optgroup end tag is omitted before an optgroup start tag,
            // any end tag, or the end of the input.
            switch next {
            case .startTag(let n, _) where n == "optgroup": return true
            case .endTag, nil: return true
            default: return false
            }
        case "option":
            // The option end tag is omitted before an optgroup or option start
            // tag, any end tag, or the end of the input.
            switch next {
            case .startTag(let n, _) where n == "optgroup" || n == "option": return true
            case .endTag, nil: return true
            default: return false
            }
        case "colgroup":
            // The colgroup end tag is omitted before plain character data, a
            // non-colgroup start tag, any end tag, or the end of the input.
            switch next {
            case .comment: return false
            case .characters(let text):
                return !hasLeadingWhitespace(text)
            case .startTag(let n, _) where n != "colgroup": return true
            case .endTag, nil: return true
            default: return false
            }
        case "thead":
            // The thead end tag is omitted before a tbody or tfoot start tag.
            switch next {
            case .startTag(let n, _) where n == "tbody" || n == "tfoot": return true
            default: return false
            }
        case "tbody":
            // The tbody end tag is omitted before a tbody or tfoot start tag,
            // any end tag, or the end of the input.
            switch next {
            case .startTag(let n, _) where n == "tbody" || n == "tfoot": return true
            case .endTag, nil: return true
            default: return false
            }
        case "tfoot":
            // The tfoot end tag is omitted before a tbody start tag, any end
            // tag, or the end of the input.
            switch next {
            case .startTag(let n, _) where n == "tbody": return true
            case .endTag, nil: return true
            default: return false
            }
        case "tr":
            // The tr end tag is omitted before an tr start tag, any end tag,
            // or the end of the input.
            switch next {
            case .startTag(let n, _) where n == "tr": return true
            case .endTag, nil: return true
            default: return false
            }
        case "td":
            // The td end tag is omitted before a td or th start tag, any end
            // tag, or the end of the input.
            switch next {
            case .startTag(let n, _) where n == "td" || n == "th": return true
            case .endTag, nil: return true
            default: return false
            }
        case "th":
            // The th end tag is omitted before a td or th start tag, any end
            // tag, or the end of the input.
            switch next {
            case .startTag(let n, _) where n == "td" || n == "th": return true
            case .endTag, nil: return true
            default: return false
            }
        default:
            return false
        }
    }

    /// The block-level elements before which a p end tag is omitted
    /// (§13.3's optional-tag omission, the html5lib serializer's rules).
    static let blockElements: Set<String> = [
        "address", "article", "aside", "blockquote", "datagrid", "dialog",
        "dir", "div", "dl", "fieldset", "footer", "form", "h1", "h2", "h3",
        "h4", "h5", "h6", "header", "menu", "nav", "ol", "p", "pre",
        "section", "table", "ul",
    ]

    /// Whether a character token's text begins with ASCII whitespace.
    func hasLeadingWhitespace(_ text: String) -> Bool {
        guard let first = text.unicodeScalars.first else { return false }
        return first == " " || first == "\t" || first == "\n" || first == "\r" || first == "\u{0C}"
    }

    /// Escape the character data: `&` becomes `&amp;`, `<` becomes `&lt;`,
    /// and `>` becomes `&gt;`.
    private func escapeCharacterData(_ text: String) -> String {
        var s = ""
        for ch in text {
            switch ch {
            case "&": s += "&amp;"
            case "<": s += "&lt;"
            case ">": s += "&gt;"
            default: s.append(ch)
            }
        }
        return s
    }

    private func serializeStartTag(_ name: String, _ attrs: [SerializerAttribute]) -> String {
        var s = "<\(name)"
        s += serializeAttributes(attrs)
        s += ">"
        return s
    }

    private func serializeEmptyTag(_ name: String, _ attrs: [SerializerAttribute]) -> String {
        var s = "<\(name)"
        s += serializeAttributes(attrs)
        if options.useTrailingSolidus {
            s += " /"
        }
        s += ">"
        return s
    }

    private func serializeAttributes(_ attrs: [SerializerAttribute]) -> String {
        var s = ""
        for attr in attrs {
            s += " "
            s += attr.name
            // A boolean attribute with a value equal to its name (or empty)
            // is minimized when minimize_boolean_attributes is set.
            if options.minimizeBooleanAttributes,
               attr.value == attr.name || attr.value.isEmpty {
                // Still need to decide quoting for the empty/value case; the
                // html5lib serializer writes boolean attributes as just the
                // name when the value equals the name.
                if attr.value == attr.name {
                    continue
                }
            }
            s += "="
            s += serializeAttributeValue(attr.value)
        }
        return s
    }

    private func serializeAttributeValue(_ value: String) -> String {
        // Choose the quote character.
        let quote: Character
        let alwaysQuote = options.quoteAttrValues ?? false
        if let qc = options.quoteChar {
            quote = qc
        } else if value.contains("\""), !value.contains("'") {
            quote = "'"
        } else {
            quote = "\""
        }
        if !alwaysQuote && options.quoteChar == nil && options.quoteAttrValues == nil {
            // An empty value is always quoted (an unquoted empty value would
            // be ambiguous). Otherwise, do not quote when the value has no
            // characters that require quoting. The html5lib serializer quotes
            // for =, quotes, whitespace (space, tab, LF, CR, form feed), and
            // >, but not for < or the vertical tab; < and > are escaped
            // instead.
            if value.isEmpty {
                return "\"\""
            }
            if !value.contains(where: { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" || $0 == "\u{0C}" || $0 == "\"" || $0 == "'" || $0 == "=" || $0 == ">" }) {
                return escapeAttributeValue(value, quote: nil)
            }
        }
        return String(quote) + escapeAttributeValue(value, quote: quote) + String(quote)
    }

    private func escapeAttributeValue(_ value: String, quote: Character?) -> String {
        var s = ""
        for ch in value {
            switch ch {
            case "&":
                s += "&amp;"
            case "<":
                s += "&lt;"
            case ">":
                s += "&gt;"
            case "\"" where quote == "\"":
                s += "&quot;"
            case "'" where quote == "'":
                s += "&#39;"
            default:
                s.append(ch)
            }
        }
        return s
    }

    private func serializeDoctype(_ name: String?, _ pub: String?, _ sys: String?) -> String {
        var s = "<!DOCTYPE \(name ?? "")"
        if let pub = pub, !pub.isEmpty {
            s += " PUBLIC \"\(pub)\""
            if let sys = sys, !sys.isEmpty {
                s += " \"\(sys)\""
            }
        } else if let sys = sys, !sys.isEmpty {
            s += " SYSTEM \"\(sys)\""
        }
        s += ">"
        return s
    }

    private func stripWhitespaceText(_ text: String) -> String {
        // strip_whitespace collapses each run of consecutive ASCII whitespace
        // to a single space (the html5lib serializer's behavior): a leading,
        // trailing, or inner whitespace run becomes one space. The text is
        // iterated by Unicode scalar so that the CR LF grapheme cluster is
        // seen as two whitespace scalars.
        func isWS(_ c: Unicode.Scalar) -> Bool {
            c == " " || c == "\t" || c == "\n" || c == "\r" || c == "\u{0C}"
        }
        var result = ""
        var inRun = false
        for scalar in text.unicodeScalars {
            if isWS(scalar) {
                if !inRun {
                    result.append(" ")
                    inRun = true
                }
            } else {
                result.unicodeScalars.append(scalar)
                inRun = false
            }
        }
        return result
    }

    private func stripTrailing(_ s: String) -> String {
        func isWS(_ c: Unicode.Scalar) -> Bool {
            c == " " || c == "\t" || c == "\n" || c == "\r" || c == "\u{0C}"
        }
        var scalars = Array(s.unicodeScalars)
        while let last = scalars.last, isWS(last) { scalars.removeLast() }
        return String(String.UnicodeScalarView(scalars))
    }
}
