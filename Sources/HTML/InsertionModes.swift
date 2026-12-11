// The tree builder's insertion modes (§13.2.6.5 of the HTML Standard).
// Each mode processes one token; the modes that are not yet implemented
// fall through to a default that inserts the token at the current node.

import Foundation

extension TreeBuilder {
    /// Process one token in the current insertion mode (§13.2.6.5's
    /// "the tree construction" algorithm's dispatch).
    mutating func process(_ token: Token) {
        switch insertionMode {
        case .initial:
            processInitial(token)
        case .beforeHTML:
            processBeforeHTML(token)
        case .beforeHead:
            processBeforeHead(token)
        case .inHead:
            processInHead(token)
        case .afterHead:
            processAfterHead(token)
        case .text:
            processText(token)
        case .inBody:
            processInBody(token)
        case .inTable:
            processInTable(token)
        case .inTableBody:
            processInTableBody(token)
        case .inRow:
            processInRow(token)
        case .inCell:
            processInCell(token)
        default:
            // Modes not yet implemented: insert the token at the current
            // node so the tree makes progress.
            insertTokenAtCurrentNode(token)
        }
    }

    /// The end of the token stream (§13.2.6.5's "if the stack of open
    /// elements has one element or that element is not html, then ..."):
    /// generate the implied head and body when the parse ends before they
    /// were created.
    mutating func finish() {
        switch insertionMode {
        case .initial, .beforeHTML:
            // No html element yet: create it, then continue.
            if openElements.isEmpty || openElements.last?.localName != "html" {
                let html = Element(namespace: .html, localName: "html")
                document.children.append(.element(html))
                openElements.append(html)
            }
            insertionMode = .beforeHead
            finish()
        case .beforeHead:
            // Implied head: create it and continue in in-head.
            let head = Element(namespace: .html, localName: "head")
            appendChildToCurrent(.element(head))
            openElements.append(head)
            insertionMode = .inHead
            finish()
        case .inHead:
            // Implied head: pop head and continue in after-head.
            openElements.removeLast()
            insertionMode = .afterHead
            finish()
        case .afterHead:
            // Implied body: create it.
            let body = Element(namespace: .html, localName: "body")
            appendChildToCurrent(.element(body))
            openElements.append(body)
            insertionMode = .inBody
        case .text:
            // The rawtext element is still open: pop it.
            if let top = openElements.last {
                openElements.removeLast()
            }
            insertionMode = previousModeBeforeText
            finish()
        default:
            break
        }
    }

    /// The initial insertion mode (§13.2.6.4.1): a doctype switches to
    /// before-HTML; anything else switches to before-HTML after inserting
    /// nothing.
    mutating func processInitial(_ token: Token) {
        switch token {
        case .doctype(let name, let pub, let sys, _):
            document.children.append(.documentType(
                DocumentType(name: name ?? "", publicID: pub, systemID: sys)))
            insertionMode = .beforeHTML
        default:
            recordTreeError("expected-doctype-but-got-\(tokenKind(token).lowercased())")
            insertionMode = .beforeHTML
            processBeforeHTML(token)
        }
    }

    /// The before-HTML insertion mode (§13.2.6.4.2): a DOCTYPE is a parse
    /// error; comments are inserted at the document; anything else creates
    /// the html element and switches to before-head.
    mutating func processBeforeHTML(_ token: Token) {
        switch token {
        case .comment(let data):
            document.children.append(.comment(Comment(data)))
        case .doctype:
            recordTreeError("unexpected-doctype-after-doctype")
        case .startTag(let n, _, _) where n == "html":
            let html = Element(namespace: .html, localName: "html")
            document.children.append(.element(html))
            openElements.append(html)
            insertionMode = .beforeHead
        default:
            // Create the html element and reconsume.
            let html = Element(namespace: .html, localName: "html")
            document.children.append(.element(html))
            openElements.append(html)
            insertionMode = .beforeHead
            processBeforeHead(token)
        }
    }

    /// The before-head insertion mode (§13.2.6.4.3).
    mutating func processBeforeHead(_ token: Token) {
        switch token {
        case .comment(let data):
            insertElementComment(data)
        case .startTag(let n, _, _) where n == "html":
            processInBody(token)
        case .startTag(let n, _, _) where n == "head":
            let head = Element(namespace: .html, localName: "head")
            appendChildToCurrent(.element(head))
            openElements.append(head)
            insertionMode = .inHead
        default:
            // Create the head element and reconsume in in-head.
            let head = Element(namespace: .html, localName: "head")
            appendChildToCurrent(.element(head))
            openElements.append(head)
            insertionMode = .inHead
            processInHead(token)
        }
    }

