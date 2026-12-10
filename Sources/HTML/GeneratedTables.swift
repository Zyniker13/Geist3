// The accessors for the generated tables. Each table is a JSON string
// literal (see scripts/gen-tables.py) decoded once, lazily, on first use;
// the decode result is cached. Never build a typed literal of this size:
// it takes the compiler past its memory on Linux.

import Foundation

/// The named character reference table (§13.2.5.6, the named character
/// reference state; the data is the HTML Standard's entities.json).
public enum NamedCharacterReferences {
    /// The decoded table: name (with or without the trailing semicolon) to
    /// the code points and replacement characters.
    public static let table: [String: EntityEntry] = decode()

    /// One named character reference's entry.
    public struct EntityEntry: Decodable {
        public let codepoints: [Int]
        public let characters: String
    }

    private static func decode() -> [String: EntityEntry] {
        guard let data = namedCharacterReferencesJSON.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: EntityEntry].self, from: data)
        else {
            return [:]
        }
        return decoded
    }
}

/// The Encoding Standard's index files (the decoders and encoders in M1 and
/// M6 read these; the data is indexes.json).
public enum EncodingIndexes {
    /// The decoded point indexes: index name to its pointer list. Each
    /// entry is either a code point (as a number, the JSON's own form) or
    /// null. The gb18030-ranges index is not here: its entries are ranges
    /// (pairs), not points, so it lives in `ranges`.
    public static let table: [String: [Int?]] = decode()

    /// The gb18030-ranges index: each entry is a [start, end] pointer range
    /// (the spec's "index gb18030 ranges").
    public static let ranges: [[Int]] = decodeRanges()

    private static func decode() -> [String: [Int?]] {
        guard let data = encodingIndexesJSON.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawIndexes.self, from: data)
        else {
            return [:]
        }
        return raw.points
    }

    private static func decodeRanges() -> [[Int]] {
        guard let data = encodingIndexesJSON.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawIndexes.self, from: data)
        else {
            return []
        }
        return raw.ranges
    }

    /// The raw JSON shape: most indexes are pointer lists; gb18030-ranges
    /// is a list of [start, end] pairs. The ranges key is stripped before
    /// the point decode because JSONDecoder cannot mix the two shapes in
    /// one dictionary.
    private struct RawIndexes: Decodable {
        let points: [String: [Int?]]
        let ranges: [[Int]]

        init(from decoder: Decoder) throws {
            // Decode the JSON object's values one at a time: the point
            // indexes are arrays of numbers-or-null, gb18030-ranges is an
            // array of two-number arrays. A single dictionary decode would
            // force one shape on all keys.
            let container = try decoder.singleValueContainer()
            let dict = try container.decode([String: JSONValue].self)
            var points: [String: [Int?]] = [:]
            var ranges: [[Int]] = []
            for (key, value) in dict {
                if key == "gb18030-ranges" {
                    if case .array(let items) = value {
                        ranges = items.compactMap { item in
                            if case .array(let pair) = item, pair.count == 2 {
                                return pair.compactMap {
                                    if case .number(let n) = $0 { return n }
                                    return nil
                                }
                            }
                            return nil
                        }
                    }
                } else if case .array(let items) = value {
                    points[key] = items.map { item in
                        if case .number(let n) = item { return n }
                        return nil
                    }
                }
            }
            self.points = points
            self.ranges = ranges
        }
    }

    /// A minimal JSON value for the raw decode.
    private enum JSONValue: Decodable {
        case number(Int)
        case array([JSONValue])
        case null

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() {
                self = .null
                return
            }
            if let n = try? container.decode(Int.self) {
                self = .number(n)
                return
            }
            if let arr = try? container.decode([JSONValue].self) {
                self = .array(arr)
                return
            }
            throw DecodingError.typeMismatch(
                JSONValue.self,
                .init(codingPath: decoder.codingPath,
                      debugDescription: "expected a number, an array, or null"))
        }
    }
}

/// The Encoding Standard's encoding and label table (the sniffing algorithm
/// and `encoding` parameter resolve labels through this; the data is
/// encodings.json).
public enum EncodingLabels {
    /// The decoded table: encoding name to its labels.
    public static let table: [String: [String]] = decode()

    private static func decode() -> [String: [String]] {
        guard let data = encodingLabelsJSON.data(using: .utf8),
              let list = try? JSONDecoder().decode([Entry].self, from: data)
        else {
            return [:]
        }
        var result: [String: [String]] = [:]
        for e in list { result[e.name] = e.labels }
        return result
    }

    struct Entry: Decodable {
        let name: String
        let labels: [String]
    }
}