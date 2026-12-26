// The tree builder's scope, heading, end-tag, list-item, insertion-mode-reset,
// and child-append helpers (13.2.5.12, 13.2.6.4.5, 13.2.4.1), split
// from InsertionModesAdoption.swift (M10 step 2). No behavior change.

import Foundation

extension TreeBuilder {
    /// Whether an element is in scope (§13.2.5.12's "has an element in
    /// scope" for a specific element). The default scope's boundaries are
    /// applet, caption, html, table, td, th, marquee, object, and template
    /// (§13.2.5.12's "has an element in scope" list); p is not a boundary.
    func isInScope(_ element: Element) -> Bool {
        for e in openElements.reversed() {
            if e === element { return true }
            if isScopeBoundary(e) { return false }
        }
        return false
    }

    /// Whether an element is a boundary for the default scope (§13.2.5.12's
    /// "has an element in scope").
    func isScopeBoundary(_ element: Element) -> Bool {
        let boundaries: Set<String> = [
            "applet", "caption", "html", "table", "td", "th", "marquee",
            "object", "template",
        ]
        return boundaries.contains(element.localName)
    }

    /// "An end tag whose tag name is one of h1-h6" (§13.2.6.4.5): if the
    /// stack does not have a heading element in scope, parse error and
    /// ignore. Otherwise, generate implied end tags; if the current node is
    /// not a heading with the same tag name, parse error; then repeatedly pop
    /// the current node until an element with the same tag name has been
    /// popped.
    mutating func headingEndTag(_ name: String) {
        // Check that a heading element is in scope.
        let hasHeadingInScope = openElements.contains {
            isHeading($0.localName) && isInScope($0)
        }
        guard hasHeadingInScope else {
            recordTreeError("unexpected-end-tag-after-implied-root")
            return
        }
        generateImpliedEndTags()
        if case .element(let current) = currentNode, current.localName != name {
            recordTreeError("unexpected-end-tag-heading-mismatch")
        }
        // Pop until an h1-h6 heading element has been popped (§13.2.6.4.5's
        // h1-h6 end tag): the loop stops at the first heading it removes,
        // which may be a different heading than the token's name.
        while let top = openElements.last {
            openElements.removeLast()
            if isHeading(top.localName) { break }
        }
    }

    /// The topmost node lower in the stack than the given index that is a
    /// special element (§13.2.6.4.5's "furthestBlock").
    func furthestBlockElement(below index: Int) -> Element? {
        guard index < openElements.count else { return nil }
        for i in (index + 1)..<openElements.count {
            if isSpecial(openElements[i]) { return openElements[i] }
        }
        return nil
    }

    /// Clone an element (§13.2.6.4.5's "create an element for the token for
    /// which the element node was created").
    func cloneElement(_ element: Element) -> Element {
        let clone = Element(namespace: element.namespace, localName: element.localName)
        clone.attributes = element.attributes
        return clone
    }

    /// Whether a tag name is a heading element (§13.2.6.4.5's "a start tag
    /// whose tag name is one of h1-h6").
    func isHeading(_ name: String) -> Bool {
        name == "h1" || name == "h2" || name == "h3" || name == "h4"
            || name == "h5" || name == "h6"
    }

    /// Whether an element is a void element (§13.2.6.2's "void elements").
    func isVoid(_ name: String) -> Bool {
        let void: Set<String> = [
            "area", "base", "basefont", "bgsound", "br", "col", "embed",
            "frame", "hr", "img", "input", "keygen", "link", "meta",
            "param", "source", "track", "wbr",
        ]
        return void.contains(name)
    }

    mutating func handleEndTagInBody(_ name: String) {
        switch name {
        case "br":
            // "An end tag whose tag name is br" (§13.2.6.4.5): parse error,
            // drop the attributes, and act as if this was a "br" start tag
            // token with no attributes.
            recordTreeError("unexpected-end-tag-br")
            processInBodyStartTag("br", [])
        case "body":
            // "An end tag whose tag name is body": switch to after-body.
            insertionMode = .afterBody
        case "html":
            // "An end tag whose tag name is html": reconsume in after-body.
            insertionMode = .afterBody
        case "p":
            // "An end tag whose tag name is p": if there is no p element
            // in button scope, insert an empty p element, then close it.
            if !hasPInButtonScope() {
                insertHTMLElement("p", [])
            }
            closePElement()
        case "li", "dd", "dt":
            closeListItem(name)
        case "h1", "h2", "h3", "h4", "h5", "h6":
            // "An end tag whose tag name is one of h1-h6" (§13.2.6.4.5): if
            // the stack does not have a heading element in scope, parse error
            // and ignore. Otherwise, generate implied end tags; if the current
            // node is not a heading with the same tag name, parse error; then
            // pop until an element with the same tag name has been popped.
            headingEndTag(name)
        case "div", "address", "article", "aside", "blockquote", "center",
             "details", "dialog", "dir", "dl", "fieldset", "figcaption",
             "figure", "footer", "header", "hgroup", "main", "menu", "nav",
             "ol", "section", "summary", "ul":
            // The block-level end tags close the element if in scope.
            if let index = openElements.lastIndex(where: { $0.localName == name }) {
                openElements.removeLast(openElements.count - index)
            }
        default:
            // "Any other end tag" that is a formatting element (§13.2.6.4.5):
            // run the adoption agency algorithm.
            if isFormattingElement(name) {
                adoptionAgencyAlgorithm(name)
                return
            }
            // "Any other end tag": pop up the stack to the element with
            // this name, if present.
            if let index = openElements.lastIndex(where: { $0.localName == name }) {
                openElements.removeLast(openElements.count - index)
            }
        }
    }

