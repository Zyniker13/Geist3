// The tree builder's insertion modes (§13.2.6.5 of the HTML Standard).
// Each mode processes one token; the modes that are not yet implemented
// fall through to a default that inserts the token at the current node.

import Foundation

extension TreeBuilder {
    /// Process one token in the current insertion mode (§13.2.6.5's
    /// "the tree construction" algorithm's dispatch).
    mutating func process(_ token: Token) {
        // The parser's limits (the ROADMAP's "Fixed choices"): a tree-depth
        // or node-count limit that is exceeded stops the parse. The input-size
        // and attribute-count limits are checked by the caller and the element
        // creation.
        if limitExceeded { return }
        if let maxDepth = limits.maxTreeDepth, openElements.count > maxDepth {
            limitExceeded = true
            recordTreeError("tree-depth-limit-exceeded")
            return
        }
        if let maxNodes = limits.maxNodeCount, nodeCount > maxNodes {
            limitExceeded = true
            recordTreeError("node-count-limit-exceeded")
            return
        }
        switch insertionMode {
        case .initial:
            processInitial(token)
        case .beforeHTML:
            processBeforeHTML(token)
        case .beforeHead:
            processBeforeHead(token)
        case .inHead:
            processInHead(token)
        case .inHeadNoscript:
            processInHeadNoscript(token)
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
        case .inTemplate:
            processInTemplate(token)
        case .afterBody, .afterAfterBody:
            processAfterBody(token)
        case .inFrameset:
            processInFrameset(token)
        case .inColumnGroup:
            processInColumnGroup(token)
        case .inCaption:
            processInCaption(token)
        default:
            // Modes not yet implemented: insert the token at the current
            // node so the tree makes progress.
            insertTokenAtCurrentNode(token)
        }
    }

    /// The after-body and after-after-body insertion modes
    /// (§13.2.6.4.6, §13.2.6.4.8): a comment token is inserted at the
    /// current node; anything else is processed using the in-body rules
    /// (after-body) or ignored (after-after-body).
    mutating func processAfterBody(_ token: Token) {
        switch token {
        case .comment(let data):
            // "A comment token" in the after-body mode (§13.2.6.4.17): insert
            // the comment at the html element (the first element in the
            // stack of open elements), not the current node.
            if let html = openElements.first {
                html.children.append(.comment(Comment(data)))
            } else {
                document.children.append(.comment(Comment(data)))
            }
        case .endTag(let name) where name == "html":
            insertionMode = .afterAfterBody
        default:
            // The after-body mode's "anything else": parse error, reconsume
            // in the in-body mode.
            insertionMode = .inBody
            processInBody(token)
        }
    }

    /// The in-column-group insertion mode (§13.2.6.4.15): a col end tag is
    /// ignored; a character token is foster parented; a comment is inserted;
    /// a col start tag inserts a col; a colgroup end tag pops the colgroup and
    /// switches to in-table; anything else pops the colgroup and is reconsumed
    /// in the in-table mode.
    mutating func processInColumnGroup(_ token: Token) {
        switch token {
        case .character(let text):
            // "A character token" in the in-column-group mode (§13.2.6.4.15):
            // parse error, and foster parent the text. The colgroup's parent
            // is the table, so foster parent relative to that.
            let table = openElements.last(where: { $0.localName == "table" })
            if let table = table {
                fosterParent(.text(Text(text)), before: table)
            } else {
                appendChildToCurrent(.text(Text(text)))
            }
        case .comment(let data):
            insertElementComment(data)
        case .startTag(let name, let attrs, _) where name == "col":
            // "A start tag whose tag name is col" (§13.2.6.4.15): insert the
            // col element (a void element, inserted and immediately popped).
            let col = Element(namespace: .html, localName: "col")
            col.attributes = attrs
            col.parent = currentNode
            appendChildToCurrent(.element(col))
        case .endTag(let name) where name == "colgroup":
            // "An end tag whose tag name is colgroup" (§13.2.6.4.15): pop the
            // colgroup element and switch to the in-table mode.
            popColumnGroup()
            insertionMode = .inTable
        case .endTag(let name) where name == "col":
            break // ignored
        default:
            // "Anything else" (§13.2.6.4.15): pop the colgroup element and
            // reconsume in the in-table mode.
            popColumnGroup()
            insertionMode = .inTable
            process(token)
        }
    }

    /// Pop the colgroup element from the stack of open elements.
    mutating func popColumnGroup() {
        while let top = openElements.last, top.localName != "colgroup" {
            openElements.removeLast()
        }
        if openElements.last?.localName == "colgroup" {
            openElements.removeLast()
        }
    }

    /// The in-caption insertion mode (§13.2.6.4.13): a caption end tag pops
    /// the caption and switches to in-table; a table-structural start tag pops
    /// the caption and is reconsumed in in-table; anything else is processed
    /// using the in-body rules.
    mutating func processInCaption(_ token: Token) {
        switch token {
        case .endTag(let name) where name == "caption":
            // "An end tag whose tag name is caption" (§13.2.6.4.13): if the
            // stack does not have a caption element in table scope, parse
            // error and ignore. Otherwise, generate implied end tags; if the
            // current node is not a caption, parse error; pop until a caption
            // has been popped; clear the list of active formatting elements up
            // to the last marker; switch to in-table.
            if !hasInTableScope("caption") {
                recordTreeError("unexpected-caption-end-tag")
                return
            }
            generateImpliedEndTags()
            if case .element(let current) = currentNode, current.localName != "caption" {
                recordTreeError("unexpected-caption-end-tag")
            }
            while let top = openElements.last {
                openElements.removeLast()
                if top.localName == "caption" { break }
            }
            clearActiveFormattingElementsToLastMarker()
            insertionMode = .inTable
        case .startTag(let name, _, _)
            where name == "caption" || name == "col" || name == "colgroup"
            || name == "tbody" || name == "td" || name == "tfoot"
            || name == "th" || name == "thead" || name == "tr":
            // "A start tag whose tag name is one of caption, col, colgroup,
            // tbody, td, tfoot, th, thead, tr" (§13.2.6.4.13): parse error; pop
            // the current node off the stack of open elements until a caption
            // element has been popped; clear the list of active formatting
            // elements up to the last marker; reconsume in the in-table mode.
            recordTreeError("unexpected-table-element-in-caption")
            while let top = openElements.last {
                openElements.removeLast()
                if top.localName == "caption" { break }
            }
            clearActiveFormattingElementsToLastMarker()
            insertionMode = .inTable
            process(token)
        default:
            // "Anything else" (§13.2.6.4.13): process using the in-body rules.
            processInBody(token)
        }
    }

    /// Whether the stack of open elements has an element with this name in
    /// table scope (§13.2.5.12's "has an element in table scope"): the table
    /// scope is the default scope plus the table element as a boundary.
    func hasInTableScope(_ name: String) -> Bool {
        for element in openElements.reversed() {
            if element.localName == name { return true }
            if isScopeBoundary(element) { return false }
            if element.localName == "table" || element.localName == "html" {
                return false
            }
        }
        return false
    }

    /// Clear the list of active formatting elements up to the last marker
    /// (§13.2.6.4.13's "clear the list of active formatting elements up to the
    /// last marker").
    mutating func clearActiveFormattingElementsToLastMarker() {
        if let lastMarker = activeFormattingElements.lastIndex(where: {
            if case .marker = $0 { return true }
            return false
        }) {
            activeFormattingElements.removeLast(activeFormattingElements.count - 1 - lastMarker)
        } else {
            activeFormattingElements.removeAll()
        }
    }

    /// The in-frameset insertion mode (§13.2.6.4.18): whitespace characters
    /// and comments are inserted; an html start tag is processed in in-body;
    /// a frameset start tag inserts an element; a frameset end tag pops back
    /// to the html element; a frame start tag inserts and immediately pops;
    /// a noframes start tag is processed in in-head; anything else is ignored.
    mutating func processInFrameset(_ token: Token) {
        switch token {
        case .character(let text):
            // "A character token that is one of U+0009, U+000A, U+000C,
            // U+000D, or U+0020" in the in-frameset mode (§13.2.6.4.18):
            // insert the character. The token is processed character by
            // character: each whitespace character is inserted, and each
            // non-whitespace character falls to "any other token", which is
            // ignored with a parse error.
            var run = ""
            for ch in text {
                if ch == "\t" || ch == "\n" || ch == "\u{0C}" || ch == "\r" || ch == " " {
                    run.append(ch)
                } else {
                    if !run.isEmpty {
                        insertText(run)
                        run = ""
                    }
                    recordTreeError("unexpected-char-in-frameset")
                }
            }
            if !run.isEmpty {
                insertText(run)
            }
        case .comment(let data):
            insertElementComment(data)
        case .startTag(let n, let attrs, _) where n == "html":
            processInBody(token)
        case .startTag(let n, let attrs, _) where n == "frameset":
            insertHTMLElement(n, attrs)
        case .endTag(let n) where n == "frameset":
            // If the current node is the root html element, parse error and
            // ignore; otherwise pop back to the html element.
            if openElements.count <= 1 {
                recordTreeError("unexpected-frameset-end-tag-in-frameset")
            } else {
                // Pop until the frameset element is popped (back to html).
                while let top = openElements.last {
                    openElements.removeLast()
                    if top.localName == "frameset" { break }
                }
            }
        case .startTag(let n, let attrs, _) where n == "frame":
            // Insert an HTML element and immediately pop it (frame is void).
            insertHTMLElement(n, attrs)
            if let top = openElements.last, top.localName == "frame" {
                openElements.removeLast()
            }
        case .startTag(let n, let attrs, _) where n == "noframes":
            processInHead(token)
        default:
            // "Anything else" (§13.2.6.4.18): a parse error; ignore the token.
            recordTreeError("unexpected-token-in-frameset")
        }
    }

