// the table insertion modes (§13.2.6.4.7–§13.2.6.4.10), split from InsertionModes.swift (M10 step 2). No behavior change.

import Foundation

extension TreeBuilder {
    // MARK: - Table insertion modes (§13.2.6.4.7–§13.2.6.4.10)

    /// The in-table insertion mode (§13.2.6.4.7, the parts that apply).
    mutating func processInTable(_ token: Token) {
        switch token {
        case .startTag(let n, let attrs, _) where n == "style" || n == "script":
            // "A start tag whose tag name is one of style, script" in the
            // in-table mode (§13.2.6.4.7): process the token using the in-head
            // rules, but insert the element at the current node (inside the
            // table) and return to the in-table mode when its rawtext content
            // ends (the in-head rule would return to in-head, breaking the
            // table context).
            let el = Element(namespace: .html, localName: n)
            el.attributes = attrs
            appendChildToCurrent(.element(el))
            openElements.append(el)
            previousModeBeforeText = .inTable
            insertionMode = .text
        case .startTag(let n, let attrs, _) where n == "template":
            // "A start tag whose tag name is template" in the in-table mode
            // (§13.2.6.4.7): process the token using the in-head rules, but
            // push "in table" (not "in head") onto the stack of template
            // insertion modes so the template's content returns to the table.
            let el = Element(namespace: .html, localName: "template")
            el.attributes = attrs
            el.content = DocumentFragment()
            appendChildToCurrent(.element(el))
            openElements.append(el)
            templateInsertionModes.append(.inTable)
            insertionMode = .inTemplate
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
        case .startTag(let n, let attrs, _) where n == "input":
            // "A start tag whose tag name is input" in the in-table mode
            // (§13.2.6.4.7): if the token has no "type" attribute, or its
            // value is not "hidden" (case-insensitive), act as "anything else"
            // (foster parent). Otherwise, parse error, insert the input, and
            // immediately pop it.
            let typeAttr = attrs.first { $0.name == "type" }?.value.lowercased()
            if typeAttr != "hidden" {
                recordTreeError("unexpected-input-in-table")
                fosterParentingEnabled = true
                insertionMode = .inBody
                processInBody(token)
                fosterParentingEnabled = false
                return
            }
            recordTreeError("unexpected-hidden-input-in-table")
            insertHTMLElement(n, attrs)
            if let top = openElements.last, top.localName == "input" {
                openElements.removeLast()
            }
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
            // "An end tag whose tag name is table" in the in-table mode
            // (§13.2.6.4.7): if the stack of open elements does not have a
            // table element in table scope, this is a parse error; ignore the
            // token (the insertion mode stays in table). Otherwise, pop until
            // a table element has been popped and reset the insertion mode
            // appropriately.
            if !hasInScope("table", tableScope: true) {
                recordTreeError("unexpected-table-end-tag-in-table")
                return
            }
            while let top = openElements.last {
                openElements.removeLast()
                if top.localName == "table" { break }
            }
            resetInsertionModeAppropriately()
        case .character(let text):
            // "A character token, if the current node is table, tbody,
            // template, tfoot, thead, or tr element" (§13.2.6.4.7): switch to
            // the in-table text mode and reprocess the token. Otherwise
            // ("anything else"): parse error, enable foster parenting, process
            // the token using the in-body rules, then disable foster parenting.
            if let top = openElements.last, isTableSection(top) {
                originalInsertionModeBeforeTableText = .inTable
                insertionMode = .inTableText
                processInTableText(token)
                return
            }
            recordTreeError("unexpected-character-in-table")
            fosterParentingEnabled = true
            insertionMode = .inBody
            processInBody(token)
            fosterParentingEnabled = false
        default:
            // "Anything else" in the in-table mode (§13.2.6.4.7): parse
            // error, enable foster parenting, process the token using the
            // in-body rules, then disable foster parenting.
            recordTreeError("unexpected-token-in-table")
            fosterParentingEnabled = true
            insertionMode = .inBody
            processInBody(token)
            fosterParentingEnabled = false
        }
    }

