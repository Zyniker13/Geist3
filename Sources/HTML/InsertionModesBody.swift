// the in-body insertion mode and its start-tag handling (§13.2.6.4.5), split from InsertionModes.swift (M10 step 2). No behavior change.

import Foundation

extension TreeBuilder {
    mutating func processInBody(_ token: Token) {
        switch token {
        case .character(let text):
            insertTextInBody(text)
        case .comment(let data):
            insertElementComment(data)
        case .processingInstruction(let target, let data):
            // "A processing instruction token" in the in-body mode
            // (§13.2.6.4.5): insert a processing instruction. The Node enum
            // has no processing-instruction case, so the PI is inserted as a
            // comment whose data is "?" + target + data + "?" (the PI's target
            // and data joined, wrapped in question marks).
            insertElementComment("?\(target)\(data)?")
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
        // §13.2.6.4.5's character token rules: both the whitespace and the
        // "any other" cases reconstruct the active formatting elements before
        // inserting the character. A U+0000 NULL is a parse error and is
        // ignored (but the tokenizer already replaces those in most contexts).
        if !text.allSatisfy({ $0 == "\t" || $0 == "\n" || $0 == "\u{0C}"
                             || $0 == "\r" || $0 == " " }) {
            framesetOk = false
        }
        reconstructActiveFormattingElements()
        // Foreign content (§13.2.6.5): "A character token that is U+0000 NULL:
        // parse error. Insert a U+FFFD REPLACEMENT CHARACTER character." When
        // the current node is in the SVG or MathML namespace, a NUL in the
        // character token is replaced by U+FFFD.
        var effectiveText = text
        if currentForeignNamespace() != nil, effectiveText.contains("\u{0000}") {
            recordTreeError("unexpected-null-in-foreign-content")
            effectiveText = String(effectiveText.map { $0 == "\u{0000}" ? "\u{FFFD}" : $0 })
        }
        // Newline snapping (§13.2.6.4.5's pre/listing rule): when a <pre> or
        // <listing> was just inserted, the next character token's leading
        // U+000A is ignored ("newlines at the start of pre blocks are ignored
        // as an authoring convenience").
        if snapLeadingNewline {
            snapLeadingNewline = false
            if effectiveText.first == "\n" {
                effectiveText = String(effectiveText.dropFirst())
            }
        }
        // An empty character token (for example a pre/listing newline that was
        // snapped away) inserts nothing.
        if effectiveText.isEmpty { return }
        // Foster parenting (§13.2.6.5) applies to non-whitespace character
        // tokens misnested in a table; whitespace-only text stays in the
        // table (§13.2.6.4.7's whitespace character tokens).
        if let top = openElements.last, isTableSection(top),
           !effectiveText.allSatisfy({ $0 == "\t" || $0 == "\n" || $0 == "\u{0C}" || $0 == "\r" || $0 == " " }) {
            fosterParent(.text(Text(effectiveText)), before: top)
            return
        }
        insertText(effectiveText)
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
        // (§13.2.6.4.5): parse error; ignore unless the second stack element
        // is body, no template is on the stack, and frameset-ok is set; then
        // remove the body and switch to the in-frameset mode.
        if processInBodyFramesetTag(name, attrs) {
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
        if processInBodyRubyTag(name, attrs) {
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
        if processInBodyFormSelectTag(name, attrs) {
            return
        }
        // "A start tag whose tag name is one of h1-h6" (§13.2.6.4.5): if
        // the stack has a p element in button scope, close a p element; if
        // the current node is a heading, pop it (a parse error); then
        // insert the heading.
        // "A start tag whose tag name is body" in the in-body mode
        // (§13.2.6.4.5): a parse error; if the stack has a body element (the
        // second element) and no template element, merge the token's
        // attributes into the body element (an attribute is added only if the
        // body does not already have one with that name); otherwise ignore.
        if processInBodyHeadingOrBodyTag(name, attrs) {
            return
        }
        // "A start tag whose tag name is one of dd, dt, li" (§13.2.6.4.5):
        // set the frameset-ok flag to "not ok"; walk up the stack of open
        // elements looking for a dd, dt, or li element, stopping at a special
        // element that is not an address, div, or p; when one is found, close
        // it; then close a p element if one is in button scope; insert. For a
        // dd or dt start tag the walk closes the first dd or dt it finds; for
        // an li start tag it closes only an li.
        if processInBodyListItemTag(name, attrs) {
            return
        }
        if processInBodyClosesAPTag(name, attrs) {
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
            // Foster parenting (§13.2.6.5): when enabled and the current node
            // is a table section, the element is foster parented (the in-table
            // anything-else enables foster parenting while processing the
            // token in body).
            if fosterParentingEnabled, let top = openElements.last, isTableSection(top) {
                fosterParent(.element(el), before: top)
            } else {
                appendChildToCurrent(.element(el))
            }
            openElements.append(el)
            previousModeBeforeText = .inBody
            insertionMode = .text
            if name == "textarea" { snapLeadingNewline = true }
            return
        }
        // "A start tag whose tag name is nobr" (§13.2.6.4.5): reconstruct the
        // active formatting elements; if the stack has a nobr element in scope,
        // this is a parse error — run the adoption agency algorithm for the
        // token, then reconstruct the active formatting elements again. Then
        // insert the element and track it.
        if name == "nobr" {
            reconstructActiveFormattingElements()
            if hasInScope("nobr") {
                recordTreeError("unexpected-start-tag-implies-end-tag")
                adoptionAgencyAlgorithm("nobr")
                reconstructActiveFormattingElements()
            }
            insertFormattingElement("nobr", attrs)
            return
        }
        // "Any other start tag" that is a formatting element (§13.2.6.4.5):
        // reconstruct the active formatting elements, insert, and track it.
        // "A start tag whose tag name is a" (§13.2.6.4.5) has a special rule:
        // if the list of active formatting elements contains an a element
        // between the last marker (or the start) and the end, run the adoption
        // agency algorithm for that a element, remove it from the list and the
        // stack, then reconstruct and insert the new a.
        if name == "a", let existingA = lastFormattingElement("a") {
            recordTreeError("unexpected-start-tag-implies-end-tag")
            adoptionAgencyAlgorithm("a")
            removeFromActiveFormatting(existingA)
            if let idx = openElements.firstIndex(where: { $0 === existingA }) {
                openElements.remove(at: idx)
            }
            insertFormattingElement("a", attrs)
            return
        }
        if isFormattingElement(name) {
            insertFormattingElement(name, attrs)
            return
        }
        // "A start tag whose tag name is table" (§13.2.6.4.5): if the
        // stack already has a table element in scope, ignore the token;
        // otherwise insert the table and switch to the in-table mode.
        // "A start tag whose tag name is template" (§13.2.6.4.5): insert the
        // template with a content fragment and switch to the in-template
        // mode (§13.2.6.4.11).
        // "A start tag whose tag name is svg or math" (§13.2.6.4.5's "any
        // other start tag" in foreign content): insert the element in the
        // SVG or MathML namespace (§13.2.6.5's foreign content).
        if processInBodyTableTemplateForeignTag(name, attrs, selfClosing: selfClosing) {
            return
        }
        insertStartTagInBody(name, attrs, selfClosing: selfClosing)
        // Newline snapping (§13.2.6.4.5): a <pre> or <listing> start tag is
        // followed by ignoring a leading U+000A character token.
        if name == "pre" || name == "listing" {
            snapLeadingNewline = true
        }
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
            "basefont", "bgsound", "blockquote", "body", "br", "button",
            "caption", "center", "col", "colgroup", "dd", "details",
            "dir", "div", "dl", "dt", "embed", "fieldset",
            "figcaption", "figure", "footer", "form", "frame", "frameset",
            "h1", "h2", "h3", "h4", "h5", "h6", "head", "header", "hgroup", "hr", "html",
            "iframe", "img", "input", "keygen", "li", "link", "listing",
            "main", "marquee", "menu", "meta", "nav", "noembed", "noframes",
            "noscript", "object", "ol", "p", "param", "plaintext", "pre",
            "script", "search", "section", "select", "source", "style",
            "summary", "table", "tbody", "td", "template", "textarea",
            "tfoot", "th", "thead", "title", "tr", "track", "ul", "wbr", "xmp",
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
        // Foster parenting (§13.2.6.5): when enabled and the current node is
        // a table, tbody, tfoot, thead, or tr, the element is inserted before
        // the table (or into its parent) instead of inside it.
        if fosterParentingEnabled, let top = openElements.last, isTableSection(top) {
            fosterParent(.element(el), before: top)
        } else {
            appendChildToCurrent(.element(el))
        }
        // Void elements (§13.2.6.2's "void elements") are inserted but
        // never pushed onto the stack of open elements.
        if !isVoid(name) {
            openElements.append(el)
        }
    }

}
