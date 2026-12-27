// the tree construction dispatch and the after-body, in-column-group, in-caption, and in-frameset insertion modes (§13.2.6.4), split from InsertionModes.swift (M10 step 2). No behavior change.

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
        case .inTableText:
            processInTableText(token)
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
            // "A character token that is one of [whitespace]" in the in-column-
            // group mode (§13.2.6.4.15): insert the character. Non-whitespace
            // characters fall to "anything else" (which pops the colgroup and
            // reconsumes in in-table, where they are foster parented).
            if text.allSatisfy({ $0 == "\t" || $0 == "\n" || $0 == "\u{0C}"
                                 || $0 == "\r" || $0 == " " }) {
                insertText(text)
            } else {
                // "Anything else": if the current node is not a colgroup
                // element, parse error, ignore. Otherwise, pop the current
                // node, switch to in-table, reprocess the token.
                if case .element(let current) = currentNode, current.localName == "colgroup" {
                    openElements.removeLast()
                    insertionMode = .inTable
                    process(token)
                } else {
                    recordTreeError("unexpected-token-in-column-group")
                }
            }
        case .comment(let data):
            // "A comment token" in the in-column-group mode (§13.2.6.4.15):
            // insert a comment.
            insertElementComment(data)
        case .processingInstruction(let target, let data):
            // "A processing instruction token" in the in-column-group mode
            // (§13.2.6.4.15): insert a processing instruction. The Node enum
            // has no processing-instruction case, so the PI is inserted as a
            // comment whose data is "?" + target + data + "?".
            insertElementComment("?\(target)\(data)?")
        case .doctype:
            // "A DOCTYPE token" in the in-column-group mode (§13.2.6.4.15):
            // parse error, ignore the token.
            recordTreeError("unexpected-doctype-in-column-group")
        case .startTag(let name, let attrs, _) where name == "html":
            // "A start tag whose tag name is html" in the in-column-group mode
            // (§13.2.6.4.15): process the token using the in-body rules.
            processInBody(token)
        case .startTag(let name, let attrs, _) where name == "col":
            // "A start tag whose tag name is col" (§13.2.6.4.15): insert the
            // col element (a void element, inserted and immediately popped).
            let col = Element(namespace: .html, localName: "col")
            col.attributes = attrs
            col.parent = currentNode
            appendChildToCurrent(.element(col))
        case .startTag(let name, _, _) where name == "template":
            // "A start tag whose tag name is template" in the in-column-group
            // mode (§13.2.6.4.15): process the token using the in-head rules.
            processInHead(token)
        case .endTag(let name) where name == "template":
            // "An end tag whose tag name is template" in the in-column-group
            // mode (§13.2.6.4.15): process the token using the in-head rules.
            processInHead(token)
        case .endTag(let name) where name == "colgroup":
            // "An end tag whose tag name is colgroup" (§13.2.6.4.15): if the
            // current node is not a colgroup element, parse error, ignore.
            // Otherwise, pop the current node and switch to in-table.
            if case .element(let current) = currentNode, current.localName == "colgroup" {
                openElements.removeLast()
                insertionMode = .inTable
            } else {
                recordTreeError("unexpected-colgroup-end-tag-in-column-group")
            }
        case .endTag(let name) where name == "col":
            // "An end tag whose tag name is col" (§13.2.6.4.15): parse error,
            // ignore the token.
            recordTreeError("unexpected-col-end-tag-in-column-group")
        default:
            // "Anything else" (§13.2.6.4.15): if the current node is not a
            // colgroup element, parse error, ignore. Otherwise, pop the current
            // node, switch to in-table, reprocess the token.
            if case .element(let current) = currentNode, current.localName == "colgroup" {
                openElements.removeLast()
                insertionMode = .inTable
                process(token)
            } else {
                recordTreeError("unexpected-token-in-column-group")
            }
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
            // tbody, td, tfoot, th, thead, tr" (§13.2.6.4.13): if the stack
            // of open elements does not have a caption element in table scope,
            // this is a parse error; ignore the token (fragment case).
            // Otherwise, generate implied end tags; if the current node is not
            // a caption element, parse error; pop until a caption element has
            // been popped; clear the list of active formatting elements up to
            // the last marker; switch to in-table; reprocess the token.
            if !hasInTableScope("caption") {
                recordTreeError("unexpected-table-element-in-caption")
                return
            }
            generateImpliedEndTags()
            if case .element(let current) = currentNode, current.localName != "caption" {
                recordTreeError("unexpected-table-element-in-caption")
            }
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
            // "A start tag whose tag name is noframes" in the in-frameset
            // mode (§13.2.6.4.18): process the token using the in-head rules,
            // but the text mode it switches to must return to in-frameset
            // (not in-head) when the noframes content ends, so the frameset
            // stays the current node and a following </frameset> pops it.
            previousModeBeforeText = .inFrameset
            processInHead(token)
            if case .text = insertionMode {
                previousModeBeforeText = .inFrameset
            }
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
        // Flush any pending table character tokens (§13.2.6.4.10): the
        // end-of-file token is a non-character token, so the in-table text
        // mode flushes them before the parse ends.
        if !pendingTableCharacterTokens.isEmpty {
            flushPendingTableCharacterTokens()
            insertionMode = originalInsertionModeBeforeTableText
        }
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
}
