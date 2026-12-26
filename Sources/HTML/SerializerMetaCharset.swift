// The serializer's meta-charset injection (§13.3's inject_meta_charset),
// split from Serializer.swift (M10 step 2). No behavior change.

import Foundation

extension Serializer {
    /// The meta-charset injection (§13.3's inject_meta_charset): when an
    /// encoding is set, the head must contain a meta charset element. If the
    /// head already has exactly one, its value is replaced with the encoding
    /// (a charset attribute, or a charset inside an http-equiv=content-type
    /// content). If it has none, a `<meta charset=encoding>` is injected at
    /// the start of the head's content. When no encoding is set, the tokens
    /// are returned unchanged.
    func injectMetaCharsetIfNeeded(_ tokens: [SerializerToken]) -> [SerializerToken] {
        guard options.injectMetaCharset, let encoding = options.encoding else {
            return tokens
        }
        // Find the head start tag.
        guard let headStart = tokens.firstIndex(where: {
            if case .startTag(let name, _) = $0 { return name == "head" }
            return false
        }) else {
            return tokens
        }
        // Find the head end tag (or the end of the stream).
        let headEnd = tokens[headStart...].firstIndex(where: {
            if case .endTag(let name) = $0 { return name == "head" }
            return false
        }) ?? tokens.count
        var result = tokens
        // Scan the head's content for meta charset elements.
        var charsetMetaIndices: [Int] = []
        for idx in (headStart + 1)..<headEnd {
            if case .emptyTag(let name, let attrs) = tokens[idx], name == "meta" {
                if hasCharsetAttribute(attrs) || hasContentTypeWithCharset(attrs) {
                    charsetMetaIndices.append(idx)
                }
            }
        }
        if charsetMetaIndices.count == 1 {
            // Replace the value of the single charset meta.
            let idx = charsetMetaIndices[0]
            if case .emptyTag(let name, let attrs) = tokens[idx] {
                if hasCharsetAttribute(attrs) {
                    let newAttrs = attrs.map { attr -> SerializerAttribute in
                        attr.name == "charset" ? SerializerAttribute(name: "charset", value: encoding) : attr
                    }
                    result[idx] = .emptyTag(name: name, attributes: newAttrs)
                } else {
                    // http-equiv=content-type: replace the charset in content.
                    let newAttrs = attrs.map { attr -> SerializerAttribute in
                        if attr.name == "content" {
                            return SerializerAttribute(name: "content", value: replaceCharset(in: attr.value, with: encoding))
                        }
                        return attr
                    }
                    result[idx] = .emptyTag(name: name, attributes: newAttrs)
                }
            }
        } else if charsetMetaIndices.isEmpty {
            // Inject a meta charset at the start of the head's content.
            let meta = SerializerToken.emptyTag(name: "meta", attributes: [SerializerAttribute(name: "charset", value: encoding)])
            result.insert(meta, at: headStart + 1)
        }
        return result
    }

    /// Whether a meta element's attributes include a charset attribute.
    private func hasCharsetAttribute(_ attrs: [SerializerAttribute]) -> Bool {
        attrs.contains { $0.name == "charset" }
    }

    /// Whether a meta element has http-equiv=content-type with a charset in
    /// its content.
    private func hasContentTypeWithCharset(_ attrs: [SerializerAttribute]) -> Bool {
        let httpEquiv = attrs.first { $0.name == "http-equiv" }?.value.lowercased()
        let content = attrs.first { $0.name == "content" }?.value
        guard httpEquiv == "content-type", let content = content else { return false }
        return content.lowercased().contains("charset=")
    }

    /// Replace the charset value in a content-type string.
    private func replaceCharset(in content: String, with encoding: String) -> String {
        // Find "charset=" (case-insensitive) and replace what follows.
        let lower = content.lowercased()
        guard let range = lower.range(of: "charset=") else { return content }
        let afterCharset = range.upperBound
        // The charset value runs to the next ";" or the end.
        let rest = content[afterCharset...]
        let valueEnd = rest.firstIndex(of: ";") ?? rest.endIndex
        var result = content
        result.replaceSubrange(afterCharset..<valueEnd, with: encoding)
        return result
    }
}