    /// The in-table-body insertion mode (§13.2.6.4.8, the parts that apply).
    mutating func processInTableBody(_ token: Token) {
        switch token {
        case .startTag(let n, let attrs, _) where n == "tr":
            // "A start tag whose tag name is tr" in the in-table-body mode
            // (§13.2.6.4.13): clear the stack back to a table body context,
            // insert the tr, switch to in-row.
            clearStackToTableBodyContext()
            insertHTMLElement(n, attrs)
            insertionMode = .inRow
        case .startTag(let n, let attrs, _) where n == "td" || n == "th":
            // "A start tag whose tag name is one of th, td" in the in-table-body
            // mode (§13.2.6.4.13): parse error; clear the stack back to a table
            // body context, insert a tr, switch to in-row, reprocess the token.
            recordTreeError("unexpected-cell-in-table-body")
            clearStackToTableBodyContext()
            insertHTMLElement("tr", [])
            insertionMode = .inRow
            processInRow(token)
        case .startTag(let n, _, _)
            where n == "caption" || n == "col" || n == "colgroup"
            || n == "tbody" || n == "tfoot" || n == "thead":
            // "A start tag whose tag name is one of caption, col, colgroup,
            // tbody, tfoot, thead" in the in-table-body mode (§13.2.6.4.13): if
            // the stack does not have a tbody, thead, or tfoot element in table
            // scope, parse error, ignore the token. Otherwise, clear the stack
            // back to a table body context, pop the current node, switch to
            // in-table, reprocess the token.
            if !hasInTableScope("tbody") && !hasInTableScope("thead")
                && !hasInTableScope("tfoot") {
                recordTreeError("unexpected-table-start-tag-in-table-body")
                return
            }
            clearStackToTableBodyContext()
            if let top = openElements.last {
                openElements.removeLast()
                _ = top
            }
            insertionMode = .inTable
            process(token)
        case .endTag(let n) where n == "tbody" || n == "tfoot" || n == "thead":
            // "An end tag whose tag name is one of tbody, tfoot, thead" in the
            // in-table-body mode (§13.2.6.4.13): if the stack does not have an
            // element in table scope with this tag name, parse error, ignore.
            // Otherwise, clear the stack back to a table body context, pop the
            // current node, switch to in-table.
            if !hasInTableScope(n) {
                recordTreeError("unexpected-end-tag-in-table-body")
                return
            }
            clearStackToTableBodyContext()
            if openElements.last?.localName == n {
                openElements.removeLast()
            }
            insertionMode = .inTable
        case .endTag(let n) where n == "table":
            // "An end tag whose tag name is table" in the in-table-body mode
            // (§13.2.6.4.13): if the stack does not have a tbody, thead, or
            // tfoot element in table scope, parse error, ignore. Otherwise,
            // clear the stack back to a table body context, pop the current
            // node, switch to in-table, reprocess the token.
            if !hasInTableScope("tbody") && !hasInTableScope("thead")
                && !hasInTableScope("tfoot") {
                recordTreeError("unexpected-end-tag-table-in-table-body")
                return
            }
            clearStackToTableBodyContext()
            if let top = openElements.last {
                openElements.removeLast()
                _ = top
            }
            insertionMode = .inTable
            process(token)
        case .endTag(let n) where n == "body" || n == "caption" || n == "col"
            || n == "colgroup" || n == "html" || n == "td" || n == "th"
            || n == "tr":
            // "An end tag whose tag name is one of body, caption, col,
            // colgroup, html, td, th, tr" in the in-table-body mode
            // (§13.2.6.4.13): parse error, ignore the token.
            recordTreeError("unexpected-end-tag-in-table-body")
        case .character(let text):
            // "Anything else" in the in-table-body mode (§13.2.6.4.13): process
            // the token using the in-table rules.
            insertionMode = .inTable
            processInTable(token)
        default:
            // "Anything else" in the in-table-body mode (§13.2.6.4.13): process
            // the token using the in-table rules.
            insertionMode = .inTable
            processInTable(token)
        }
    }

    /// Clear the stack back to a table body context (§13.2.6.4.13): while the
    /// current node is not a tbody, tfoot, thead, template, or html element,
    /// pop the current node off the stack of open elements.
    mutating func clearStackToTableBodyContext() {
        while let top = openElements.last {
            if top.localName == "tbody" || top.localName == "tfoot"
                || top.localName == "thead" || top.localName == "template"
                || top.localName == "html" { break }
            openElements.removeLast()
        }
    }