    /// The in-head insertion mode (§13.2.6.4.4, the parts that apply).
    mutating func processInHead(_ token: Token) {
        switch token {
        case .comment(let data):
            insertElementComment(data)
        case .startTag(let n, _, _) where n == "head":
            recordTreeError("unexpected-start-tag-after-head")
        case .endTag(name: "head"):
            openElements.removeLast()
            insertionMode = .afterHead
        case .startTag(let n, _, _) where n == "title" || n == "style" || n == "script" || n == "link":
            // A rawtext or foreign element: insert it, push it, and switch
            // to the text insertion mode so its content lands inside it.
            let el = Element(namespace: .html, localName: n)
            if case .startTag(_, let attrs, _) = token { el.attributes = attrs }
            appendChildToCurrent(.element(el))
            openElements.append(el)
            if n == "link" {
                // <link> is a void element: pop it immediately.
                openElements.removeLast()
            } else {
                previousModeBeforeText = .inHead
                insertionMode = .text
            }
        default:
            // Pop head and reconsume in after-head.
            openElements.removeLast()
            insertionMode = .afterHead
            processAfterHead(token)
        }
    }

    /// The text insertion mode (§13.2.6.4.6): character tokens are inserted
    /// at the current node; an end tag whose name matches the current node
    /// pops it and returns to the previous mode.
    mutating func processText(_ token: Token) {
        switch token {
        case .character(let text):
            insertText(text)
        case .endTag(let name):
            if let top = openElements.last, top.localName == name {
                openElements.removeLast()
                insertionMode = previousModeBeforeText
            }
        default:
            break
        }
    }

    /// The after-head insertion mode (§13.2.6.4.5, the parts that apply).
    mutating func processAfterHead(_ token: Token) {
        switch token {
        case .comment(let data):
            insertElementComment(data)
        case .startTag(let n, _, _) where n == "body":
            appendHeadToOpenElements()
            let body = Element(namespace: .html, localName: "body")
            appendChildToCurrent(.element(body))
            openElements.append(body)
            insertionMode = .inBody
        case .startTag(let n, _, _) where n == "frameset":
            appendHeadToOpenElements()
            let frameset = Element(namespace: .html, localName: "frameset")
            appendChildToCurrent(.element(frameset))
            openElements.append(frameset)
            insertionMode = .inFrameset
        default:
            // The after-head mode's "anything else": insert a body element
            // and reconsume in the in-body mode.
            appendHeadToOpenElements()
            let body = Element(namespace: .html, localName: "body")
            appendChildToCurrent(.element(body))
            openElements.append(body)
            insertionMode = .inBody
            processInBody(token)
        }
    }

    /// The in-body insertion mode (§13.2.6.4.5, the parts that apply).
    mutating func processInBody(_ token: Token) {
        switch token {
        case .character(let text):
            insertText(text)
        case .comment(let data):
            insertElementComment(data)
        case .startTag(let name, let attrs, _):
            processInBodyStartTag(name, attrs)
        case .endTag(let name):
            handleEndTagInBody(name)
        case .doctype:
            recordTreeError("no-doctype")
        default:
            break
        }
    }

    /// A start tag in the in-body mode (§13.2.6.4.5's "a start tag whose
    /// tag name is ..."). The structural rules close open elements first.
    mutating func processInBodyStartTag(_ name: String, _ attrs: [Attribute]) {
        // "A start tag whose tag name is ... closes a p element" — the
        // close-a-p-element rule. The set is the block-level elements plus
        // p, li, dd, dt, and the headings (§13.2.6.4.5).
        if closesAP(name) {
            if currentNodeIsP() {
                generateImpliedEndTags()
                if popUntilP() { /* closed the p */ }
            }
            insertHTMLElement(name, attrs)
            return
        }
        // The rawtext elements in body (§13.2.6.4.5's "a start tag whose
        // tag name is textarea"): insert, push, and switch to text mode.
        if name == "textarea" || name == "title" {
            let el = Element(namespace: .html, localName: name)
            el.attributes = attrs
            appendChildToCurrent(.element(el))
            openElements.append(el)
            previousModeBeforeText = .inBody
            insertionMode = .text
            return
        }
        // "A start tag whose tag name is table" (§13.2.6.4.5): if the
        // stack already has a table element in scope, ignore the token;
        // otherwise insert the table and switch to the in-table mode.
        if name == "table" {
            if !hasInScope("table") {
                insertHTMLElement(name, attrs)
                insertionMode = .inTable
            }
            return
        }
        insertStartTagInBody(name, attrs)
    }

