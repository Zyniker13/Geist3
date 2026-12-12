# swift-html

An HTML parser for Swift that parses exactly as the WHATWG HTML Standard says a browser does: encoding sniffing and decoding, the tokenizer, tree construction with every insertion mode, fragment parsing, and serialization. It is held to the html5lib test suite, with a small document tree, safe limits, and no dependencies. Works on macOS, iOS, and Linux.

Status: 0.1.0. See `ROADMAP.md`, `STATUS.md`, and `CHANGELOG.md`. License: MIT.

## Installation

Add the package to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/Zyniker13/Geist3", from: "0.1.0"),
],
targets: [
    .target(name: "YourTarget", dependencies: ["HTML"]),
]
```

The library product is `HTML`; it has no dependencies outside the Swift standard library and Foundation.

## Parsing a document

`HTMLParser.parse` returns a `Document`. The parser never throws: parse errors are collected on the document, and the parser always produces a tree.

```swift
import HTML

let doc = HTMLParser.parse("""
    <!DOCTYPE html>
    <html><body><p>Hello <b>world</b></p></body></html>
    """)

doc.rootElement?.localName        // "html"
doc.textContent                   // "Hello world"
doc.errors                        // the parse errors, with positions
```

Parse from bytes, with the encoding sniffing algorithm deciding (or an explicit encoding):

```swift
let doc = HTMLParser.parse(bytes, encoding: .utf8)
```

## Navigating the tree

The tree is a small value of the parser's own: `Document`, `DocumentType`, `Element`, `Text`, and `Comment`, with parent and child navigation.

```swift
let doc = HTMLParser.parse("<div><p>one</p><p>two</p></div>")
let div = doc.rootElement!.elements(withLocalName: "div")[0]

div.childElements.count           // 2
div.firstElementChild?.localName  // "p"
div.elements(withLocalName: "p").count  // 2
div.descendantElements.count      // 2
```

## Attributes

Attributes carry their namespace. Look one up by name (HTML namespace) or by namespace and name:

```swift
let doc = HTMLParser.parse("<a href=\"http://example.com\">link</a>")
let link = doc.rootElement!.elements(withLocalName: "a")[0]
link.attribute("href")            // "http://example.com"
```

Foreign-content attributes are adjusted into their namespace (§13.2.6.5):

```swift
let doc = HTMLParser.parse("<svg><a xlink:href=\"http://example.com\"/></svg>")
let svgA = doc.rootElement!.elements(withLocalName: "svg")[0]
    .elements(withLocalName: "a")[0]
svgA.attribute("href", namespace: .xlink)  // "http://example.com"
```

## Text content

```swift
let doc = HTMLParser.parse("<p>Hello <b>world</b>!</p>")
doc.textContent                   // "Hello world!"
```

## Fragments

`HTMLParser.parseFragment` parses an HTML fragment in the context of an element (§13.4):

```swift
let context = Element(namespace: .html, localName: "div")
let nodes = HTMLParser.parseFragment("<b>bold</b> text", context: context)
```

## Serialization

The serializer (§13.3) turns a token stream back into an HTML string, with the html5lib serializer's options:

```swift
import HTML

let tokens = HTMLParser.tokenize("<div>Hello</div>")
let html = Serializer().serialize(SerializerToken.from(tokens))   // "<div>Hello</div>"
```

The round-trip invariant holds: serializing, re-tokenizing, and re-serializing produces the same string.

## Limits

The parser's limits bound the input size, tree depth, node count, and attribute count, so a hostile input fails fast rather than crashing or hanging:

```swift
let limits = ParserLimits(maxTreeDepth: 1024, maxNodeCount: 4 * 1024 * 1024)
let doc = HTMLParser.parse(hugeInput, limits: limits)
```

## Streaming tokens

For callers who don't need a tree, the streaming token API returns the tokenizer's output:

```swift
let tokens = HTMLParser.tokenize("<p>Hello</p>")
```

## Conformance

The library is held to the html5lib test suite (tokenizer, tree construction, serializer, and encoding cases) and the WHATWG Encoding Standard's index files. See `Tests/Conformance/SOURCE.md` for the vendored data and its pinned commits, and `STATUS.md` for the current pass counts.