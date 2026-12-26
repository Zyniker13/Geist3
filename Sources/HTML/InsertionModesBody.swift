// the in-body insertion mode and its start-tag handling (§13.2.6.4.5), split from InsertionModes.swift (M10 step 2). No behavior change.

import Foundation

extension TreeBuilder {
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

}
