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
        case .inBody:
            processInBody(token)
        default:
            // Modes not yet implemented: insert the token at the current
            // node so the tree makes progress.
            insertTokenAtCurrentNode(token)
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
            // A foreign-content or rawtext element: insert it and let the
            // tokenizer's content-model state handle its content. For now,
            // insert the start tag.
            insertStartTag(token)
        default:
            // Pop head and reconsume in after-head.
            openElements.removeLast()
            insertionMode = .afterHead
            processAfterHead(token)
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
            appendHeadToOpenElements()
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
            insertStartTagInBody(name, attrs)
        case .endTag(let name):
            handleEndTagInBody(name)
        case .doctype:
            recordTreeError("no-doctype")
        default:
            break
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
        openElements.append(el)
    }

    mutating func handleEndTagInBody(_ name: String) {
        // Pop up the stack to the element with this name, if present.
        if let index = openElements.lastIndex(where: { $0.localName == name }) {
            openElements.removeLast(openElements.count - index)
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
}