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
    /// The parser pause and other flags are not needed here.

    init() {
        document = Document()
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
        switch node {
        case .element(let e): e.parent = .element(element)
        default: break
        }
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