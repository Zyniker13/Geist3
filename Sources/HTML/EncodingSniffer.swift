// The encoding sniffing algorithm (§13.2.3.2 of the HTML Standard) and
// "get an encoding" from the Encoding Standard. The prescan looks at the
// first 1024 bytes for a BOM, an XML declaration, or a `<meta>` charset /
// http-equiv content-type pragma, exactly as the spec's steps order them.

import Foundation

/// The result of sniffing: an encoding name and its confidence.
struct SniffResult {
    /// The encoding's name as the Encoding Standard's table spells it
    /// (e.g. "UTF-8", "windows-1252"), or nil for "no encoding found".
    var encoding: String?
    /// true when the encoding came from a BOM or an explicit instruction
    /// (certain); false when it came from the prescan or a default
    /// (tentative).
    var certain: Bool
}

enum EncodingSniffer {
    /// The maximum number of bytes the prescan examines (§13.2.3.2's
    /// recommendation).
    static let prescanLimit = 1024

    /// Sniff `bytes` with no out-of-band metadata and no user override.
    static func sniff(_ bytes: [UInt8]) -> SniffResult {
        // BOM sniffing first: a BOM wins with confidence certain.
        if let enc = bomSniff(bytes) {
            return SniffResult(encoding: enc, certain: true)
        }
        // Transport hint: none in this library (the caller passes one in).
        // Prescan.
        if let enc = prescan(bytes) {
            return SniffResult(encoding: enc, certain: false)
        }
        // No encoding found: the parser falls back to its default.
        return SniffResult(encoding: nil, certain: false)
    }

    /// BOM sniffing (§13.2.3.2 step 1 and the Encoding Standard's
    /// "decode"): the UTF-16 and UTF-8 byte order marks.
    static func bomSniff(_ bytes: [UInt8]) -> String? {
        if bytes.count >= 2 {
            if bytes[0] == 0xFE && bytes[1] == 0xFF { return "UTF-16BE" }
            if bytes[0] == 0xFF && bytes[1] == 0xFE { return "UTF-16LE" }
        }
        if bytes.count >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF {
            return "UTF-8"
        }
        return nil
    }