    /// The in-row insertion mode (§13.2.6.4.9, the parts that apply).
    mutating func processInRow(_ token: Token) {
        switch token {
        case .startTag(let n, let attrs, _) where n == "td" || n == "th":
            // "A start tag whose tag name is one of th, td" in the in-row
            // mode (§13.2.6.4.14): clear the stack back to a table row
            // context, insert the element, switch to in-cell, and insert a
            // marker at the end of the list of active formatting elements.
            clearStackToTableRowContext()
            insertHTMLElement(n, attrs)
            insertionMode = .inCell
            activeFormattingElements.append(.marker)
        case .endTag(let n) where n == "tr":
            // "An end tag whose tag name is tr" in the in-row mode
            // (§13.2.6.4.14): if the stack does not have a tr element in
            // table scope, parse error and ignore. Otherwise, clear the stack
            // back to a table row context, pop the current node (the tr), and
            // switch to in-table-body.
            if !hasInScope("tr", tableScope: true) {
                recordTreeError("unexpected-end-tag-tr-in-row")
                return
            }
            clearStackToTableRowContext()
            if openElements.last?.localName == "tr" {
                openElements.removeLast()
            }
            insertionMode = .inTableBody
        case .startTag(let n, _, _)
            where n == "caption" || n == "col" || n == "colgroup"
            || n == "tbody" || n == "tfoot" || n == "thead" || n == "tr":
            // "A start tag whose tag name is one of caption, col, colgroup,
            // tbody, tfoot, thead, tr" in the in-row mode (§13.2.6.4.14): if
            // the stack does not have a tr element in table scope, parse error
            // and ignore. Otherwise, clear the stack back to a table row
            // context, pop the current node (the tr), switch to in-table-body,
            // and reprocess the token.
            if !hasInScope("tr", tableScope: true) {
                recordTreeError("unexpected-start-tag-in-row")
                return
            }
            clearStackToTableRowContext()
            if openElements.last?.localName == "tr" {
                openElements.removeLast()
            }
            insertionMode = .inTableBody
            processInTableBody(token)
        case .endTag(let n) where n == "table":
            // "An end tag whose tag name is table" in the in-row mode
            // (§13.2.6.4.14): same as the start-tag rule above.
            if !hasInScope("tr", tableScope: true) {
                recordTreeError("unexpected-end-tag-table-in-row")
                return
            }
            clearStackToTableRowContext()
            if openElements.last?.localName == "tr" {
                openElements.removeLast()
            }
            insertionMode = .inTableBody
            processInTableBody(token)
        case .endTag(let n) where n == "tbody" || n == "tfoot" || n == "thead":
            // "An end tag whose tag name is one of tbody, tfoot, thead" in
            // the in-row mode (§13.2.6.4.14): if the stack does not have an
            // element in table scope with this tag name, parse error and
            // ignore. If the stack does not have a tr element in table scope,
            // ignore. Otherwise, clear the stack back to a table row context,
            // pop the current node (the tr), switch to in-table-body, and
            // reprocess the token.
            if !hasInScope(n, tableScope: true) {
                recordTreeError("unexpected-end-tag-in-row")
                return
            }
            if !hasInScope("tr", tableScope: true) {
                return
            }
            clearStackToTableRowContext()
            if openElements.last?.localName == "tr" {
                openElements.removeLast()
            }
            insertionMode = .inTableBody
            processInTableBody(token)
        case .endTag(let n) where n == "body" || n == "caption" || n == "col"
            || n == "colgroup" || n == "html" || n == "td" || n == "th":
            // "An end tag whose tag name is one of body, caption, col,
            // colgroup, html, td, th" in the in-row mode (§13.2.6.4.14):
            // parse error, ignore the token.
            recordTreeError("unexpected-end-tag-in-row")
        case .character(let text):
            // "Anything else" in the in-row mode (§13.2.6.4.14): process the
            // token using the in-table rules.
            insertionMode = .inTable
            processInTable(token)
        default:
            // "Anything else" in the in-row mode (§13.2.6.4.14): process the
            // token using the in-table rules.
            insertionMode = .inTable
            processInTable(token)
        }
    }

    /// Clear the stack back to a table row context (§13.2.6.4.14): while the
    /// current node is not a tr, template, or html element, pop the current
    /// node off the stack of open elements.
    mutating func clearStackToTableRowContext() {
        while let top = openElements.last {
            if top.localName == "tr" || top.localName == "template"
                || top.localName == "html" { break }
            openElements.removeLast()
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


    /// The in-table text insertion mode (§13.2.6.4.10): a NUL character is
    /// ignored; any other character token is appended to the pending table
    /// character tokens; anything else flushes the pending tokens (foster-
    /// parenting the non-whitespace ones via the in-table "anything else"
    /// rules, or inserting the whitespace ones), then returns to the original
    /// insertion mode and reprocesses the token.
    mutating func processInTableText(_ token: Token) {
        switch token {
        case .character(let text):
            if text == "\u{0000}" {
                recordTreeError("unexpected-null-in-table-text")
                return
            }
            pendingTableCharacterTokens.append(text)
        default:
            // Flush the pending table character tokens.
            flushPendingTableCharacterTokens()
            insertionMode = originalInsertionModeBeforeTableText
            process(token)
        }
    }

    /// Flush the pending table character tokens (§13.2.6.4.10): if any is a
    /// non-ASCII-whitespace character token, this is a parse error and the
    /// tokens are reprocessed using the in-table "anything else" rules (which
    /// foster parent them); otherwise the characters are inserted as-is.
    mutating func flushPendingTableCharacterTokens() {
        let pending = pendingTableCharacterTokens
        pendingTableCharacterTokens = []
        let hasNonWhitespace = pending.contains { text in
            !text.allSatisfy({ $0 == "\t" || $0 == "\n" || $0 == "\u{0C}"
                              || $0 == "\r" || $0 == " " })
        }
        if hasNonWhitespace {
            recordTreeError("unexpected-char-in-table")
            fosterParentingEnabled = true
            for text in pending {
                insertionMode = .inBody
                processInBody(.character(text))
            }
            fosterParentingEnabled = false
        } else {
            for text in pending {
                insertText(text)
            }
        }
    }
}
