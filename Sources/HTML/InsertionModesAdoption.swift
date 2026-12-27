// the adoption agency algorithm (§13.2.6.4.5's "an end tag whose tag name is ..."), split from InsertionModes.swift (M10 step 2). No behavior change.

import Foundation

extension TreeBuilder {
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
                // non-null, append lastNode to node (the clone), then set
                // lastNode to node. This chains the wrapped content through
                // each cloned node.
                if let ln = lastNode {
                    // Detach lastNode from its current parent.
                    if let lnParent = ln.parent, case .element(let p) = lnParent {
                        if let idx = p.children.firstIndex(where: {
                            if case .element(let e) = $0 { return e === ln } else { return false }
                        }) {
                            p.children.remove(at: idx)
                        }
                    }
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

}
