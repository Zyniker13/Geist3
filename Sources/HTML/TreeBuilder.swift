// The tree constructor (§13.2.6 of the HTML Standard): the stack of open
// elements, the current insertion mode, and the tree-building algorithm.
// This file holds the tree builder's core; the insertion modes live in
// InsertionModes.swift.

import Foundation

/// The tree constructor (§13.2.6): builds a document tree from a token
/// stream using the stack of open elements and the current insertion mode.
struct TreeBuilder {
    /// The document being built.
    var document: Document
    /// The parser's configurable limits (the ROADMAP's "Fixed choices").
    /// Exceeding one sets `limitExceeded` and stops the parse.
    var limits: ParserLimits = .default
    /// Whether a limit was exceeded, stopping the parse.
    var limitExceeded = false
    /// The number of nodes created so far (for the node-count limit).
    var nodeCount = 0
    /// The stack of open elements (§13.2.6.2): the elements whose content
    /// is still being inserted into, bottom to top.
    var openElements: [Element] = []
    /// The current insertion mode (§13.2.6.5).
    var insertionMode: InsertionMode = .initial
    /// The insertion mode to return to after the text mode ends.
    var previousModeBeforeText: InsertionMode = .inHead
    /// The list of active formatting elements (§13.2.6.3): the formatting
    /// elements whose end tags may be implied, with markers.
    var activeFormattingElements: [ActiveFormattingEntry] = []
    /// The stack of template insertion modes (§13.2.6.4.11): the insertion
    /// mode to return to when each open template's end tag is seen.
    var templateInsertionModes: [InsertionMode] = []
    /// The stack of open elements inside the current template's content
    /// fragment (§13.2.6.4.11): the content elements are inserted into the
    /// content fragment following this hierarchy, separate from the main
    /// stack of open elements.
    var templateContentElements: [Element] = []
    /// The parser's form element pointer (§13.2.6.2): the form element
    /// currently being parsed, or nil when no form is open. A form start tag
    /// is ignored when this is non-null (and the parser is not parsing
    /// template contents).
    var formElementPointer: Element? = nil
    /// The frameset-ok flag (§13.2.6.2): true while a frameset may still be
    /// inserted. A `<pre>`, `<listing>`, `<table>`, `<iframe>`, `<textarea>`,
    /// `<noembed>`, `<noframes>`, or `<xmp>` start tag, or a non-whitespace
    /// character token, sets it to false; the in-body frameset and form start
    /// tags ignore the token when it is false.
    var framesetOk: Bool = true
    /// Whether the Document is in quirks mode (§13.2.6.4.3.2), set from the
    /// doctype token in the initial insertion mode. A document with no doctype
    /// is in quirks mode, so this defaults to true until a non-quirks doctype
    /// is seen.
    var quirksMode: Bool = true
    /// The head element pointer (§13.2.6.4.6's after-head rules push it onto
    /// the stack of open elements to process a head-only token, then remove
    /// it). Set when the head element is created.
    var headElementPointer: Element? = nil
    /// Whether foster parenting is enabled (§13.2.6.4.7's "anything else" in
    /// the in-table mode enables it while the token is processed in body).
    var fosterParentingEnabled: Bool = false
    /// Set when a `<pre>` or `<listing>` element has just been inserted and
    /// the next character token's leading U+000A should be ignored (§13.2.5's
    /// "newlines at the start of pre blocks are ignored as an authoring
    /// convenience").
    var snapLeadingNewline = false
    /// The pending table character tokens (§13.2.6.4.10's "in table text"
    /// mode): character tokens collected while the current node is a table,
    /// tbody, template, tfoot, thead, or tr element, flushed when a non-
    /// character token arrives.
    var pendingTableCharacterTokens: [String] = []
    /// The insertion mode to return to after flushing the pending table
    /// character tokens (§13.2.6.4.10's "original insertion mode").
    var originalInsertionModeBeforeTableText: InsertionMode = .inTable
    /// The parser's fragment context element (§13.4): when non-null, the
    /// parser is parsing an HTML fragment in the context of this element,
    /// and the "reset the insertion mode appropriately" steps and the
    /// fragment-case rules use it.
    var fragmentContext: Element? = nil
    /// The foreign namespace established by a fragment's context element
    /// (§13.4): when the fragment context is an SVG or MathML element, the
    /// fragment is parsed inside that foreign content, so subsequent element
    /// tokens are inserted in the foreign namespace (with HTML breakout tags
    /// still in the HTML namespace).
    var fragmentForeignNamespace: Namespace? = nil
    /// The fragment being built (§13.4): when non-null, the parsed nodes are
    /// appended here instead of into the document, and `finish()` returns this
    /// fragment's children.
    var fragment: DocumentFragment? = nil
    /// The parser pause and other flags are not needed here.

