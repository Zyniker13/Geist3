// the initial, before-HTML, before-head, in-head, in-head-noscript, text, and after-head insertion modes (§13.2.6.4.1–§13.2.6.4.4, §13.2.6.4.16), split from InsertionModes.swift (M10 step 2). No behavior change.

import Foundation

extension TreeBuilder {
    mutating func processInitial(_ token: Token) {
        switch token {
        case .doctype(let name, let pub, let sys, let correct):
            document.children.append(.documentType(
                DocumentType(name: name ?? "", publicID: pub, systemID: sys)))
            // §13.2.6.4.3.2: a doctype that matches a quirks condition (or is
            // absent) sets the Document to quirks mode. The force-quirks flag
            // is the token's `correct` field inverted (a correct doctype has
            // force-quirks off).
            quirksMode = TreeBuilder.isQuirksMode(name: name, publicID: pub,
                                                  systemID: sys, forceQuirks: !correct)
            insertionMode = .beforeHTML
        case .comment(let data):
            // "A comment token" in the initial mode (§13.2.6.4.1): insert a
            // comment given (the Document object, null).
            document.children.append(.comment(Comment(data)))
        case .processingInstruction(let target, let data):
            // "A processing instruction token" in the initial mode
            // (§13.2.6.4.1): insert a processing instruction given (the
            // Document object, null). The Node enum has no processing-
            // instruction case, so the PI is inserted as a comment whose data
            // is "?" + target + data + "?".
            document.children.append(.comment(Comment("?\(target)\(data)?")))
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
        case .character(let text):
            // "A character token that is one of U+0009, U+000A, U+000C,
            // U+000D, or U+0020" in the before-head mode (§13.2.6.4.3):
            // ignore the token. Non-whitespace characters fall to "anything
            // else", which creates the head and reconsumes.
            if text.allSatisfy({ $0 == "\t" || $0 == "\n" || $0 == "\u{0C}"
                                 || $0 == "\r" || $0 == " " }) {
                return
            }
            let head = Element(namespace: .html, localName: "head")
            appendChildToCurrent(.element(head))
            headElementPointer = head
            openElements.append(head)
            insertionMode = .inHead
            processInHead(token)
        case .endTag:
            // "Any other end tag" in the before-head mode (§13.2.6.4.3): a
            // parse error; ignore the token (do not create the head).
            recordTreeError("unexpected-end-tag-before-head")
        case .startTag(let n, _, _) where n == "html":
            processInBody(token)
        case .startTag(let n, _, _) where n == "head":
            let head = Element(namespace: .html, localName: "head")
            appendChildToCurrent(.element(head))
            headElementPointer = head
            openElements.append(head)
            insertionMode = .inHead
        default:
            // Create the head element and reconsume in in-head.
            let head = Element(namespace: .html, localName: "head")
            appendChildToCurrent(.element(head))
            headElementPointer = head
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
            // Newline snapping: when a <textarea> was just inserted, the next
            // character token's leading U+000A is ignored (the same authoring
            // convenience as pre/listing; the html5lib tree-construction
            // expectations drop it).
            var effectiveText = text
            if snapLeadingNewline {
                snapLeadingNewline = false
                if effectiveText.first == "\n" {
                    effectiveText = String(effectiveText.dropFirst())
                }
            }
            if !effectiveText.isEmpty {
                insertText(effectiveText)
            }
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
        case .startTag(let n, let attrs, _)
                where n == "base" || n == "basefont" || n == "bgsound"
                    || n == "link" || n == "meta" || n == "noframes"
                    || n == "script" || n == "style" || n == "template"
                    || n == "title":
            // "A start tag whose tag name is one of base, basefont, bgsound,
            // link, meta, noframes, script, style, template, title" in the
            // after-head mode (§13.2.6.4.6): parse error; push the head
            // element pointer onto the stack of open elements, process the
            // token using the in-head rules, then remove the head element
            // pointer from the stack. For the mode-switching tokens
            // (style, script, template), the in-head rule switches to the
            // text or in-template mode and pushes the element; the head
            // pointer is removed but the element stays, and the mode's
            // previousModeBeforeText is set back to after-head so the mode
            // returns here when the element's content ends.
            recordTreeError("unexpected-start-tag-after-head")
            if let head = headElementPointer {
                openElements.append(head)
                processInHead(token)
                if case .text = insertionMode {
                    previousModeBeforeText = .afterHead
                }
                if let idx = openElements.firstIndex(where: { $0 === head }) {
                    openElements.remove(at: idx)
                }
            } else {
                processInHead(token)
            }
        case .startTag(let n, let attrs, _) where n == "body":
            appendHeadToOpenElements()
            let body = Element(namespace: .html, localName: "body")
            // The body element carries the token's attributes (§13.2.6.4.6's
            // "a start tag whose tag name is body").
            body.attributes = attrs
            appendChildToCurrent(.element(body))
            openElements.append(body)
            // §13.2.6.4.6: the after-head body start tag sets the frameset-ok
            // flag to "not ok".
            framesetOk = false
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
}
