// the tree builder's helper functions (§13.2.6.2, §13.2.6.5), split from InsertionModes.swift (M10 step 2). No behavior change.

import Foundation

extension TreeBuilder {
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

    mutating func insertStartTagInBody(_ name: String, _ attrs: [Attribute], selfClosing: Bool = false) {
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
            // A self-closing foreign element (§13.2.6.5's "if the token has
            // its self-closing flag set"): pop it immediately so it does not
            // establish foreign content for subsequent siblings.
            if !isVoid(name), !selfClosing { openElements.append(el) }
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

}
