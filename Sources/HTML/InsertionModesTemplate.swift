// the template insertion mode (§13.2.6.4.11), split from InsertionModes.swift (M10 step 2). No behavior change.

import Foundation

extension TreeBuilder {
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
                // The table scope's boundaries (§13.2.5.12's "has an element
                // in table scope"): html, table, and template in the HTML
                // namespace — only those three, not every special element.
                if element.namespace == .html
                    && (element.localName == "html" || element.localName == "table"
                        || element.localName == "template") {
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
