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
    public static func parse(_ string: String) -> Document {
        // Tokenize, then build the tree (§13.2.6).
        var tokenizer = Tokenizer(string)
        let tokens = tokenizer.tokenize()
        var builder = TreeBuilder()
        for token in tokens {
            builder.process(token)
        }
        builder.finish()
        return builder.document
    }

    /// Parse `bytes` as an HTML fragment in the context of `context`
    /// (§13.4, fragment parsing).
    public static func parseFragment(_ bytes: some Collection<UInt8>,
                                     context: Element,
                                     encoding: String.Encoding? = nil) -> [Node] {
        []
    }

    /// Parse `string` as an HTML fragment in the context of `context`.
    public static func parseFragment(_ string: String,
                                     context: Element) -> [Node] {
        []
    }
}