    init() {
        document = Document()
    }

    /// Initialize a tree builder for fragment parsing (§13.4) in the context
    /// of `context`: the parsed nodes go into a fresh document fragment, and
    /// the initial insertion mode is reset using the context element.
    init(fragmentContext context: Element) {
        self.init()
        fragmentContext = context
        let frag = DocumentFragment()
        fragment = frag
        // "Reset the insertion mode appropriately" using the fragment context
        // element (§13.4): the initial insertion mode depends on the context.
        insertionMode = Self.initialInsertionModeForFragment(context)
        // A foreign context element establishes foreign content (§13.4): the
        // fragment is parsed inside the SVG or MathML namespace.
        switch context.namespace {
        case .svg, .mathML: fragmentForeignNamespace = context.namespace
        default: fragmentForeignNamespace = nil
        }
    }

    /// The initial insertion mode for fragment parsing in the context of
    /// `context` (§13.4's "reset the insertion mode appropriately", applied
    /// to the context element).
    static func initialInsertionModeForFragment(_ context: Element) -> InsertionMode {
        switch context.localName {
        case "td", "th": return .inCell
        case "tr": return .inRow
        case "tbody", "thead", "tfoot": return .inTableBody
        case "caption": return .inCaption
        case "colgroup": return .inColumnGroup
        case "table": return .inTable
        case "template": return .inTemplate
        case "frameset": return .inFrameset
        case "head": return .inHead
        // The fragment context "html" (§13.4's "reset the insertion mode
        // appropriately"): the stack contains the root (html) element, and
        // the reset algorithm sets node to the fragment context element
        // (html). The head element pointer is null (no head has been created),
        // so the insertion mode is "before head".
        case "html": return .beforeHead
        default: return .inBody
        }
    }

    /// The current node: the top of the stack of open elements, or the
    /// document itself when the stack is empty.
    var currentNode: Node {
        openElements.last.map { .element($0) } ?? .document(document)
    }

    /// Insert a node at the current node (§13.2.6.2's "insert a node"):
    /// append it to the current node's children and set its parent.
    mutating func insertNode(_ node: Node, at parent: Element? = nil) {
        switch node {
        case .element(let element):
            if let parent = parent ?? openElements.last {
                element.parent = .element(parent)
                parent.children.append(node)
            } else {
                document.children.append(node)
            }
        case .text, .comment:
            if let parent = parent ?? openElements.last {
                parent.children.append(node)
            } else {
                document.children.append(node)
            }
        case .documentType(let doctype):
            // The doctype is inserted at the document level.
            document.children.insert(Node.documentType(doctype), at: 0)
        case .document, .documentFragment:
            break
        }
    }

    /// Append a node as a child of the given element.
    mutating func appendChild(_ node: Node, to element: Element) {
        element.children.append(node)
        nodeCount += 1
        switch node {
        case .element(let e): e.parent = .element(element)
        default: break
        }
    }

    /// Remove an element from its parent's children (§13.2.6.4.5's frameset
    /// rule removes the body from the document tree). The element's parent
    /// pointer is cleared.
    mutating func removeFromParent(_ element: Element) {
        guard let parent = element.parent else { return }
        func isSame(_ node: Node) -> Bool {
            if case .element(let e) = node { return e === element }
            return false
        }
        switch parent {
        case .element(let p):
            p.children.removeAll(where: isSame)
        case .documentFragment(let f):
            f.children.removeAll(where: isSame)
        default:
            break
        }
        element.parent = nil
    }
}

/// The tree builder's insertion modes (§13.2.6.5), named as the spec names
/// them. This is the initial set; the full set grows as the modes are
/// implemented.
enum InsertionMode: Equatable {
    case initial
    case beforeHTML
    case beforeHead
    case inHead
    case inHeadNoscript
    case afterHead
    case inBody
    case text
    case inTable
    case inTableText
    case inCaption
    case inColumnGroup
    case inTableBody
    case inRow
    case inCell
    case inSelect
    case inSelectInTable
    case inTemplate
    case afterBody
    case inFrameset
    case afterFrameset
    case afterAfterBody
    case afterAfterFrameset
}

/// An entry in the list of active formatting elements (§13.2.6.3): either
/// a formatting element or a marker (the list's boundary).
enum ActiveFormattingEntry {
    case element(Element)
    case marker
}