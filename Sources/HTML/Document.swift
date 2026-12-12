// The document tree (§13.2.6 builds it; §13.3 serializes it). A small value
// type of the parser's own: Document, DocumentType, Element, Text, Comment,
// with parent and child navigation. Elements carry a namespace, a local name,
// and attributes in order, each with its namespace.

/// The namespace of a node or attribute.
public enum Namespace: Hashable, Sendable {
    case html
    case svg
    case mathML
    case xlink
    case xml
    case other(String)
}

/// A node in the document tree.
public indirect enum Node: Sendable {
    case document(Document)
    case documentType(DocumentType)
    case element(Element)
    case text(Text)
    case comment(Comment)
    /// A template's content fragment (§13.2.6.4.11): the template element's
    /// children live in a DocumentFragment reachable as the template's
    /// `content`.
    case documentFragment(DocumentFragment)
}

/// A document fragment: a light container for nodes, used as a template's
/// `content` (§13.2.6.4.11's "the template's content").
public final class DocumentFragment: @unchecked Sendable {
    /// The fragment's children.
    public var children: [Node] = []

    public init() {}
}

/// The root of a parsed document.
public final class Document: @unchecked Sendable {
    /// The children of the document (doctype, elements, comments, text).
    public var children: [Node] = []
    /// The parse errors collected during parsing, with their positions.
    public var errors: [ParseError] = []

    public init() {}

    /// The doctype, if the document has one.
    public var documentType: DocumentType? {
        children.compactMap {
            if case .documentType(let dt) = $0 { return dt } else { return nil }
        }.first
    }

    /// The root element (`<html>`), if present.
    public var rootElement: Element? {
        children.compactMap {
            if case .element(let e) = $0 { return e } else { return nil }
        }.first
    }

    /// The document's text content: the concatenation of every descendant
    /// text node's data (the tree API's text content).
    public var textContent: String {
        rootElement?.textContent ?? ""
    }
}

/// A `<!DOCTYPE>` (§13.2.6.4.3, the before-HTML insertion mode's doctype
/// handling).
public struct DocumentType: Sendable {
    public var name: String
    public var publicID: String?
    public var systemID: String?
    public init(name: String, publicID: String? = nil, systemID: String? = nil) {
        self.name = name
        self.publicID = publicID
        self.systemID = systemID
    }
}

/// An element (§13.2.6 builds the tree).
public final class Element: @unchecked Sendable {
    public var namespace: Namespace
    public var localName: String
    /// The attributes in document order, each with its namespace.
    public var attributes: [Attribute] = []
    public var parent: Node?
    public var children: [Node] = []
    /// A template element's content fragment (§13.2.6.4.11); nil for every
    /// other element.
    public var content: DocumentFragment?

    public init(namespace: Namespace, localName: String) {
        self.namespace = namespace
        self.localName = localName
    }

    /// The attribute with the given name in the HTML namespace, if present.
    public func attribute(_ name: String) -> String? {
        attributes.first { $0.name == name && $0.namespace == .html }?.value
    }

    /// The attribute with the given name in the given namespace, if present
    /// (the tree API's attribute lookup by namespace and name).
    public func attribute(_ name: String, namespace: Namespace) -> String? {
        attributes.first { $0.name == name && $0.namespace == namespace }?.value
    }

    /// The element's text content: the concatenation of every descendant
    /// text node's data (§13.2.6.5.2.5's text handling, exposed as the tree
    /// API's text content).
    public var textContent: String {
        var out = ""
        for child in children {
            if case .text(let t) = child {
                out += t.data
            } else if case .element(let e) = child {
                out += e.textContent
            }
        }
        return out
    }

    /// The element's child elements (those whose node is an element).
    public var childElements: [Element] {
        children.compactMap {
            if case .element(let e) = $0 { return e } else { return nil }
        }
    }

    /// The first child element, if any.
    public var firstElementChild: Element? {
        childElements.first
    }

    /// Every descendant element, in document order (the tree API's
    /// navigation).
    public var descendantElements: [Element] {
        var out: [Element] = []
        for child in childElements {
            out.append(child)
            out.append(contentsOf: child.descendantElements)
        }
        return out
    }

    /// The elements with the given local name among the descendants, in
    /// document order (the tree API's navigation).
    public func elements(withLocalName name: String) -> [Element] {
        descendantElements.filter { $0.localName == name }
    }
}

/// An attribute of an element, with its namespace (§13.2.6.5, adjusting
/// foreign attributes; §13.2.6.5.2, the HTML attribute adjustment).
public struct Attribute: Sendable, Equatable {
    public var namespace: Namespace
    public var name: String
    public var value: String
    public init(namespace: Namespace = .html, name: String, value: String) {
        self.namespace = namespace
        self.name = name
        self.value = value
    }
}

/// A text node (§13.2.6.5.2.5, the "in body" insertion mode's text handling).
public struct Text: Sendable {
    public var data: String
    public init(_ data: String) { self.data = data }
}

/// A comment node (§13.2.6.5.2, comments in body).
public struct Comment: Sendable {
    public var data: String
    public init(_ data: String) { self.data = data }
}

/// A parse error with its spec error code and position (§13.2.3.2 collects
/// them; the tokenizer and tree builder emit them).
public struct ParseError: Sendable, Equatable {
    /// The spec's error code, e.g. "eof-in-doctype" or "missing-end-tag-name".
    public var code: String
    /// The 1-based line and column where the error was detected.
    public var line: Int
    public var column: Int
    public init(code: String, line: Int, column: Int) {
        self.code = code
        self.line = line
        self.column = column
    }
}