    /// Whether a p element is in button scope (§13.2.5.12's "has an
    /// element in button scope" restricted to p): the button scope is the
    /// default scope plus the button element as a boundary.
    func hasPInButtonScope() -> Bool {
        for element in openElements.reversed() {
            if element.localName == "p" { return true }
            if isScopeBoundary(element) { return false }
            if element.localName == "button" { return false }
        }
        return false
    }

    /// Close an open p element (§13.2.6.4.5's "an end tag whose tag name
    /// is p").
    mutating func closePElement() {
        if currentNodeIsP() {
            generateImpliedEndTags()
            _ = popUntilP()
        }
    }

    /// Close a list item element (§13.2.6.4.5's "an end tag whose tag name
    /// is li/dd/dt").
    mutating func closeListItem(_ name: String) {
        // Pop up the stack to the element with this name, if in scope.
        for element in openElements.reversed() {
            if element.localName == name {
                if let index = openElements.firstIndex(where: { $0 === element }) {
                    openElements.removeLast(openElements.count - index)
                }
                return
            }
            if isSpecial(element) { return }
        }
    }

    /// Reset the insertion mode appropriately (§13.2.6.5's "reset the
    /// insertion mode appropriately"): walk up the stack of open elements and
    /// switch to the insertion mode matching the first table-related element
    /// found, or the in-body mode. In a fragment, the walk uses the fragment
    /// context element as the bottom of the stack.
    mutating func resetInsertionModeAppropriately() {
        var last = false
        var node = openElements.last
        while true {
            guard let current = node else { break }
            if current === openElements.first {
                last = true
                if let context = fragmentContext {
                    node = context
                    // Continue the loop with the context element; if it is
                    // not a table element, fall through to in-body below.
                    switch current.localName {
                    case "td", "th": insertionMode = .inCell; return
                    case "tr": insertionMode = .inRow; return
                    case "tbody", "thead", "tfoot": insertionMode = .inTableBody; return
                    case "caption": insertionMode = .inCaption; return
                    case "colgroup": insertionMode = .inColumnGroup; return
                    case "table": insertionMode = .inTable; return
                    case "template": insertionMode = .inTemplate; return
                    default: break
                    }
                    // The context element is not table-related: in body.
                    insertionMode = .inBody
                    return
                }
            }
            switch current.localName {
            case "td", "th":
                if !last { insertionMode = .inCell; return }
            case "tr":
                insertionMode = .inRow; return
            case "tbody", "thead", "tfoot":
                insertionMode = .inTableBody; return
            case "caption":
                insertionMode = .inCaption; return
            case "colgroup":
                insertionMode = .inColumnGroup; return
            case "table":
                insertionMode = .inTable; return
            case "template":
                insertionMode = .inTemplate; return
            default:
                break
            }
            if last { break }
            guard let idx = openElements.firstIndex(where: { $0 === current }), idx > 0 else { break }
            node = openElements[idx - 1]
        }
        insertionMode = .inBody
    }

    mutating func appendChildToCurrent(_ node: Node) {
        nodeCount += 1
        if let top = openElements.last {
            top.children.append(node)
            if case .element(let e) = node { e.parent = .element(top) }
        } else if let fragment = fragment {
            // Fragment mode (§13.4): with an empty stack, the node goes into
            // the fragment being built.
            fragment.children.append(node)
            if case .element(let e) = node { e.parent = .documentFragment(fragment) }
        } else {
            document.children.append(node)
        }
    }

    mutating func insertTokenAtCurrentNode(_ token: Token) {
        switch token {
        case .character(let text): insertText(text)
        case .comment(let data): insertElementComment(data)
        case .startTag(let name, let attrs, _):
            // An html start tag is ignored when an html element is already
            // in the stack of open elements: there is only ever one html
            // element in a document (§13.2.6.4).
            if name == "html", openElements.contains(where: { $0.localName == "html" }) {
                return
            }
            let el = Element(namespace: .html, localName: name)
            el.attributes = attrs
            appendChildToCurrent(.element(el))
            openElements.append(el)
        case .endTag: break
        case .doctype: break
        case .processingInstruction: break
        }
    }

    func tokenKind(_ token: Token) -> String {
        switch token {
        case .character: return "Chars"
        case .doctype: return "DOCTYPE"
        case .startTag: return "StartTag"
        case .endTag: return "EndTag"
        case .comment: return "Comment"
        case .processingInstruction: return "ProcessingInstruction"
        }
    }

    mutating func recordTreeError(_ code: String) {
        document.errors.append(ParseError(code: code, line: 1, column: 0))
    }

}
