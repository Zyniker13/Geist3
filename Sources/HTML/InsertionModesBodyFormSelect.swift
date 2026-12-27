// The in-body start tags for form, select, option, optgroup, and button
// (§13.2.6.4.5), extracted from InsertionModesBody.swift (M10 step 2).
// No behavior change.

import Foundation

extension TreeBuilder {

    /// The in-body start tags for form, select, option, optgroup, and button
    /// (§13.2.6.4.5), extracted from processInBodyStartTag (M10 step 2).
    /// Returns true when the tag was handled.
    mutating func processInBodyFormSelectTag(_ name: String, _ attrs: [Attribute]) -> Bool {
        if name == "form" {
            if formElementPointer != nil, templateInsertionModes.isEmpty {
                recordTreeError("unexpected-form-start-tag")
                return true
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
            return true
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
            return true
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
            return true
        }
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
            return true
        }
        if name == "button" {
            if hasInScope("button") {
                recordTreeError("unexpected-button-start-tag-in-existing-button")
                generateImpliedEndTags()
                popUntil("button")
            }
            reconstructActiveFormattingElements()
            insertHTMLElement(name, attrs)
            return true
        }
        return false
    }

    /// The in-body start tags for dd, dt, and li (§13.2.6.4.5), extracted
    /// from InsertionModesBody.swift (M10 step 2). Returns true when the tag
    /// was handled.
    mutating func processInBodyListItemTag(_ name: String, _ attrs: [Attribute]) -> Bool {
        guard name == "dd" || name == "dt" || name == "li" else { return false }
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
        return true
    }

    /// The in-body start tags for table, template, and svg/math (§13.2.6.4.5,
    /// §13.2.6.5), extracted from InsertionModesBody.swift (M10 step 2).
    /// Returns true when the tag was handled.
    mutating func processInBodyTableTemplateForeignTag(_ name: String, _ attrs: [Attribute], selfClosing: Bool) -> Bool {
        if name == "table" {
            // "A start tag whose tag name is table" in the in-body mode
            // (§13.2.6.4.5): if the Document is not in quirks mode and the
            // stack has a p element in button scope, close a p element. Then
            // insert the table, set the frameset-ok flag to "not ok", and
            // switch to the in-table mode.
            if !quirksMode, hasPInButtonScope() {
                generateImpliedEndTags(except: "p")
                if case .element(let c) = currentNode, c.localName == "p" {
                    while let top = openElements.last {
                        openElements.removeLast()
                        if top.localName == "p" { break }
                    }
                }
            }
            if !hasInScope("table") {
                insertHTMLElement(name, attrs)
                insertionMode = .inTable
            }
            framesetOk = false
            return true
        }
        if name == "template" {
            let el = Element(namespace: .html, localName: "template")
            el.attributes = attrs
            el.content = DocumentFragment()
            appendChildToCurrent(.element(el))
            openElements.append(el)
            templateInsertionModes.append(.inBody)
            insertionMode = .inTemplate
            return true
        }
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
            if !selfClosing {
                openElements.append(el)
            }
            return true
        }
        return false
    }

    /// The in-body start tags that close an open p element (§13.2.6.4.5's
    /// "a start tag whose tag name is ..."), extracted from
    /// InsertionModesBody.swift (M10 step 2). Returns true when the tag was
    /// handled.
    mutating func processInBodyClosesAPTag(_ name: String, _ attrs: [Attribute]) -> Bool {
        guard closesAP(name) else { return false }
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
            if name == "pre" || name == "listing" { snapLeadingNewline = true }
            return true
        }
        insertHTMLElement(name, attrs)
        if name == "pre" || name == "listing" { snapLeadingNewline = true }
        return true
    }

    /// The in-body frameset start tag (§13.2.6.4.5), extracted from
    /// InsertionModesBody.swift (M10 step 2). Returns true when the tag was
    /// handled.
    mutating func processInBodyFramesetTag(_ name: String, _ attrs: [Attribute]) -> Bool {
        guard name == "frameset" else { return false }
        recordTreeError("unexpected-start-tag-frameset-in-body")
        if openElements.count <= 1 || openElements[1].localName != "body"
            || openElements.contains(where: { $0.localName == "template" }) {
            return true
        }
        // If the frameset-ok flag is "not ok", ignore the token
        // (§13.2.6.4.5).
        if !framesetOk {
            return true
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
        return true
    }

    /// The in-body ruby start tags rb, rtc, rp, rt (§13.2.6.4.5), extracted
    /// from InsertionModesBody.swift (M10 step 2). Returns true when the tag
    /// was handled.
    mutating func processInBodyRubyTag(_ name: String, _ attrs: [Attribute]) -> Bool {
        guard name == "rb" || name == "rtc" || name == "rp" || name == "rt" else { return false }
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
        return true
    }

    /// The in-body h1-h6 and body start tags (§13.2.6.4.5), extracted from
    /// InsertionModesBody.swift (M10 step 2). Returns true when the tag was
    /// handled.
    mutating func processInBodyHeadingOrBodyTag(_ name: String, _ attrs: [Attribute]) -> Bool {
        if isHeading(name) {
            if hasPInButtonScope() {
                // "Close a p element" (§13.2.6.2): generate implied end tags
                // EXCEPT for p elements, then pop until a p element has been
                // popped. The "except for p" keeps the open p element on the
                // stack so popUntilP pops exactly it (not through it to an
                // outer p).
                generateImpliedEndTags(except: "p")
                _ = popUntilP()
            }
            if case .element(let current) = currentNode, isHeading(current.localName) {
                recordTreeError("unexpected-heading-in-heading")
                openElements.removeLast()
            }
            insertHTMLElement(name, attrs)
            return true
        }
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
            return true
        }
        return false
    }
}
