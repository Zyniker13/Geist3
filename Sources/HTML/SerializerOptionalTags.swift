// The serializer's optional-tag omission (§13.3, the html5lib serializer's
// rules), split from Serializer.swift (M10 step 2). No behavior change.

import Foundation

extension Serializer {
    /// Whether an optional start tag is omitted (§13.3's optional-tag
    /// omission, the html5lib serializer's rules). The html, head, and body
    /// start tags are omitted in the contexts listed here; a start tag with
    /// attributes is never omitted.
    func shouldOmitStartTag(_ name: String, attrs: [SerializerAttribute], next: SerializerToken?, prev: SerializerToken?) -> Bool {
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
            // or the head's own end tag (an empty head serializes to nothing).
            // Keep it at the end of the input and before any other end tag.
            switch next {
            case .startTag, .emptyTag: return true
            case .endTag(let name): return name == "head"
            case nil: return false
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
        case "colgroup", "tbody", "tfoot", "thead":
            // Omit the colgroup/tbody/tfoot/thead start tag when it is the
            // first of its kind in the table — that is, when the previous
            // token is the table's start tag. (The html5lib serializer omits
            // the first table section's start tag.)
            if case .startTag(let prevName, _) = prev, prevName == "table" {
                return true
            }
            return false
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
}