    /// The prescan (§13.2.3.2's "prescan a byte stream to determine its
    /// encoding"): UTF-16 XML declarations, comments, `<meta>` attributes,
    /// and other tags, over the first 1024 bytes. Returns the encoding or
    /// nil (failure, which the caller turns into the XML-encoding result —
    /// here simply nil, since this library has no XML declarations).
    static func prescan(_ bytes: [UInt8]) -> String? {
        var position = 0
        let limit = min(bytes.count, prescanLimit)

        // UTF-16 XML declarations: '<?x' in either byte order.
        if position + 6 <= limit {
            if matches(bytes, position, [0x3C, 0x00, 0x3F, 0x00, 0x78, 0x00]) {
                return "UTF-16LE"
            }
            if matches(bytes, position, [0x00, 0x3C, 0x00, 0x3F, 0x00, 0x78]) {
                return "UTF-16BE"
            }
        }

        while position < limit {
            let b = bytes[position]
            // "<!--" comment: skip to the end of the comment.
            if matches(bytes, position, [0x3C, 0x21, 0x2D, 0x2D]) {
                position += 4
                var dashCount = 0
                var advanced = false
                while position < limit {
                    let c = bytes[position]
                    if c == 0x2D {
                        dashCount += 1
                    } else {
                        if dashCount >= 2 { advanced = true; break }
                        dashCount = 0
                    }
                    position += 1
                }
                if !advanced { return nil }  // ran out of bytes
                // position now points just past the "-->" (or wherever we
                // stopped); the loop continues from here.
                continue
            }
            // "<meta" followed by a space or slash (case-insensitive).
            if matches(bytes, position, [0x3C]) && position + 1 < limit {
                let m = bytes[position + 1]
                if (m == 0x4D || m == 0x6D) && position + 2 < limit {
                    let e = lower(bytes[position + 2])
                    if e == 0x65 && position + 3 < limit {
                        let t = lower(bytes[position + 3])
                        if t == 0x74 && position + 4 < limit {
                            let a = lower(bytes[position + 4])
                            if a == 0x61 && position + 5 < limit {
                                let after = bytes[position + 5]
                                if after == 0x09 || after == 0x0A || after == 0x0C
                                    || after == 0x0D || after == 0x20 || after == 0x2F {
                                    if let (enc, next) = scanMetaTag(bytes, position, limit) {
                                        position = next
                                        if let enc = enc { return enc }
                                        continue
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // Other tags: "<" optionally "/" then a letter: skip the whole
            // tag, honoring quoted attribute values (an unclosed quote
            // swallows the rest, so a "<meta" inside a quoted attribute value
            // is not a real meta tag — §13.2.5.8's attribute value states, as
            // the encoding prescan models them).
            if b == 0x3C && position + 1 < limit {
                var k = position + 1
                if bytes[k] == 0x2F { k += 1 }
                if k < limit {
                    let c = bytes[k]
                    if (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) {
                        position = k + 1
                        var quote: UInt8? = nil
                        var sawTagEnd = false
                        while position < limit {
                            let c = bytes[position]
                            if let q = quote {
                                // Inside a quoted attribute value: skip to the
                                // closing quote (an unclosed quote runs to the
                                // end of the scanned region).
                                if c == q { quote = nil }
                                position += 1
                                continue
                            }
                            if c == 0x22 || c == 0x27 {
                                quote = c
                                position += 1
                                continue
                            }
                            if c == 0x3E {
                                // The tag's ">": the tag ends here.
                                position += 1
                                sawTagEnd = true
                                break
                            }
                            position += 1
                        }
                        // An unclosed quote (no sawTagEnd) consumed the rest
                        // of the scanned region; the loop ends.
                        if !sawTagEnd && quote != nil { continue }
                        continue
                    }
                }
            }
            // "<!", "</", "<?": skip to the next ">".
            if matches(bytes, position, [0x3C, 0x21]) || matches(bytes, position, [0x3C, 0x2F])
                || matches(bytes, position, [0x3C, 0x3F]) {
                position += 2
                while position < limit {
                    if bytes[position] == 0x3E { position += 1; break }
                    position += 1
                }
                continue
            }
            position += 1
        }
        return nil
    }

    /// Scan one `<meta ...>` tag's attributes for a charset or
    /// http-equiv=content-type pragma. Returns the encoding (or nil) and
    /// the position just past the tag, so the caller always advances.
    private static func scanMetaTag(_ bytes: [UInt8], _ start: Int,
                                    _ limit: Int) -> (String?, Int)? {
        var position = start + 5  // past "<meta"
        var charset: String? = nil
        var needPragma: Bool? = nil
        var gotPragma = false
        var seenNames: Set<String> = []

        while position < limit {
            // Skip whitespace, slashes, and stray quotes between attributes
            // (a quote where an attribute name is expected is not a valid
            // name start; the html5lib prescan skips it and keeps looking for
            // the charset — §13.2.5.8's attribute name state, as the encoding
            // prescan models it leniently).
            while position < limit {
                let c = bytes[position]
                if c == 0x09 || c == 0x0A || c == 0x0C || c == 0x0D || c == 0x20 || c == 0x2F
                    || c == 0x22 || c == 0x27 {
                    position += 1
                } else { break }
            }
            if position >= limit { break }
            if bytes[position] == 0x3E { break }  // end of tag

            // Attribute name.
            var name = ""
            while position < limit {
                let c = bytes[position]
                if c == 0x3D { position += 1; break }
                if c == 0x09 || c == 0x0A || c == 0x0C || c == 0x0D || c == 0x20 {
                    // Spaces: skip, then require "=".
                    while position < limit {
                        let s = bytes[position]
                        if s == 0x09 || s == 0x0A || s == 0x0C || s == 0x0D || s == 0x20 {
                            position += 1
                        } else { break }
                    }
                    if position < limit && bytes[position] == 0x3D { position += 1 }
                    break
                }
                if c == 0x2F || c == 0x3E {
                    // Attribute with no value.
                    name = String(decoding: Array(bytes[position..<position]).map { UInt8($0) }, as: UTF8.self)
                    break
                }
                if c >= 0x41 && c <= 0x5A {
                    name.append(Character(UnicodeScalar(c + 0x20)))
                } else {
                    name.append(Character(UnicodeScalar(c)))
                }
                position += 1
            }
            if name.isEmpty { position += 1; continue }
            if seenNames.contains(name) { break }
            seenNames.insert(name)

            // Attribute value (optional).
            var value = ""
            while position < limit {
                let c = bytes[position]
                if c == 0x09 || c == 0x0A || c == 0x0C || c == 0x0D || c == 0x20 {
                    position += 1
                    continue
                }
                break
            }
            if position < limit {
                let c = bytes[position]
                if c == 0x22 || c == 0x27 {
                    // Quoted value.
                    position += 1
                    var chars: [UInt8] = []
                    while position < limit && bytes[position] != c {
                        chars.append(bytes[position])
                        position += 1
                    }
                    if position < limit { position += 1 }  // past the quote
                    value = String(decoding: chars, as: UTF8.self)
                } else if c == 0x3E || c == 0x2F {
                    // Unquoted, empty.
                } else {
                    var chars: [UInt8] = []
                    while position < limit {
                        let d = bytes[position]
                        if d == 0x09 || d == 0x0A || d == 0x0C || d == 0x0D || d == 0x20
                            || d == 0x3E { break }
                        chars.append(d)
                        position += 1
                    }
                    value = String(decoding: chars, as: UTF8.self)
                }
            }

            if name == "http-equiv" {
                if value.lowercased() == "content-type" { gotPragma = true }
            } else if name == "content" {
                if let enc = extractEncoding(fromMetaContent: value) {
                    if charset == nil {
                        charset = enc
                        needPragma = true
                    }
                }
            } else if name == "charset" {
                charset = getEncoding(from: value)
                needPragma = false
            }
        }

        // Processing.
        if needPragma == nil { return (nil, position) }
        if needPragma == true && !gotPragma { return (nil, position) }
        guard let enc = charset else { return (nil, position) }
        if enc == "UTF-16BE" || enc == "UTF-16LE" { return ("UTF-8", position) }
        if enc == "x-user-defined" { return ("windows-1252", position) }
        return (enc, position)
    }

    /// "Get an encoding" from a string label: trim ASCII whitespace, then
    /// an ASCII case-insensitive match against the label table.
    static func getEncoding(from label: String) -> String? {
        let trimmed = label.trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\r\u{0C}"))
        let lower = trimmed.lowercased()
        for (name, labels) in EncodingLabels.table {
            for l in labels where l.lowercased() == lower {
                return name
            }
        }
        return nil
    }

    /// Extract a character encoding from a meta element's content value
    /// (the "charset=" part of a content-type pragma). The URL spec's
    /// algorithm was removed; this follows the HTML Standard's prescan,
    /// which only needs the charset parameter.
    static func extractEncoding(fromMetaContent value: String) -> String? {
        let lower = value.lowercased()
        guard let range = lower.range(of: "charset=") else { return nil }
        var rest = String(lower[range.upperBound...])
        // The value runs to the next ";" or the end.
        if let semi = rest.firstIndex(of: ";") {
            rest = String(rest[rest.startIndex..<semi])
        }
        rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\r\u{0C}\"'"))
        return getEncoding(from: rest)
    }

    private static func matches(_ bytes: [UInt8], _ pos: Int, _ pattern: [UInt8]) -> Bool {
        guard pos + pattern.count <= bytes.count else { return false }
        for (i, p) in pattern.enumerated() where bytes[pos + i] != p { return false }
        return true
    }

    private static func lower(_ b: UInt8) -> UInt8 {
        (b >= 0x41 && b <= 0x5A) ? b + 0x20 : b
    }
}