// swift-html is a dependency-free HTML parser that follows the WHATWG HTML
// Standard. This file is the library's public surface; the implementation
// lives in the other files, each named after the spec section it follows.

import Foundation

/// Parse an HTML document from bytes, decoding them with `encoding` (nil
/// means the encoding sniffing algorithm decides, §13.2.3).
///
/// The parser never throws: parse errors are collected on the returned
/// document (§13.2.3.2 and the tokenizer's error codes), and the parser
/// always produces a tree.
public enum HTMLParser {
    /// Parse `bytes` as a full document.
    public static func parse(_ bytes: some Collection<UInt8>,
                             encoding: String.Encoding? = nil) -> Document {
        let bytes = Array(bytes)
        // Decode the bytes (§13.2.3): the explicit encoding wins, else the
        // sniffing algorithm decides.
        let decoded: String
        if let encoding = encoding {
            let name = encoding.encodingStandardName ?? "UTF-8"
            decoded = ByteStreamDecoder.decode(bytes, encoding: name).string
        } else {
            let sniff = EncodingSniffer.sniff(bytes)
            let name = sniff.encoding ?? "UTF-8"
            decoded = ByteStreamDecoder.decode(bytes, encoding: name).string
        }
        return parse(decoded)
    }

    /// Parse `string` as a full document (the string is already decoded).
    public static func parse(_ string: String, limits: ParserLimits = .default) -> Document {
        // The input-size limit (the ROADMAP's "Fixed choices"): a hostile
        // input fails fast rather than exhausting memory.
        if let maxSize = limits.maxInputSize, string.count > maxSize {
            let doc = Document()
            doc.errors.append(ParseError(code: "input-size-limit-exceeded", line: 1, column: 1))
            return doc
        }
        // Input-stream preprocessing (§13.2.3.2): normalize CR and CRLF to
        // LF before tokenizing. The byte path applies this in the decoder;
        // the string path applies it here.
        let normalized = normalizeNewlines(string)
        // Tokenize, then build the tree (§13.2.6).
        var tokenizer = Tokenizer(normalized)
        let tokens = tokenizer.tokenize()
        var builder = TreeBuilder()
        builder.limits = limits
        for token in tokens {
            builder.process(token)
        }
        builder.finish()
        return builder.document
    }

    /// Normalize CR and CRLF to LF (§13.2.3.2's input-stream preprocessing).
    static func normalizeNewlines(_ string: String) -> String {
        guard string.unicodeScalars.contains(where: { $0.value == 0x0D }) else {
            return string
        }
        var out = String.UnicodeScalarView()
        var pendingCR = false
        for scalar in string.unicodeScalars {
            if pendingCR {
                pendingCR = false
                // A lone CR becomes LF; a CRLF becomes a single LF (the LF
                // of the pair is consumed here, not appended again below).
                if scalar.value != 0x0A {
                    out.append(Unicode.Scalar(0x0A))
                }
            }
            if scalar.value == 0x0D {
                pendingCR = true
                continue
            }
            out.append(scalar)
        }
        if pendingCR { out.append(Unicode.Scalar(0x0A)) }
        return String(out)
    }

    /// Parse `string` as an HTML fragment in the context of `context`
    /// (§13.4, the HTML fragment parsing algorithm). The returned nodes are
    /// the fragment's children.
    public static func parseFragment(_ string: String,
                                     context: Element) -> [Node] {
        // Input-stream preprocessing (§13.2.3.2).
        let normalized = normalizeNewlines(string)
        // The tokenizer's starting state depends on the context element
        // (§13.4's "initialize an HTML fragment parser"): title/textarea are
        // RCDATA, style/xmp/iframe/noembed/noframes are RAWTEXT, script is
        // the script data state, plaintext is PLAINTEXT, and everything else
        // is the data state.
        let startState: TokenizerState
        // An HTML integration point (svg/math title, desc, foreignObject, 
        // mi/mo/mn/ms/mtext, annotation-xml with an HTML encoding) has HTML 
        // content, so the fragment's tokenizer starts in the data state 
        // regardless of the context's tag name (§13.4's "initialize an HTML 
        // fragment parser" uses the adjusted current node's parser namespace).
        let isIntegrationPoint: Bool
        switch context.namespace {
        case .svg:
            isIntegrationPoint = context.localName == "foreignObject"
                || context.localName == "desc" || context.localName == "title"
        case .mathML:
            isIntegrationPoint = context.localName == "mi" || context.localName == "mo"
                || context.localName == "mn" || context.localName == "ms"
                || context.localName == "mtext"
                || (context.localName == "annotation-xml"
                    && (context.attribute("encoding")?.lowercased() == "text/html"
                        || context.attribute("encoding")?.lowercased() == "application/xhtml+xml"))
        default:
            isIntegrationPoint = false
        }
        if isIntegrationPoint {
            startState = .data
        } else {
            switch context.localName {
            case "title", "textarea": startState = .rcdata
            case "style", "xmp", "iframe", "noembed", "noframes": startState = .rawtext
            case "script": startState = .scriptData
            case "plaintext": startState = .plaintext
            default: startState = .data
            }
        }
        var tokenizer = Tokenizer(normalized, startState: startState)
        let tokens = tokenizer.tokenize()
        var builder = TreeBuilder(fragmentContext: context)
        for token in tokens {
            builder.process(token)
        }
        builder.finish()
        return builder.fragment?.children ?? []
    }

    /// Parse `bytes` as an HTML fragment in the context of `context`
    /// (§13.4, fragment parsing).
    public static func parseFragment(_ bytes: some Collection<UInt8>,
                                     context: Element,
                                     encoding: String.Encoding? = nil) -> [Node] {
        let bytes = Array(bytes)
        let decoded: String
        if let encoding = encoding {
            let name = encoding.encodingStandardName ?? "UTF-8"
            decoded = ByteStreamDecoder.decode(bytes, encoding: name).string
        } else {
            let sniff = EncodingSniffer.sniff(bytes)
            let name = sniff.encoding ?? "UTF-8"
            decoded = ByteStreamDecoder.decode(bytes, encoding: name).string
        }
        return parseFragment(decoded, context: context)
    }

    /// The streaming token API (§13.2.5): tokenize `string` and return the
    /// token stream, for callers who don't need a tree. The tokens are the
    /// tokenizer's output (§13.2.5.5's character, §13.2.5.7's start tag, and
    /// the others).
    public static func tokenize(_ string: String) -> [Token] {
        let normalized = normalizeNewlines(string)
        var tokenizer = Tokenizer(normalized)
        return tokenizer.tokenize()
    }

    /// The streaming token API for bytes: decode with `encoding` (nil means
    /// the sniffing algorithm decides), then tokenize.
    public static func tokenize(_ bytes: some Collection<UInt8>,
                                encoding: String.Encoding? = nil) -> [Token] {
        let bytes = Array(bytes)
        let decoded: String
        if let encoding = encoding {
            let name = encoding.encodingStandardName ?? "UTF-8"
            decoded = ByteStreamDecoder.decode(bytes, encoding: name).string
        } else {
            let sniff = EncodingSniffer.sniff(bytes)
            let name = sniff.encoding ?? "UTF-8"
            decoded = ByteStreamDecoder.decode(bytes, encoding: name).string
        }
        return tokenize(decoded)
    }
}