    /// Whether a start tag closes an open p element (§13.2.6.4.5's
    /// "a start tag whose tag name is ...").
    func closesAP(_ name: String) -> Bool {
        let closes: Set<String> = [
            "address", "article", "aside", "blockquote", "center", "details",
            "dialog", "dir", "div", "dl", "fieldset", "figcaption", "figure",
            "footer", "header", "hgroup", "main", "menu", "nav", "ol", "p",
            "section", "summary", "ul",
            "h1", "h2", "h3", "h4", "h5", "h6",
            "pre", "listing", "form", "li", "dd", "dt",
        ]
        return closes.contains(name)
    }

    /// Whether the current node is a p element.
    func currentNodeIsP() -> Bool {
        if case .element(let e) = currentNode, e.localName == "p" { return true }
        return false
    }

    /// Pop elements until a p element is popped (§13.2.6.2's "pop the
    /// current node off the stack of open elements"). Returns whether a p
    /// was popped.
    mutating func popUntilP() -> Bool {
        while let top = openElements.last {
            if top.localName == "p" {
                openElements.removeLast()
                return true
            }
            if isSpecial(top) { return false }
            openElements.removeLast()
        }
        return false
    }

    /// Generate implied end tags (§13.2.6.2): pop formatting elements
    /// (simplified here to no-op for the basic cases).
    mutating func generateImpliedEndTags() {
        // Full implementation tracks the list of active formatting
        // elements; for the structural cases, the common implied tags are
        // p, li, dd, dt, and the heading elements, which the close rules
        // above handle.
    }

    /// Whether an element is a special element (§13.2.6.2's "special"
    /// category), used by the close rules.
    func isSpecial(_ element: Element) -> Bool {
        let special: Set<String> = [
            "address", "applet", "area", "article", "aside", "base",
            "basefont", "bgsound", "blockquote", "body", "button",
            "caption", "center", "col", "colgroup", "dd", "details",
            "dialog", "dir", "div", "dl", "dt", "embed", "fieldset",
            "figcaption", "figure", "footer", "form", "frame", "frameset",
            "h1", "h2", "h3", "h4", "h5", "h6", "head", "hr", "html",
            "iframe", "img", "input", "keygen", "li", "link", "listing",
            "main", "marquee", "menu", "meta", "nav", "noembed", "noframes",
            "noscript", "object", "ol", "p", "param", "plaintext", "pre",
            "script", "search", "section", "select", "source", "style",
            "summary", "table", "tbody", "td", "template", "textarea",
            "tfoot", "th", "thead", "title", "tr", "track", "ul", "xmp",
        ]
        return special.contains(element.localName)
    }

    /// Insert an HTML element (§13.2.6.2's "insert an HTML element") and
    /// push it onto the stack of open elements.
    mutating func insertHTMLElement(_ name: String, _ attrs: [Attribute]) {
        let el = Element(namespace: .html, localName: name)
        el.attributes = attrs
        appendChildToCurrent(.element(el))
        openElements.append(el)
    }

    // MARK: - Helpers

    /// Append the head element to the stack and pop it (the after-head
    /// mode's "generate implied head" step).
    mutating func appendHeadToOpenElements() {
        // If the head is not yet on the stack, it was implied; the spec
        // inserts an empty head. For simplicity, if the current node is
        // not head, we assume head was already handled.
    }

    mutating func insertElementComment(_ data: String) {
        appendChildToCurrent(.comment(Comment(data)))
    }

    mutating func insertText(_ text: String) {
        appendChildToCurrent(.text(Text(text)))
    }

    mutating func insertStartTag(_ token: Token) {
        if case .startTag(let name, let attrs, _) = token {
            let el = Element(namespace: .html, localName: name)
            el.attributes = attrs
            appendChildToCurrent(.element(el))
        }
    }