    /// The end of the token stream (§13.2.6.5's "if the stack of open
    /// elements has one element or that element is not html, then ..."):
    /// generate the implied head and body when the parse ends before they
    /// were created.
    mutating func finish() {
        // In fragment mode (§13.4), there is no implied html, head, or body:
        // the fragment simply holds the parsed nodes.
        if fragment != nil {
            return
        }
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
        case .inTemplate:
            // The template is still open at EOF: pop it and return to the
            // mode on the stack of template insertion modes (§13.2.6.4.11),
            // then continue finishing.
            if let top = openElements.last, top.localName == "template" {
                openElements.removeLast()
            }
            if !templateInsertionModes.isEmpty {
                insertionMode = templateInsertionModes.removeLast()
            } else {
                insertionMode = .inBody
            }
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
        case .character(let text):
            // "A character token that is one of U+0009, U+000A, U+000C,
            // U+000D, or U+0020" in the before-html mode (§13.2.6.4.2):
            // ignore the token. Non-whitespace characters fall to "anything
            // else", which creates the html element and reconsumes.
            if text.allSatisfy({ $0 == "\t" || $0 == "\n" || $0 == "\u{0C}"
                                 || $0 == "\r" || $0 == " " }) {
                return
            }
            let html = Element(namespace: .html, localName: "html")
            document.children.append(.element(html))
            openElements.append(html)
            insertionMode = .beforeHead
            processBeforeHead(token)
        case .doctype:
            recordTreeError("unexpected-doctype-after-doctype")
        case .startTag(let n, let attrs, _) where n == "html":
            let html = Element(namespace: .html, localName: "html")
            html.attributes = attrs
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
        case .endTag:
            // "Any other end tag" in the before-head mode (§13.2.6.4.3): a
            // parse error; ignore the token (do not create the head).
            recordTreeError("unexpected-end-tag-before-head")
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
        case .character(let text):
            // "A character token that is one of U+0009, U+000A, U+000C,
            // U+000D, or U+0020" in the in-head mode (§13.2.6.4.4): insert
            // the character (it stays in the head). Non-whitespace characters
            // fall to "anything else", which pops the head and reconsumes in
            // the after-head mode.
            if text.allSatisfy({ $0 == "\t" || $0 == "\n" || $0 == "\u{0C}"
                                 || $0 == "\r" || $0 == " " }) {
                insertText(text)
            } else {
                openElements.removeLast()
                insertionMode = .afterHead
                processAfterHead(token)
            }
        case .startTag(let n, _, _) where n == "head":
            recordTreeError("unexpected-start-tag-after-head")
        case .endTag(name: "head"):
            openElements.removeLast()
            insertionMode = .afterHead
        case .endTag:
            // "Any other end tag" in the in-head mode (§13.2.6.4.4): a parse
            // error; ignore the token (do not pop the head).
            recordTreeError("unexpected-end-tag-in-head")
        case .startTag(let n, let attrs, _) where n == "noscript":
            // "A start tag whose tag name is noscript, if parser scripting
            // disabled is true" (§13.2.6.4.4): insert an HTML element for the
            // token and switch the insertion mode to "in head noscript".
            let el = Element(namespace: .html, localName: "noscript")
            el.attributes = attrs
            appendChildToCurrent(.element(el))
            openElements.append(el)
            insertionMode = .inHeadNoscript
        case .startTag(let n, _, _) where n == "title" || n == "style" || n == "script" || n == "link" || n == "noframes":
            // A rawtext or foreign element: insert it, push it, and switch
            // to the text insertion mode so its content lands inside it.
            // noframes is a rawtext element in head (§13.2.6.4.4's "a start
            // tag whose tag name is one of: noframes, style").
            let el = Element(namespace: .html, localName: n)
            if case .startTag(_, let a, _) = token { el.attributes = a }
            appendChildToCurrent(.element(el))
            openElements.append(el)
            if n == "link" {
                // <link> is a void element: pop it immediately.
                openElements.removeLast()
            } else {
                previousModeBeforeText = .inHead
                insertionMode = .text
            }
        case .startTag(let n, let attrs, _) where n == "base" || n == "basefont"
                || n == "bgsound" || n == "meta":
            // "A start tag whose tag name is one of base, basefont, bgsound,
            // meta" (§13.2.6.4.4): insert an HTML element for the token at
            // the current node (the head), immediately pop it from the stack
            // of open elements (these are void elements), acknowledge the
            // token's self-closing flag, and stop there.
            let el = Element(namespace: .html, localName: n)
            el.attributes = attrs
            appendChildToCurrent(.element(el))
            openElements.append(el)
            openElements.removeLast()
        case .startTag(let n, let attrs, _) where n == "template":
            // "A start tag whose tag name is template" in the in-head mode
            // (§13.2.6.4.4): insert the template at the current node (head),
            // push "in template" onto the stack of template insertion modes,
            // and switch to the in-template mode.
            let el = Element(namespace: .html, localName: "template")
            el.attributes = attrs
            el.content = DocumentFragment()
            appendChildToCurrent(.element(el))
            openElements.append(el)
            templateInsertionModes.append(.inHead)
            insertionMode = .inTemplate
        default:
            // Pop head and reconsume in after-head.
            openElements.removeLast()
            insertionMode = .afterHead
            processAfterHead(token)
        }
    }

    /// The in-head-noscript insertion mode (§13.2.6.4.16, applied when the
    /// parser's scripting flag is disabled): a noscript end tag pops the
    /// noscript and switches to in-head; head-allowed start tags and
    /// whitespace, comments, and processing instructions are processed by the
    /// in-head rules; anything else pops the noscript, switches to in-head,
    /// and reprocesses the token.
    mutating func processInHeadNoscript(_ token: Token) {
        switch token {
        case .doctype:
            recordTreeError("unexpected-doctype-in-head-noscript")
            // Ignore the token.
        case .startTag(let n, _, _) where n == "html":
            processInBody(token)
        case .endTag(let name) where name == "noscript":
            // Pop the noscript element; the new current node is the head.
            if openElements.last?.localName == "noscript" {
                openElements.removeLast()
            }
            insertionMode = .inHead
        case .character(let text):
            if text.allSatisfy({ $0 == "\t" || $0 == "\n" || $0 == "\u{0C}"
                                 || $0 == "\r" || $0 == " " }) {
                insertText(text)
            } else {
                popNoscriptToHeadAndReprocess(token)
            }
        case .comment, .processingInstruction:
            processInHead(token)
        case .startTag(let n, _, _)
            where n == "basefont" || n == "bgsound" || n == "link"
            || n == "meta" || n == "noframes" || n == "style":
            processInHead(token)
        case .endTag(let name) where name == "br":
            popNoscriptToHeadAndReprocess(token)
        case .startTag(let n, _, _) where n == "head" || n == "noscript":
            recordTreeError("unexpected-start-tag-in-head-noscript")
            // Ignore the token.
        case .endTag:
            recordTreeError("unexpected-end-tag-in-head-noscript")
            // Ignore the token.
        default:
            popNoscriptToHeadAndReprocess(token)
        }
    }

    /// Pop the noscript element, switch to the in-head mode, and reprocess
    /// the token (§13.2.6.4.16's "anything else").
    mutating func popNoscriptToHeadAndReprocess(_ token: Token) {
        recordTreeError("unexpected-token-in-head-noscript")
        if openElements.last?.localName == "noscript" {
            openElements.removeLast()
        }
        insertionMode = .inHead
        processInHead(token)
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
        case .endTag:
            // "Any other end tag" in the after-head mode (§13.2.6.4.5): a
            // parse error; ignore the token (do not create the body).
            recordTreeError("unexpected-end-tag-after-head")
        case .startTag(let n, let attrs, _) where n == "body":
            appendHeadToOpenElements()
            let body = Element(namespace: .html, localName: "body")
            // The body element carries the token's attributes (§13.2.6.4.6's
            // "a start tag whose tag name is body").
            body.attributes = attrs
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
            insertTextInBody(text)
        case .comment(let data):
            insertElementComment(data)
        case .startTag(let name, let attrs, let selfClosing):
            processInBodyStartTag(name, attrs, selfClosing: selfClosing)
        case .endTag(let name):
            handleEndTagInBody(name)
        case .doctype:
            recordTreeError("no-doctype")
        default:
            break
        }
    }

    /// Insert a character token in the in-body mode (§13.2.6.4.5), applying
    /// foster parenting when the current node is a table section and the
    /// content is misnested (§13.2.6.5's "the appropriate place for
    /// inserting a node").
    mutating func insertTextInBody(_ text: String) {
        // A character token that is not one of U+0009, U+000A, U+000C,
        // U+000D, or U+0020 sets the frameset-ok flag to "not ok"
        // (§13.2.6.4.5's character token rule).
        if !text.allSatisfy({ $0 == "\t" || $0 == "\n" || $0 == "\u{0C}"
                             || $0 == "\r" || $0 == " " }) {
            framesetOk = false
        }
        // Foster parenting (§13.2.6.5) applies to non-whitespace character
        // tokens misnested in a table; whitespace-only text stays in the
        // table (§13.2.6.4.7's whitespace character tokens).
        if let top = openElements.last, isTableSection(top),
           !text.allSatisfy({ $0 == "\t" || $0 == "\n" || $0 == "\u{0C}" || $0 == "\r" || $0 == " " }) {
            fosterParent(.text(Text(text)), before: top)
            return
        }
        insertText(text)
    }

    /// Whether an element is a table section that triggers foster parenting
    /// (§13.2.6.5's "targetParent is a table, tbody, tfoot, thead, or tr").
    func isTableSection(_ element: Element) -> Bool {
        element.localName == "table" || element.localName == "tbody"
            || element.localName == "tfoot" || element.localName == "thead"
            || element.localName == "tr"
    }

    /// Foster-parent a node before the given table (§13.2.6.5's foster
    /// parenting): find the last table or template in the stack, and insert
    /// the node before it (or into its parent if the table has one).
    mutating func fosterParent(_ node: Node, before table: Element) {
        var lastTemplateOrTable: Element? = nil
        for element in openElements.reversed() {
            if element.localName == "table" || element.localName == "template" {
                lastTemplateOrTable = element
                break
            }
        }
        guard let target = lastTemplateOrTable else {
            if let html = openElements.first, let parent = html.parent {
                insertNodeBefore(node, in: parent, before: html)
            } else {
                document.children.append(node)
            }
            return
        }
        if target.localName == "template" {
            target.children.append(node)
            if case .element(let e) = node { e.parent = .element(target) }
            return
        }
        if let parent = target.parent {
            insertNodeBefore(node, in: parent, before: target)
        } else {
            document.children.append(node)
            if case .element(let e) = node { e.parent = .document(document) }
        }
    }

    /// Insert a node into a parent before a reference node (§13.2.6.5's
    /// "insert a node").
    mutating func insertNodeBefore(_ node: Node, in parent: Node, before reference: Element) {
        if case .element(let parentElement) = parent {
            if let idx = parentElement.children.firstIndex(where: {
                if case .element(let e) = $0 { return e === reference } else { return false }
            }) {
                parentElement.children.insert(node, at: idx)
            } else {
                parentElement.children.append(node)
            }
            if case .element(let e) = node { e.parent = parent }
        } else {
            document.children.append(node)
        }
    }

    /// A start tag in the in-body mode (§13.2.6.4.5's "a start tag whose
    /// tag name is ..."). The structural rules close open elements first.
    mutating func processInBodyStartTag(_ name: String, _ attrs: [Attribute], selfClosing: Bool = false) {
        // Foreign content (§13.2.6.5): when the current node is in the SVG
        // or MathML namespace, an HTML breakout start tag pops the foreign
        // elements until the current node is an HTML element or integration
        // point, then the token is reconsumed in the in-body mode. This is
        // checked first so the breakout happens before any in-body structural
        // rule (close-a-p, foster parenting) sees the token.
        if currentForeignNamespace() != nil, isHTMLBreakoutTag(name, attrs: attrs) {
            recordTreeError("html-breakout-tag-in-foreign-content")
            while let top = openElements.last {
                if top.namespace == .html { break }
                if isHTMLIntegrationPoint(top) { break }
                if isMathMLTextIntegrationPoint(top) { break }
                openElements.removeLast()
            }
            processInBodyStartTag(name, attrs, selfClosing: selfClosing)
            return
        }
        // A MathML text integration point (mi, mo, mn, ms, mtext) processes
        // its content as HTML, except for the mglyph and malignmark start
        // tags, which stay in the MathML namespace (§13.2.6.5's tree
        // construction dispatcher: "the adjusted current node is a MathML
        // text integration point and the token is a start tag whose tag name
        // is neither mglyph nor malignmark").
        if case .element(let current) = currentNode,
           isMathMLTextIntegrationPoint(current),
           name == "mglyph" || name == "malignmark" {
            let el = Element(namespace: .mathML, localName: name)
            el.attributes = adjustForeignAttributes(attrs, namespace: .mathML)
            appendChildToCurrent(.element(el))
            if !isVoid(name) { openElements.append(el) }
            return
        }
        // A start tag that sets the frameset-ok flag to "not ok"
        // (§13.2.6.4.5): body, li, dd, dt, button, applet, marquee, object,
        // area, br, embed, img, keygen, wbr, pre, listing, table, iframe,
        // textarea, noembed, noframes, xmp, form, select, and the others
        // listed by the spec. (input sets it only when not hidden, handled
        // separately.)
        switch name {
        case "body", "li", "dd", "dt", "button", "applet", "marquee",
             "object", "area", "br", "embed", "img", "keygen", "wbr",
             "pre", "listing", "table", "iframe", "textarea", "noembed",
             "noframes", "xmp", "form", "select", "basefont", "bgsound",
             "frame", "hr", "image", "plaintext":
            framesetOk = false
        default:
            break
        }
        // An input start tag sets the frameset-ok flag to "not ok" unless it
        // has a type attribute whose value is "hidden" (§13.2.6.4.5).
        if name == "input" {
            let type = attrs.first { $0.name == "type" }?.value.lowercased()
            if type != "hidden" {
                framesetOk = false
            }
        }
        // "A start tag whose tag name is html" in the in-body mode
        // (§13.2.6.4.5): parse error. If there is a template element on the
        // stack, ignore the token. Otherwise, merge the token's attributes
        // into the html element (adding only attributes it does not already
        // have): there is only ever one html element in a document.
        if name == "html", openElements.contains(where: { $0.localName == "html" }) {
            recordTreeError("unexpected-html-start-tag-in-body")
            if !openElements.contains(where: { $0.localName == "template" }),
               let htmlElement = openElements.first(where: { $0.localName == "html" }) {
                // Merge the token's attributes into the html element, adding
                // only names it does not already have (§13.2.6.4.5). The tree
                // format lists attributes sorted, so the merge order does not
                // matter.
                for attr in attrs {
                    if !htmlElement.attributes.contains(where: { $0.name == attr.name }) {
                        htmlElement.attributes.append(attr)
                    }
                }
            }
            return
        }
        // "A start tag whose tag name is one of caption, col, colgroup,
        // frame, head, tbody, td, tfoot, th, thead, tr" in the in-body mode
        // (§13.2.6.4.5): parse error; ignore the token.
        if name == "caption" || name == "col" || name == "colgroup"
            || name == "frame" || name == "head" || name == "tbody"
            || name == "td" || name == "tfoot" || name == "th"
            || name == "thead" || name == "tr" {
            recordTreeError("unexpected-start-tag-ignored")
            return
        }
        // "A start tag whose tag name is frameset" in the in-body mode
        // (§13.2.6.4.5): parse error. If the stack of open elements has only
        // one node on it, or if the second element on the stack is not a body
        // element (the fragment case, or a template element on the stack),
        // ignore the token. If the frameset-ok flag is "not ok", ignore the
        // token. Otherwise, remove the body element and pop to the html
        // element, then switch to the in-frameset mode.
        if name == "frameset" {
            recordTreeError("unexpected-start-tag-frameset-in-body")
            if openElements.count <= 1 || openElements[1].localName != "body"
                || openElements.contains(where: { $0.localName == "template" }) {
                return
            }
            // If the frameset-ok flag is "not ok", ignore the token
            // (§13.2.6.4.5).
            if !framesetOk {
                return
            }
            // Remove the body element from its parent and pop to the html
            // element, then insert the frameset and switch to in-frameset
            // (§13.2.6.4.5). The body is removed from the document tree, not
            // just the stack of open elements.
            if openElements.count >= 2 {
                let body = openElements[1]
                openElements.remove(at: 1)
                // Remove the body from its parent (the html element) in the
                // document tree.
                removeFromParent(body)
            }
            while openElements.count > 1 {
                openElements.removeLast()
            }
            let el = Element(namespace: .html, localName: "frameset")
            el.attributes = attrs
            appendChildToCurrent(.element(el))
            openElements.append(el)
            insertionMode = .inFrameset
            return
        }
        // "A start tag whose tag name is one of rb, rtc, rp, rt"
        // (§13.2.6.4.5): if the stack has a ruby element in scope, generate
        // implied end tags; if the current node is not now a ruby element,
        // this is a parse error; then insert the element.
        // "A start tag whose tag name is one of rb, rtc" (§13.2.6.4.5): if
        // the stack has a ruby element in scope, generate implied end tags;
        // if the current node is not now a ruby element, this is a parse
        // error; then insert the element.
        // "A start tag whose tag name is one of rp, rt" (§13.2.6.4.5): if the
        // stack has a ruby element in scope, generate implied end tags except
        // for rtc elements; if the current node is not now a rtc or ruby
        // element, this is a parse error; then insert the element.
        if name == "rb" || name == "rtc" || name == "rp" || name == "rt" {
            if hasInScope("ruby") {
                if name == "rp" || name == "rt" {
                    generateImpliedEndTags(except: "rtc")
                    if case .element(let current) = currentNode,
                       current.localName != "rtc", current.localName != "ruby" {
                        recordTreeError("unexpected-ruby-element-start-tag")
                    }
                } else {
                    generateImpliedEndTags()
                    if case .element(let current) = currentNode, current.localName != "ruby" {
                        recordTreeError("unexpected-ruby-element-start-tag")
                    }
                }
            }
            insertHTMLElement(name, attrs)
            return
        }
        // "A start tag whose tag name is option" (§13.2.6.4.5): if the stack
        // has a select element in scope, generate implied end tags except for
        // optgroup elements; if the stack has an option element in scope this
        // is a parse error; otherwise, if the current node is an option
        // element, pop it; reconstruct the active formatting elements; insert.
        // "A start tag whose tag name is select" (§13.2.6.4.5): if the stack
        // of open elements has a select element in scope, parse error and pop
        // until a select element has been popped (the token is not inserted);
        // otherwise, reconstruct the active formatting elements and insert the
        // select through the normal in-body path (which foster parents when
        // misnested in a table), then set the frameset-ok flag to "not ok".
        // "A start tag whose tag name is form" (§13.2.6.4.5): if the form
        // element pointer is not null and the parser is not parsing template
        // contents, parse error and ignore the token. Otherwise, close a p
        // element if one is in button scope, insert the form, and set the
        // form element pointer to it.
        if name == "form" {
            if formElementPointer != nil, templateInsertionModes.isEmpty {
                recordTreeError("unexpected-form-start-tag")
                return
            }
            if hasPInButtonScope() {
                generateImpliedEndTags(except: "p")
                if case .element(let c) = currentNode, c.localName == "p" {
                    while let top = openElements.last {
                        openElements.removeLast()
                        if top.localName == "p" { break }
                    }
                }
            }
            let el = Element(namespace: .html, localName: "form")
            el.attributes = attrs
            appendChildToCurrent(.element(el))
            openElements.append(el)
            formElementPointer = el
            return
        }
        if name == "select" {
            if hasInScope("select") {
                recordTreeError("unexpected-select-start-tag")
                while let top = openElements.last {
                    openElements.removeLast()
                    if top.localName == "select" { break }
                }
            } else {
                reconstructActiveFormattingElements()
                insertStartTagInBody(name, attrs)
            }
            return
        }
        if name == "option" {
            if hasInScope("select") {
                generateImpliedEndTags(except: "optgroup")
                if hasInScope("option") {
                    recordTreeError("unexpected-option-start-tag")
                } else if case .element(let current) = currentNode, current.localName == "option" {
                    openElements.removeLast()
                }
                reconstructActiveFormattingElements()
                insertHTMLElement(name, attrs)
            } else {
                // Outside a select, an option start tag still closes a
                // previous option element when it is the current node (the
                // html5lib tree builder's behavior; §13.2.6.4.5).
                if case .element(let current) = currentNode, current.localName == "option" {
                    openElements.removeLast()
                }
                insertHTMLElement(name, attrs)
            }
            return
        }
        // "A start tag whose tag name is optgroup" (§13.2.6.4.5): if the stack
        // has a select element in scope, generate implied end tags; if the
        // stack has an option or optgroup element in scope this is a parse
        // error; otherwise, if the current node is an option element, pop it;
        // reconstruct the active formatting elements; insert.
        if name == "optgroup" {
            if hasInScope("select") {
                generateImpliedEndTags()
                if hasInScope("option") || hasInScope("optgroup") {
                    recordTreeError("unexpected-optgroup-start-tag")
                } else if case .element(let current) = currentNode, current.localName == "option" {
                    openElements.removeLast()
                }
                reconstructActiveFormattingElements()
                insertHTMLElement(name, attrs)
            } else {
                insertHTMLElement(name, attrs)
            }
            return
        }
        // "A start tag whose tag name is button" (§13.2.6.4.5): if the
        // stack has a button element in scope, parse error, generate implied
        // end tags, and pop until a button has been popped; then insert.
        if name == "button" {
            if hasInScope("button") {
                recordTreeError("unexpected-button-start-tag-in-existing-button")
                generateImpliedEndTags()
                popUntil("button")
            }
            reconstructActiveFormattingElements()
            insertHTMLElement(name, attrs)
            return
        }
        // "A start tag whose tag name is one of h1-h6" (§13.2.6.4.5): if
        // the stack has a p element in button scope, close a p element; if
        // the current node is a heading, pop it (a parse error); then
        // insert the heading.
        if isHeading(name) {
            if hasPInButtonScope() {
                generateImpliedEndTags()
                _ = popUntilP()
            }
            if case .element(let current) = currentNode, isHeading(current.localName) {
                recordTreeError("unexpected-heading-in-heading")
                openElements.removeLast()
            }
            insertHTMLElement(name, attrs)
            return
        }
        // "A start tag whose tag name is ... closes a p element" — the
        // close-a-p-element rule. The set is the block-level elements plus
        // p, li, dd, dt, and the headings (§13.2.6.4.5).
        // "A start tag whose tag name is body" in the in-body mode
        // (§13.2.6.4.5): a parse error; if the stack has a body element (the
        // second element) and no template element, merge the token's
        // attributes into the body element (an attribute is added only if the
        // body does not already have one with that name); otherwise ignore.
        if name == "body" {
            recordTreeError("unexpected-start-tag-after-implied-root")
            if openElements.count >= 2, openElements[1].localName == "body",
               !openElements.contains(where: { $0.localName == "template" }) {
                let bodyElement = openElements[1]
                for attr in attrs {
                    if !bodyElement.attributes.contains(where: { $0.name == attr.name }) {
                        bodyElement.attributes.append(attr)
                    }
                }
            }
            return
        }
        // "A start tag whose tag name is one of dd, dt, li" (§13.2.6.4.5):
        // set the frameset-ok flag to "not ok"; walk up the stack of open
        // elements looking for a dd, dt, or li element, stopping at a special
        // element that is not an address, div, or p; when one is found, close
        // it; then close a p element if one is in button scope; insert. For a
        // dd or dt start tag the walk closes the first dd or dt it finds; for
        // an li start tag it closes only an li.
        if name == "dd" || name == "dt" || name == "li" {
            // The set of elements this walk closes: dd and dt close either;
            // li closes only li.
            let closable: Set<String> = name == "li" ? ["li"] : ["dd", "dt"]
            var node = openElements.last
            while let current = node {
                if closable.contains(current.localName) {
                    let target = current.localName
                    generateImpliedEndTags(except: target)
                    if case .element(let c) = currentNode, c.localName != target {
                        recordTreeError("unexpected-list-item-start-tag")
                    }
                    while let top = openElements.last {
                        openElements.removeLast()
                        if top.localName == target { break }
                    }
                    break
                }
                if isSpecial(current),
                   current.localName != "address",
                   current.localName != "div",
                   current.localName != "p" {
                    break
                }
                node = openElements[openElements.firstIndex(where: { $0 === current })! - 1]
            }
            if hasPInButtonScope() {
                generateImpliedEndTags(except: "p")
                if case .element(let c) = currentNode, c.localName == "p" {
                    while let top = openElements.last {
                        openElements.removeLast()
                        if top.localName == "p" { break }
                    }
                }
            }
            insertHTMLElement(name, attrs)
            return
        }
        if closesAP(name) {
            // "If the stack of open elements has a p element in button scope,
            // then close a p element" (§13.2.6.4.5). Closing a p element means
            // "generate implied end tags, except for p elements; if the current
            // node is not a p element, parse error; repeatedly pop the current
            // node until a p element has been popped."
            if hasPInButtonScope() {
                generateImpliedEndTags(except: "p")
                if case .element(let current) = currentNode, current.localName == "p" {
                    // Pop until a p element has been popped.
                    while let top = openElements.last {
                        openElements.removeLast()
                        if top.localName == "p" { break }
                    }
                } else {
                    recordTreeError("unexpected-end-tag-after-implied-root")
                }
            }
            // Foster parenting (§13.2.6.5): when the current node is a table
            // section, the element is misnested in a table and is inserted
            // before the table instead of inside it.
            if let top = openElements.last, isTableSection(top) {
                let el = Element(namespace: .html, localName: name)
                el.attributes = attrs
                fosterParent(.element(el), before: top)
                if !isVoid(name) { openElements.append(el) }
                return
            }
            insertHTMLElement(name, attrs)
            return
        }
        // The rawtext elements in body (§13.2.6.4.5's "a start tag whose
        // tag name is textarea"): insert, push, and switch to text mode.
        // Inside foreign content, title and textarea are not rawtext: they
        // are inserted as foreign elements (§13.2.6.5), so the foreign
        // content path handles them instead.
        if (name == "textarea" || name == "title"), currentForeignNamespace() == nil {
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
        // "Any other start tag" that is a formatting element (§13.2.6.4.5):
        // reconstruct the active formatting elements, insert, and track it.
        if isFormattingElement(name) {
            insertFormattingElement(name, attrs)
            return
        }
        // "A start tag whose tag name is template" (§13.2.6.4.5): insert the
        // template with a content fragment and switch to the in-template
        // mode (§13.2.6.4.11).
        if name == "template" {
            let el = Element(namespace: .html, localName: "template")
            el.attributes = attrs
            el.content = DocumentFragment()
            appendChildToCurrent(.element(el))
            openElements.append(el)
            templateInsertionModes.append(.inBody)
            insertionMode = .inTemplate
            return
        }
        // "A start tag whose tag name is svg or math" (§13.2.6.4.5's "any
        // other start tag" in foreign content): insert the element in the
        // SVG or MathML namespace (§13.2.6.5's foreign content).
        if name == "svg" || name == "math" {
            let ns: Namespace = name == "svg" ? .svg : .mathML
            let el = Element(namespace: ns, localName: name)
            // Adjust the foreign attributes for the token (§13.2.6.5): the
            // namespaced attribute table and the namespace-specific
            // adjustments apply to the svg and math elements too.
            el.attributes = adjustForeignAttributes(attrs, namespace: ns)
            // Foster parenting (§13.2.6.5): when the current node is a table
            // section, the foreign element is misnested in a table and is
            // inserted before the table instead of inside it.
            if let top = openElements.last, isTableSection(top) {
                fosterParent(.element(el), before: top)
            } else {
                appendChildToCurrent(.element(el))
            }
            // A self-closing foreign element (§13.2.6.5's "if the token has
            // its self-closing flag set"): pop it immediately so it does not
            // establish foreign content for subsequent siblings.
            if selfClosing {
                // The element was just appended; pop it from the stack if it
                // was pushed. It was not pushed here, so nothing to pop.
            } else {
                openElements.append(el)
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
            "search", "section", "summary", "ul",
            "h1", "h2", "h3", "h4", "h5", "h6",
            "pre", "listing", "form", "li", "dd", "dt",
            // The void elements that close an open p in the conformance
            // suite (§13.2.6.4.5's close-a-p-element rule).
            "hr",
            // plaintext closes an open p (§13.2.6.4.5's "a start tag whose
            // tag name is plaintext").
            "plaintext",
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
    mutating func generateImpliedEndTags(except exception: String? = nil) {
        // "Generate implied end tags" (§13.2.6.2): while the current node's
        // tag name is one of the implied end tag elements (and not the
        // exception), pop it. The set is dd, dt, li, optgroup, option, p,
        // rb, rp, rt, rtc.
        let implied: Set<String> = [
            "dd", "dt", "li", "optgroup", "option", "p", "rb", "rp", "rt", "rtc",
        ]
        while let top = openElements.last,
              implied.contains(top.localName),
              top.localName != exception {
            openElements.removeLast()
        }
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
        // An html start tag outside the "before html" mode (§13.2.6.4's
        // "anything else" and the table/select/frameset modes) is ignored
        // when an html element is already in the stack of open elements:
        // there is only ever one html element in a document.
        if name == "html", openElements.contains(where: { $0.localName == "html" }) {
            return
        }
        // The attribute-count limit (the ROADMAP's "Fixed choices"): a huge
        // attribute list fails fast rather than exhausting memory.
        if let maxAttrs = limits.maxAttributeCount, attrs.count > maxAttrs {
            limitExceeded = true
            recordTreeError("attribute-count-limit-exceeded")
            return
        }
        let el = Element(namespace: .html, localName: name)
        el.attributes = attrs
        appendChildToCurrent(.element(el))
        // Void elements (§13.2.6.2's "void elements") are inserted but
        // never pushed onto the stack of open elements.
        if !isVoid(name) {
            openElements.append(el)
        }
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
        // Foreign content (§13.2.6.5): inside SVG or MathML, a CDATA
        // section is text, not a comment. The tokenizer emits it as a bogus
        // comment whose data is "[CDATA[...]]"; strip the markers and
        // insert the content as text when the current node is foreign.
        if let ns = currentForeignContentNamespace(),
           data.hasPrefix("[CDATA["), data.hasSuffix("]]") {
            let content = String(data.dropFirst("[CDATA[".count).dropLast(2))
            appendChildToCurrent(.text(Text(content)))
            return
        }
        appendChildToCurrent(.comment(Comment(data)))
    }

    /// The foreign namespace of the current node, if it is inside SVG or
    /// MathML content (§13.2.6.5), for the CDATA-as-text rule.
    func currentForeignContentNamespace() -> Namespace? {
        guard case .element(let current) = currentNode else { return nil }
        switch current.namespace {
        case .svg, .mathML: return current.namespace
        default: return nil
        }
    }

    mutating func insertText(_ text: String) {
        // Insert the character node (§13.2.6.4.5's "insert a character
        // token"): when the current node's last child is already a text
        // node, the characters are appended to it rather than starting a
        // new text node, so adjacent text merges.
        if case .element(let current) = currentNode,
           let lastIndex = current.children.indices.last,
           case .text(var existing) = current.children[lastIndex] {
            existing.data += text
            current.children[lastIndex] = .text(existing)
            return
        }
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
        // Foreign content (§13.2.6.5): when the current node is in the SVG
        // or MathML namespace and is not an HTML integration point, the new
        // element is inserted in the foreign namespace with its attributes
        // adjusted (§13.2.6.5's "insert a foreign element"). A fragment whose
        // context element is foreign (§13.4) establishes the same foreign
        // namespace, except for the HTML breakout tags, which stay in the HTML
        // namespace.
        let foreignNS: Namespace?
        if let currentNS = currentForeignNamespace() {
            foreignNS = currentNS
        } else if let fragNS = fragmentForeignNamespace,
                  openElements.isEmpty || openElements.last?.namespace == .html,
                  !isHTMLBreakoutTag(name, attrs: attrs) {
            foreignNS = fragNS
        } else {
            foreignNS = nil
        }
        if let currentNS = foreignNS {
            // The SVG tag-name adjustment (§13.2.6.5): the tokenizer
            // lowercases tag names, so restore the camelCase SVG element
            // names (foreignObject, clipPath, feBlend, and the others).
            let elementName = currentNS == .svg ? adjustSVGElementName(name) : name
            let el = Element(namespace: currentNS, localName: elementName)
            el.attributes = adjustForeignAttributes(attrs, namespace: currentNS)
            appendChildToCurrent(.element(el))
            if !isVoid(name) { openElements.append(el) }
            return
        }
        let el = Element(namespace: .html, localName: name)
        el.attributes = attrs
        // Foster parenting (§13.2.6.5): when the current node is a table
        // section, the element is misnested in a table and is inserted
        // before the table instead of inside it.
        if let top = openElements.last, isTableSection(top) {
            fosterParent(.element(el), before: top)
            if !isVoid(name) { openElements.append(el) }
            return
        }
        appendChildToCurrent(.element(el))
        // Void elements (§13.2.6.2's "void elements") are inserted but
        // never pushed onto the stack of open elements.
        if !isVoid(name) {
            openElements.append(el)
        }
    }

    /// The foreign namespace of the current node, if its children are
    /// inserted in a foreign namespace (§13.2.6.5's "the adjusted current
    /// node is not an HTML integration point"). Returns nil when the
    /// current node is an HTML integration point or not foreign.
    func currentForeignNamespace() -> Namespace? {
        guard case .element(let current) = currentNode else { return nil }
        // An HTML integration point inserts its children in the HTML
        // namespace, so there is no foreign namespace for them.
        if isHTMLIntegrationPoint(current) { return nil }
        switch current.namespace {
        case .svg, .mathML:
            return current.namespace
        default:
            return nil
        }
    }

    /// Whether an element is an HTML integration point (§13.2.6.5's "HTML
    /// integration points"): a MathML annotation-xml with an encoding
    /// attribute of "text/html" or "application/xhtml+xml", a MathML mi,
    /// mo, mn, ms, or mtext, or an SVG foreignObject, desc, or title.
    func isHTMLIntegrationPoint(_ element: Element) -> Bool {
        switch element.namespace {
        case .mathML:
            switch element.localName {
            case "mi", "mo", "mn", "ms", "mtext":
                return true
            case "annotation-xml":
                // An annotation-xml is an integration point when its
                // encoding attribute is "text/html" or
                // "application/xhtml+xml".
                if let encoding = element.attribute("encoding") {
                    let e = encoding.lowercased()
                    return e == "text/html" || e == "application/xhtml+xml"
                }
                return false
            default:
                return false
            }
        case .svg:
            return element.localName == "foreignObject"
                || element.localName == "desc"
                || element.localName == "title"
        default:
            return false
        }
    }

    /// Whether an element is a MathML text integration point (§13.2.6.5's
    /// "MathML text integration point"): mi, mo, mn, ms, or mtext.
    func isMathMLTextIntegrationPoint(_ element: Element) -> Bool {
        guard element.namespace == .mathML else { return false }
        switch element.localName {
        case "mi", "mo", "mn", "ms", "mtext": return true
        default: return false
        }
    }

    /// Whether a start tag is an HTML breakout tag in foreign content
    /// (§13.2.6.5's "a start tag whose tag name is one of ..." plus "a start
    /// tag whose tag name is font, if the token has any attributes named
    /// color, face, or size").
    func isHTMLBreakoutTag(_ name: String, attrs: [Attribute]) -> Bool {
        let breakout: Set<String> = [
            "b", "big", "blockquote", "body", "br", "center", "code", "dd",
            "div", "dl", "dt", "em", "embed", "h1", "h2", "h3", "h4", "h5",
            "h6", "head", "hr", "i", "img", "li", "listing", "menu", "meta",
            "nobr", "ol", "p", "pre", "ruby", "s", "small", "span", "strong",
            "strike", "sub", "sup", "table", "tt", "u", "ul", "var",
        ]
        if breakout.contains(name) { return true }
        if name == "font" {
            let names: Set<String> = Set(attrs.map { $0.name })
            if names.contains("color") || names.contains("face") || names.contains("size") {
                return true
            }
        }
        return false
    }

    /// Adjust a token's attributes for a foreign namespace (§13.2.6.5's
    /// "adjust MathML attributes" and "adjust SVG attributes"). The MathML
    /// adjustment case-fixes specific names; the SVG adjustment fixes the
    /// camelCase attribute names from the spec's table.
    func adjustForeignAttributes(_ attrs: [Attribute], namespace: Namespace) -> [Attribute] {
        // "Adjust foreign attributes for a token" (§13.2.6.5): first, the
        // namespaced attribute table fixes namespaced attributes (xlink and
        // xml attributes) into their prefix, local name, and namespace.
        var result = attrs.map { attr -> Attribute in
            if let ns = Self.namespacedAttributes[attr.name],
               attr.namespace == .html {
                return Attribute(namespace: ns.namespace, name: ns.localName, value: attr.value)
            }
            return attr
        }
        switch namespace {
        case .mathML:
            // "adjust MathML attributes": if an attribute is named
            // "definitionurl", change it to "definitionURL".
            result = result.map { attr in
                if attr.name.lowercased() == "definitionurl" {
                    return Attribute(namespace: attr.namespace, name: "definitionURL", value: attr.value)
                }
                return attr
            }
        case .svg:
            // "adjust SVG attributes": the table maps the lowercase name to
            // the element's camelCase name.
            result = result.map { attr in
                if attr.namespace == .html,
                   let adjusted = Self.svgAttributeAdjustments[attr.name.lowercased()] {
                    return Attribute(namespace: attr.namespace, name: adjusted, value: attr.value)
                }
                return attr
            }
        default:
            break
        }
        return result
    }

    /// The SVG attribute adjustment table (§13.2.6.5's "adjust SVG
    /// attributes"): the lowercase attribute name on the token maps to the
    /// element's camelCase attribute name.
    static let svgAttributeAdjustments: [String: String] = [
        "attributename": "attributeName",
        "attributetype": "attributeType",
        "basefrequency": "baseFrequency",
        "baseprofile": "baseProfile",
        "calcmode": "calcMode",
        "clippathunits": "clipPathUnits",
        "diffuseconstant": "diffuseConstant",
        "edgemode": "edgeMode",
        "filterunits": "filterUnits",
        "glyphref": "glyphRef",
        "gradienttransform": "gradientTransform",
        "gradientunits": "gradientUnits",
        "kernelmatrix": "kernelMatrix",
        "kernelunitlength": "kernelUnitLength",
        "keypoints": "keyPoints",
        "keysplines": "keySplines",
        "keytimes": "keyTimes",
        "lengthadjust": "lengthAdjust",
        "limitingconeangle": "limitingConeAngle",
        "markerheight": "markerHeight",
        "markerunits": "markerUnits",
        "markerwidth": "markerWidth",
        "maskcontentunits": "maskContentUnits",
        "maskunits": "maskUnits",
        "numoctaves": "numOctaves",
        "pathlength": "pathLength",
        "patterncontentunits": "patternContentUnits",
        "patterntransform": "patternTransform",
        "patternunits": "patternUnits",
        "pointsatx": "pointsAtX",
        "pointsaty": "pointsAtY",
        "pointsatz": "pointsAtZ",
        "preservealpha": "preserveAlpha",
        "preserveaspectratio": "preserveAspectRatio",
        "primitiveunits": "primitiveUnits",
        "refx": "refX",
        "refy": "refY",
        "repeatcount": "repeatCount",
        "repeatdur": "repeatDur",
        "requiredextensions": "requiredExtensions",
        "requiredfeatures": "requiredFeatures",
        "specularconstant": "specularConstant",
        "specularexponent": "specularExponent",
        "spreadmethod": "spreadMethod",
        "startoffset": "startOffset",
        "stddeviation": "stdDeviation",
        "stitchtiles": "stitchTiles",
        "surfacescale": "surfaceScale",
        "systemlanguage": "systemLanguage",
        "tablevalues": "tableValues",
        "targetx": "targetX",
        "targety": "targetY",
        "textlength": "textLength",
        "viewbox": "viewBox",
        "viewtarget": "viewTarget",
        "xchannelselector": "xChannelSelector",
        "ychannelselector": "yChannelSelector",
        "zoomandpan": "zoomAndPan",
    ]

    /// The SVG tag-name adjustment table (§13.2.6.5's "any other start tag"
    /// in foreign content): the lowercase tag name maps to the correct
    /// camelCase SVG element name.
    static let svgElementAdjustments: [String: String] = [
        "altglyph": "altGlyph",
        "altglyphdef": "altGlyphDef",
        "altglyphitem": "altGlyphItem",
        "animatecolor": "animateColor",
        "animatemotion": "animateMotion",
        "animatetransform": "animateTransform",
        "clippath": "clipPath",
        "feblend": "feBlend",
        "fecolormatrix": "feColorMatrix",
        "fecomponenttransfer": "feComponentTransfer",
        "fecomposite": "feComposite",
        "feconvolvematrix": "feConvolveMatrix",
        "fediffuselighting": "feDiffuseLighting",
        "fedisplacementmap": "feDisplacementMap",
        "fedistantlight": "feDistantLight",
        "fedropshadow": "feDropShadow",
        "feflood": "feFlood",
        "fefunca": "feFuncA",
        "fefuncb": "feFuncB",
        "fefuncg": "feFuncG",
        "fefuncr": "feFuncR",
        "fegaussianblur": "feGaussianBlur",
        "feimage": "feImage",
        "femerge": "feMerge",
        "femergenode": "feMergeNode",
        "femorphology": "feMorphology",
        "feoffset": "feOffset",
        "fepointlight": "fePointLight",
        "fespecularlighting": "feSpecularLighting",
        "fespotlight": "feSpotLight",
        "fetile": "feTile",
        "feturbulence": "feTurbulence",
        "foreignobject": "foreignObject",
        "glyphref": "glyphRef",
        "lineargradient": "linearGradient",
        "radialgradient": "radialGradient",
        "textpath": "textPath",
    ]

    /// Adjust an SVG element's tag name using the SVG tag-name adjustment
    /// table (§13.2.6.5). The tokenizer lowercases tag names, so this
    /// restores the correct camelCase SVG element names.
    func adjustSVGElementName(_ name: String) -> String {
        Self.svgElementAdjustments[name] ?? name
    }

    /// The namespaced attribute table (§13.2.6.5's "adjust foreign
    /// attributes for a token"): the attribute name maps to its prefix,
    /// local name, and namespace. This fixes the use of namespaced
    /// attributes, in particular the xlink and xml attributes.
    static let namespacedAttributes: [String: (prefix: String?, localName: String, namespace: Namespace)] = [
        "xlink:actuate": ("xlink", "actuate", .xlink),
        "xlink:arcrole": ("xlink", "arcrole", .xlink),
        "xlink:href": ("xlink", "href", .xlink),
        "xlink:role": ("xlink", "role", .xlink),
        "xlink:show": ("xlink", "show", .xlink),
        "xlink:title": ("xlink", "title", .xlink),
        "xlink:type": ("xlink", "type", .xlink),
        "xml:lang": ("xml", "lang", .xml),
        "xml:space": ("xml", "space", .xml),
        "xmlns": (nil, "xmlns", .other("xmlns")),
        "xmlns:xlink": ("xlink", "xmlns", .other("xmlns")),
    ]

    // MARK: - The adoption agency algorithm (§13.2.6.4.5's "an end tag
    // whose tag name is ...", the formatting elements)

    /// The formatting elements that trigger the adoption agency algorithm
    /// (§13.2.6.4.5's "an end tag whose tag name is ..."): the list of
    /// active formatting elements plus a few others.
    func isFormattingElement(_ name: String) -> Bool {
        let formatting: Set<String> = [
            "a", "b", "big", "code", "em", "font", "i", "nobr", "s", "small",
            "strike", "strong", "tt", "u",
        ]
        return formatting.contains(name)
    }

    /// Insert a formatting element (§13.2.6.4.5's "any other start tag"):
    /// reconstruct the active formatting elements, insert the element, and
    /// add it to the list of active formatting elements.
    mutating func insertFormattingElement(_ name: String, _ attrs: [Attribute]) {
        reconstructActiveFormattingElements()
        // Foreign content (§13.2.6.5): when the current node is in the SVG
        // or MathML namespace and is not an HTML integration point, the new
        // element is inserted in the foreign namespace with its attributes
        // adjusted, even when it is a formatting element. A fragment whose
        // context element is foreign (§13.4) establishes the same foreign
        // namespace, except for the HTML breakout tags.
        let foreignNS: Namespace?
        if let currentNS = currentForeignNamespace() {
            foreignNS = currentNS
        } else if let fragNS = fragmentForeignNamespace,
                  openElements.isEmpty || openElements.last?.namespace == .html,
                  !isHTMLBreakoutTag(name, attrs: attrs) {
            foreignNS = fragNS
        } else {
            foreignNS = nil
        }
        if let currentNS = foreignNS {
            // The SVG tag-name adjustment (§13.2.6.5): the tokenizer
            // lowercases tag names, so restore the camelCase SVG element
            // names (foreignObject, clipPath, feBlend, and the others).
            let elementName = currentNS == .svg ? adjustSVGElementName(name) : name
            let el = Element(namespace: currentNS, localName: elementName)
            el.attributes = adjustForeignAttributes(attrs, namespace: currentNS)
            appendChildToCurrent(.element(el))
            if !isVoid(name) { openElements.append(el) }
            return
        }
        let el = Element(namespace: .html, localName: name)
        el.attributes = attrs
        appendChildToCurrent(.element(el))
        openElements.append(el)
        activeFormattingElements.append(.element(el))
        // The list is capped at the last marker plus three entries.
        trimActiveFormattingElements()
    }

    /// Reconstruct the active formatting elements (§13.2.6.4.2's "the
    /// procedure for reconstructing the active formatting elements").
    mutating func reconstructActiveFormattingElements() {
        // "Reconstruct the active formatting elements" (§13.2.6.4.2): if the
        // list is empty, or the last entry is a marker or an element already
        // in the stack of open elements, there is nothing to reconstruct.
        guard !activeFormattingElements.isEmpty else { return }
        if case .marker = activeFormattingElements.last { return }
        if case .element(let last) = activeFormattingElements.last,
           openElements.contains(where: { $0 === last }) {
            return
        }

        // entry starts at the last element.
        var entryIndex = activeFormattingElements.count - 1

        // Rewind: move entry one earlier while the earlier entry is neither a
        // marker nor an element in the stack of open elements. When we stop,
        // the reconstruction starts at the entry after the one we stopped on.
        while entryIndex > 0 {
            let prev = activeFormattingElements[entryIndex - 1]
            switch prev {
            case .marker:
                entryIndex -= 1
                entryIndex += 1 // reconstruction starts after the marker
            case .element(let e):
                if openElements.contains(where: { $0 === e }) {
                    entryIndex -= 1
                    entryIndex += 1 // reconstruction starts after this element
                } else {
                    entryIndex -= 1 // rewind further
                    continue
                }
            }
            break
        }

        // Advance/Create: insert a clone of each entry from entryIndex to the
        // end, replacing each list entry with its clone.
        while entryIndex < activeFormattingElements.count {
            guard case .element(let entry) = activeFormattingElements[entryIndex] else {
                entryIndex += 1
                continue
            }
            let clone = cloneElement(entry)
            appendChildToCurrent(.element(clone))
            openElements.append(clone)
            activeFormattingElements[entryIndex] = .element(clone)
            entryIndex += 1
        }
    }

    /// Trim the list of active formatting elements to the last marker plus
    /// three entries (§13.2.6.4.5's "if the list of active formatting
    /// elements is above that entry, then ...").
    mutating func trimActiveFormattingElements() {
        // Count back to the last marker; if more than three entries follow
        // it, remove the excess.
        var lastMarkerIndex = -1
        for (i, entry) in activeFormattingElements.enumerated().reversed() {
            if case .marker = entry { lastMarkerIndex = i; break }
        }
        let entriesAfterMarker = activeFormattingElements.count - 1 - lastMarkerIndex
        if entriesAfterMarker > 3 {
            let removeCount = entriesAfterMarker - 3
            activeFormattingElements.removeFirst(lastMarkerIndex + 1 + removeCount)
        }
    }

    /// The adoption agency algorithm (§13.2.6.4.5's "an end tag whose tag
    /// name is ..." for a formatting element). This is the full algorithm
    /// from the spec: the outer loop, the formattingElement search,
    /// furthestBlock, commonAncestor, the bookmark, the inner loop's node
    /// cloning, and the final insertion.
    mutating func adoptionAgencyAlgorithm(_ subject: String) {
        // 1. If the current node is an HTML element whose tag name is
        // subject, and it is not in the list of active formatting elements,
        // pop it and return.
        if case .element(let current) = currentNode, current.localName == subject,
           !activeFormattingElements.contains(where: {
               if case .element(let e) = $0 { return e === current } else { return false }
           }) {
            openElements.removeLast()
            return
        }
        var outerLoopCounter = 0
        while true {
            if outerLoopCounter >= 8 { return }
            outerLoopCounter += 1
            // 2. formattingElement: the last element in the list between the
            // last marker (or start) and the end with the tag name subject.
            guard let formattingElement = lastFormattingElement(subject) else {
                // No such element: act as "any other end tag".
                if let index = openElements.lastIndex(where: { $0.localName == subject }) {
                    openElements.removeLast(openElements.count - index)
                }
                return
            }
            // 3. If formattingElement is not in the stack, parse error,
            // remove from list, return.
            guard let feIndex = openElements.firstIndex(where: { $0 === formattingElement }) else {
                removeFromActiveFormatting(formattingElement)
                return
            }
            // 4. If formattingElement is in the stack but not in scope,
            // parse error, return.
            if !isInScope(formattingElement) { return }
            // 5. If formattingElement is not the current node, parse error
            // (but do not return).
            // 6. furthestBlock: the topmost node lower in the stack than
            // formattingElement that is a special element.
            guard let furthestBlock = furthestBlockElement(below: feIndex) else {
                // 7. No furthestBlock: pop until formattingElement is
                // popped, remove it from the list, return.
                while let top = openElements.last, top !== formattingElement {
                    openElements.removeLast()
                }
                if openElements.last === formattingElement {
                    openElements.removeLast()
                }
                removeFromActiveFormatting(formattingElement)
                return
            }
            // 8. commonAncestor: the element immediately above
            // formattingElement in the stack.
            guard feIndex > 0 else { return }
            let commonAncestor = openElements[feIndex - 1]
            // 9. bookmark: note formattingElement's position in the list.
            var bookmark = activeFormattingElements.firstIndex(where: {
                if case .element(let e) = $0 { return e === formattingElement } else { return false }
            })
            // 10. node and lastNode = furthestBlock.
            var node = furthestBlock
            var lastNode: Element? = furthestBlock
            // 11. inner loop.
            var innerLoopCounter = 0
            var bookmarkMoved = false
            while true {
                innerLoopCounter += 1
                // node = the element immediately above node in the stack.
                guard let nodeIndex = openElements.firstIndex(where: { $0 === node }) else {
                    break
                }
                guard nodeIndex > 0 else { break }
                node = openElements[nodeIndex - 1]
                if node === formattingElement { break }
                if innerLoopCounter > 3,
                   let idx = activeFormattingElements.firstIndex(where: {
                       if case .element(let e) = $0 { return e === node } else { return false }
                   }) {
                    activeFormattingElements.remove(at: idx)
                }
                if !activeFormattingElements.contains(where: {
                    if case .element(let e) = $0 { return e === node } else { return false }
                }) {
                    // Remove node from the stack and continue.
                    if let ni = openElements.firstIndex(where: { $0 === node }) {
                        openElements.remove(at: ni)
                    }
                    continue
                }
                // Create a clone of node, replace it in the list and stack,
                // and move node's children into the clone.
                let clone = cloneElement(node)
                if let idx = activeFormattingElements.firstIndex(where: {
                    if case .element(let e) = $0 { return e === node } else { return false }
                }) {
                    activeFormattingElements[idx] = .element(clone)
                }
                if let ni = openElements.firstIndex(where: { $0 === node }) {
                    openElements[ni] = clone
                    // Move node's children into the clone.
                    clone.children = node.children
                    for child in clone.children {
                        if case .element(let e) = child { e.parent = .element(clone) }
                    }
                    node.children = []
                }
                // The "Keep" case (§13.2.6.4.5's inner loop): if lastNode is
                // non-null, append lastNode to node, then set lastNode to node.
                if let ln = lastNode {
                    ln.parent = .element(clone)
                    clone.children.append(.element(ln))
                }
                lastNode = clone
                node = clone
                if !bookmarkMoved, let bm = bookmark {
                    // Move the bookmark to immediately after the new node.
                    bookmark = bm + 1
                    bookmarkMoved = true
                }
            }
            // 12–17. The "Keep" case for a non-sanitizing parser
            // (§13.2.6.4.5). The formatting element stays where it is in the
            // tree but is left empty; the furthest block's subtree moves up to
            // be a sibling of the formatting element under the common
            // ancestor; a fresh clone of the formatting element becomes the
            // furthest block's only child; and the clone replaces the
            // formatting element in the list and the stack, immediately below
            // the furthest block.
            let newElement = cloneElement(formattingElement)

            // Move the furthest block's subtree up out of the formatting
            // element to be a child of the common ancestor (a sibling of
            // the formatting element). The formatting element is left where
            // it is but ends up empty.
            if let parent = furthestBlock.parent {
                if case .element(let formattingElementNode) = parent,
                   formattingElementNode === formattingElement {
                    // Remove the furthest block from the formatting element.
                    if let idx = formattingElementNode.children.firstIndex(where: {
                        if case .element(let e) = $0 { return e === furthestBlock } else { return false }
                    }) {
                        formattingElementNode.children.remove(at: idx)
                    }
                    // Add it to the common ancestor.
                    commonAncestor.children.append(.element(furthestBlock))
                    furthestBlock.parent = .element(commonAncestor)
                }
            }
            // The furthest block's existing children move into the fresh
            // clone.
            let furthestBlockChildren = furthestBlock.children
            furthestBlock.children = []
            for child in furthestBlockChildren {
                newElement.children.append(child)
                switch child {
                case .element(let e): e.parent = .element(newElement)
                default: break
                }
            }
            // The fresh clone becomes the furthest block's only child.
            furthestBlock.children.append(.element(newElement))
            newElement.parent = .element(furthestBlock)

            // Replace the formatting element with the clone in the list of
            // active formatting elements, at the bookmark position.
            removeFromActiveFormatting(formattingElement)
            if let bm = bookmark, bm <= activeFormattingElements.count {
                activeFormattingElements.insert(.element(newElement), at: bm)
            } else {
                activeFormattingElements.append(.element(newElement))
            }
            // Replace the formatting element with the clone in the stack,
            // immediately below the furthest block, so the furthest block
            // remains the current node for subsequent siblings (§13.2.6.4.5).
            if let fi = openElements.firstIndex(where: { $0 === formattingElement }) {
                openElements.remove(at: fi)
            }
            let fbIndex = openElements.firstIndex(where: { $0 === furthestBlock }) ?? openElements.count
            openElements.insert(newElement, at: fbIndex)
            return
        }
    }

    /// The last element in the list of active formatting elements with the
    /// given tag name, between the last marker (or start) and the end.
    func lastFormattingElement(_ name: String) -> Element? {
        var start = 0
        for i in stride(from: activeFormattingElements.count - 1, through: 0, by: -1) {
            if case .marker = activeFormattingElements[i] { start = i + 1; break }
        }
        for i in stride(from: activeFormattingElements.count - 1, through: start, by: -1) {
            if case .element(let e) = activeFormattingElements[i], e.localName == name {
                return e
            }
        }
        return nil
    }

    /// Remove an element from the list of active formatting elements.
    mutating func removeFromActiveFormatting(_ element: Element) {
        if let idx = activeFormattingElements.firstIndex(where: {
            if case .element(let e) = $0 { return e === element } else { return false }
        }) {
            activeFormattingElements.remove(at: idx)
        }
    }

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

    // MARK: - Table insertion modes (§13.2.6.4.7–§13.2.6.4.10)

    /// The in-table insertion mode (§13.2.6.4.7, the parts that apply).
    mutating func processInTable(_ token: Token) {
        switch token {
        case .startTag(let n, let attrs, _) where n == "form":
            // "A start tag whose tag name is form" in the in-table mode
            // (§13.2.6.4.7): parse error. If the form element pointer is not
            // null and the parser is not parsing template contents, ignore the
            // token. Otherwise, insert an HTML element for the token and set
            // the form element pointer to it.
            recordTreeError("unexpected-form-in-table")
            if formElementPointer != nil, templateInsertionModes.isEmpty {
                return
            }
            let el = Element(namespace: .html, localName: "form")
            el.attributes = attrs
            appendChildToCurrent(.element(el))
            openElements.append(el)
            formElementPointer = el
        case .startTag(let n, _, _) where n == "table":
            // "A start tag whose tag name is table" in the in-table mode
            // (§13.2.6.4.7): parse error. If the stack of open elements does
            // not have a table element in table scope, ignore the token.
            // Otherwise, pop until a table element has been popped, reset the
            // insertion mode appropriately, and reconsume.
            recordTreeError("unexpected-table-start-tag-in-table")
            if !hasInScope("table", tableScope: true) {
                return
            }
            while let top = openElements.last {
                openElements.removeLast()
                if top.localName == "table" { break }
            }
            resetInsertionModeAppropriately()
            process(token)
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
        case .startTag(let n, let attrs, _) where n == "caption":
            // "A start tag whose tag name is caption" (§13.2.6.4.7): insert
            // the caption element and switch to the in-caption mode.
            insertHTMLElement(n, attrs)
            insertionMode = .inCaption
        case .startTag(let n, let attrs, _) where n == "colgroup":
            // "A start tag whose tag name is colgroup" (§13.2.6.4.7): insert
            // the colgroup element and switch to the in-column-group mode.
            insertHTMLElement(n, attrs)
            insertionMode = .inColumnGroup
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
            // "An end tag whose tag name is one of td, th" (§13.2.6.4.10): if
            // the stack does not have an element in table scope with this tag
            // name, parse error and ignore. Otherwise, generate implied end
            // tags; if the current node is not an HTML element with this tag
            // name, parse error; pop until an HTML element with this tag name
            // has been popped; clear the list of active formatting elements up
            // to the last marker; switch to in-row.
            if !hasInScope(n, tableScope: true) {
                recordTreeError("unexpected-end-tag-in-cell")
                return
            }
            generateImpliedEndTags()
            if case .element(let current) = currentNode,
               current.namespace == .html, current.localName == n {
                // ok
            } else {
                recordTreeError("unexpected-end-tag-in-cell")
            }
            while let top = openElements.last {
                openElements.removeLast()
                if top.localName == n { break }
            }
            clearActiveFormattingElementsToLastMarker()
            insertionMode = .inRow
        case .startTag(let n, _, _)
            where n == "caption" || n == "col" || n == "colgroup"
            || n == "tbody" || n == "td" || n == "tfoot" || n == "th"
            || n == "thead" || n == "tr":
            // "A start tag whose tag name is one of caption, col, colgroup,
            // tbody, td, tfoot, th, thead, tr" (§13.2.6.4.10): close the cell
            // and reprocess the token.
            closeCell()
            process(token)
        case .endTag(let n)
            where n == "body" || n == "caption" || n == "col" || n == "colgroup"
            || n == "html":
            recordTreeError("unexpected-end-tag-in-cell")
            // Ignore the token.
        case .endTag(let n)
            where n == "table" || n == "tbody" || n == "tfoot"
            || n == "thead" || n == "tr":
            // If the stack does not have an element in table scope with this
            // tag name, parse error and ignore. Otherwise, close the cell and
            // reprocess the token.
            if hasInScope(n, tableScope: true) {
                closeCell()
                process(token)
            } else {
                recordTreeError("unexpected-end-tag-in-cell")
            }
        default:
            // "Anything else" (§13.2.6.4.10): process the token using the
            // rules for the in-body insertion mode.
            processInBody(token)
        }
    }

    /// Close the cell (§13.2.6.4.10's "close the cell"): generate implied end
    /// tags; if the current node is not a td or th element, parse error; pop
    /// until a td or th element has been popped; clear the list of active
    /// formatting elements up to the last marker; switch to the in-row mode.
    mutating func closeCell() {
        generateImpliedEndTags()
        if case .element(let current) = currentNode,
           current.localName == "td" || current.localName == "th" {
            // ok
        } else {
            recordTreeError("unexpected-close-cell")
        }
        while let top = openElements.last {
            openElements.removeLast()
            if top.localName == "td" || top.localName == "th" { break }
        }
        clearActiveFormattingElementsToLastMarker()
        insertionMode = .inRow
    }

    // MARK: - The template insertion mode (§13.2.6.4.11)

    /// The in-template insertion mode (§13.2.6.4.11): tokens are processed
    /// as if the insertion mode were the mode before the template was
    /// entered, but the children land in the template's content fragment.
    /// The simplified path inserts character and element tokens into the
    /// content fragment and pops the template on its end tag.
    mutating func processInTemplate(_ token: Token) {
        switch token {
        case .character(let text):
            insertIntoTemplateContent(.text(Text(text)))
        case .comment(let data):
            insertIntoTemplateContent(.comment(Comment(data)))
        case .endTag(let name) where name == "template":
            // Pop the template: pop the stack of open elements back to the
            // template element (the content elements above it are popped
            // first), clear the template content element stack, then return
            // to the mode on the stack of template insertion modes
            // (§13.2.6.4.11).
            while let top = openElements.last, top.localName != "template" {
                openElements.removeLast()
            }
            if openElements.last?.localName == "template" {
                openElements.removeLast()
            }
            templateContentElements.removeAll()
            if !templateInsertionModes.isEmpty {
                insertionMode = templateInsertionModes.removeLast()
            } else {
                insertionMode = .inBody
            }
        case .startTag(let name, let attrs, _):
            if name == "template" {
                // A nested template: insert it with its own content, and
                // push "in template" onto the stack of template insertion
                // modes (§13.2.6.4.11).
                let el = Element(namespace: .html, localName: "template")
                el.attributes = attrs
                el.content = DocumentFragment()
                insertIntoTemplateContent(.element(el))
                openElements.append(el)
                templateInsertionModes.append(.inTemplate)
                insertionMode = .inTemplate
                return
            }
            let el = Element(namespace: .html, localName: name)
            el.attributes = attrs
            // Insert into the current template's content fragment, following
            // the content element stack so siblings land at the right level.
            let parent: Element?
            if let top = templateContentElements.last {
                parent = top
            } else if case .element(let templateElement) = currentNode,
                      templateElement.localName == "template" {
                parent = templateElement
            } else {
                parent = nil
            }
            if let parent = parent, let content = parent.content {
                content.children.append(.element(el))
                el.parent = .element(parent)
            } else if case .element(let templateElement) = currentNode,
                      templateElement.localName == "template",
                      let content = templateElement.content {
                content.children.append(.element(el))
                el.parent = .element(templateElement)
            } else {
                appendChildToCurrent(.element(el))
            }
            if !isVoid(name) {
                openElements.append(el)
                templateContentElements.append(el)
            }
        case .endTag(let name):
            // An end tag inside a template's content (§13.2.6.4.11): pop the
            // content element stack and the main stack back to the element
            // with this name, if present.
            if let index = openElements.lastIndex(where: { $0.localName == name }),
               index >= openElements.firstIndex(where: { $0.localName == "template" }).map({ $0 + 1 }) ?? 0 {
                openElements.removeLast(openElements.count - index)
                while let top = templateContentElements.last, top.localName != name {
                    templateContentElements.removeLast()
                }
                if templateContentElements.last?.localName == name {
                    templateContentElements.removeLast()
                }
            }
        default:
            break
        }
    }

    /// Insert a node into the current template's content fragment
    /// (§13.2.6.4.11's "insert a node" into the template's content), at the
    /// level of the template content element stack top.
    mutating func insertIntoTemplateContent(_ node: Node) {
        if let top = templateContentElements.last {
            top.children.append(node)
            return
        }
        if case .element(let templateElement) = currentNode,
           templateElement.localName == "template",
           let content = templateElement.content {
            content.children.append(node)
        } else {
            appendChildToCurrent(node)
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
                // The default scope's boundaries (§13.2.5.12's "has an
                // element in scope"): applet, caption, html, table, td, th,
                // marquee, object, template. p is not a boundary.
                if isScopeBoundary(element) { return false }
            }
        }
        return false
    }
}