    mutating func insertStartTagInBody(_ name: String, _ attrs: [Attribute]) {
        let el = Element(namespace: .html, localName: name)
        el.attributes = attrs
        appendChildToCurrent(.element(el))
        // Void elements (§13.2.6.2's "void elements") are inserted but
        // never pushed onto the stack of open elements.
        if !isVoid(name) {
            openElements.append(el)
        }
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
        case "div", "address", "article", "aside", "blockquote", "center",
             "details", "dialog", "dir", "dl", "fieldset", "figcaption",
             "figure", "footer", "header", "hgroup", "main", "menu", "nav",
             "ol", "section", "summary", "ul",
             "h1", "h2", "h3", "h4", "h5", "h6":
            // The block-level end tags close the element if in scope.
            if let index = openElements.lastIndex(where: { $0.localName == name }) {
                openElements.removeLast(openElements.count - index)
            }
        default:
            // "Any other end tag": pop up the stack to the element with
            // this name, if present.
            if let index = openElements.lastIndex(where: { $0.localName == name }) {
                openElements.removeLast(openElements.count - index)
            }
        }
    }

    /// Whether a p element is in button scope (§13.2.5.12's "has an
    /// element in button scope" restricted to p).
    func hasPInButtonScope() -> Bool {
        for element in openElements.reversed() {
            if element.localName == "p" { return true }
            if isSpecial(element) { return false }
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

    mutating func appendChildToCurrent(_ node: Node) {
        if let top = openElements.last {
            top.children.append(node)
            if case .element(let e) = node { e.parent = .element(top) }
        } else {
            document.children.append(node)
        }
    }

    mutating func insertTokenAtCurrentNode(_ token: Token) {
        switch token {
        case .character(let text): insertText(text)
        case .comment(let data): insertElementComment(data)
        case .startTag(let name, let attrs, _):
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

    // MARK: - Table insertion modes (§13.2.6.4.7–§13.2.6.4.10)

    /// The in-table insertion mode (§13.2.6.4.7, the parts that apply).
    mutating func processInTable(_ token: Token) {
        switch token {
        case .startTag(let n, let attrs, _) where n == "tbody" || n == "tfoot" || n == "thead":
            insertHTMLElement(n, attrs)
            insertionMode = .inTableBody
        case .startTag(let n, let attrs, _) where n == "tr":
            insertHTMLElement("tbody", [])
            insertionMode = .inTableBody
            processInTableBody(token)
        case .startTag(let n, let attrs, _) where n == "td" || n == "th":
            insertHTMLElement("tbody", [])
            insertionMode = .inTableBody
            processInTableBody(token)
        case .startTag(let n, let attrs, _) where n == "caption" || n == "colgroup":
            insertHTMLElement(n, attrs)
        case .endTag(let n) where n == "table":
            // Pop to the table and switch to in-body.
            popUntil("table")
            insertionMode = .inBody
        case .character(let text):
            // Anything else in the table: reconsume in in-body.
            insertionMode = .inBody
            processInBody(token)
        default:
            insertionMode = .inBody
            processInBody(token)
        }
    }

    /// The in-table-body insertion mode (§13.2.6.4.8, the parts that apply).
    mutating func processInTableBody(_ token: Token) {
        switch token {
        case .startTag(let n, let attrs, _) where n == "tr":
            insertHTMLElement(n, attrs)
            insertionMode = .inRow
        case .startTag(let n, let attrs, _) where n == "td" || n == "th":
            insertHTMLElement("tr", [])
            insertionMode = .inRow
            processInRow(token)
        case .endTag(let n) where n == "tbody" || n == "tfoot" || n == "thead":
            popUntil(n)
            insertionMode = .inTable
        case .character(let text):
            insertionMode = .inTable
            processInTable(token)
        default:
            insertionMode = .inTable
            processInTable(token)
        }
    }

    /// The in-row insertion mode (§13.2.6.4.9, the parts that apply).
    mutating func processInRow(_ token: Token) {
        switch token {
        case .startTag(let n, let attrs, _) where n == "td" || n == "th":
            insertHTMLElement(n, attrs)
            insertionMode = .inCell
        case .endTag(let n) where n == "tr":
            popUntil("tr")
            insertionMode = .inTableBody
        case .character(let text):
            insertionMode = .inTableBody
            processInTableBody(token)
        default:
            insertionMode = .inTableBody
            processInTableBody(token)
        }
    }

    /// The in-cell insertion mode (§13.2.6.4.10, the parts that apply).
    mutating func processInCell(_ token: Token) {
        switch token {
        case .endTag(let n) where n == "td" || n == "th":
            popUntil(n)
            insertionMode = .inRow
        case .character(let text):
            insertText(text)
        default:
            insertionMode = .inRow
            processInRow(token)
        }
    }

    /// Pop the stack up to and including the element with this name
    /// (§13.2.6.2's "pop the current node off the stack of open elements"
    /// until the named element).
    mutating func popUntil(_ name: String) {
        if let index = openElements.lastIndex(where: { $0.localName == name }) {
            openElements.removeLast(openElements.count - index)
        }
    }

    /// Whether the stack of open elements has an element with this name in
    /// scope (§13.2.5.12's "has an element in scope"). The tableScope flag
    /// adds the table-specific scope boundaries.
    func hasInScope(_ name: String, tableScope: Bool = false) -> Bool {
        for element in openElements.reversed() {
            if element.localName == name { return true }
            if tableScope {
                if isSpecial(element) || element.localName == "html" || element.localName == "table" {
                    return false
                }
            } else {
                if isSpecial(element) { return false }
            }
        }
        return false
    }
}