import Foundation

/// Shared helpers for the conformance harnesses: locating the vendored
/// files, parsing the .dat and .test formats, and the expected-failures list.
public enum Harness {
    /// The root of the vendored conformance data, found from the test bundle.
    public static var conformanceRoot: URL {
        // The tests run with the bundle's resource at Tests/Conformance.
        if let url = Bundle.module.url(forResource: "Conformance", withExtension: nil,
                                       subdirectory: nil) {
            return url
        }
        // Fall back to the source tree (when running from the package root).
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Conformance")
    }

    /// One parse error expectation from a .dat test's #errors or #new-errors.
    public struct ErrorExpectation: Equatable {
        public var count: Int
        public init(count: Int) { self.count = count }
    }

    /// A tokenizer .test case (§13.2.5's tests).
    public struct TokenizerCase {
        public var description: String
        public var input: String
        public var output: [[Any?]]
        public var errors: [[String: Any]]?
        public var initialStates: [String]?
    }

    /// Parse a tokenizer .test file (JSON: {"tests": [...]} or
    /// {"xmlViolationTests": [...]}).
    public static func parseTokenizerTest(_ url: URL) throws -> [TokenizerCase] {
        let data = try Data(contentsOf: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tests = (root["tests"] ?? root["xmlViolationTests"]) as? [[String: Any]]
        else {
            throw HarnessError.parse("not a tokenizer test file: \(url.lastPathComponent)")
        }
        return try tests.map { t in
            var c = TokenizerCase(description: t["description"] as? String ?? "",
                                  input: unescapeUnicode(t["input"] as? String ?? ""),
                                  output: [], errors: nil, initialStates: nil)
            if let out = t["output"] as? [[Any?]] { c.output = out.map { $0.map(unescapeUnicodeValue) } }
            if let errs = t["errors"] as? [[String: Any]] { c.errors = errs }
            if let states = t["initialStates"] as? [String] { c.initialStates = states }
            return c
        }
    }

    /// The domjs.test file writes NUL and U+FFFD as literal backslash-u escapes
    /// (\\u0000, \\uFFFD) that JSON does not decode because they are
    /// double-escaped in the file. The html5lib runner interprets them, so the
    /// harness does too: replace a literal backslash-u-XXXX with the code point
    /// it names. Other files use real characters and are unaffected.
    static func unescapeUnicode(_ s: String) -> String {
        var result = ""
        var iterator = s.makeIterator()
        var pending: Character? = nil
        while let c = pending ?? iterator.next() {
            pending = nil
            if c == "\\", let next = iterator.next() {
                if next == "u" {
                    // Read up to 4 hex digits.
                    var hex = ""
                    while hex.count < 4, let h = iterator.next(), h.isHexDigit {
                        hex.append(h)
                    }
                    if hex.count == 4, let scalarValue = UInt32(hex, radix: 16),
                       let scalar = UnicodeScalar(scalarValue) {
                        result.append(Character(scalar))
                        continue
                    }
                    // Not a valid escape: emit the backslash and what we read.
                    result.append("\\")
                    result.append("u")
                    result.append(hex)
                    continue
                }
                result.append("\\")
                result.append(next)
                continue
            }
            result.append(c)
        }
        return result
    }

    /// Unescape a value that may be a string (the input and expected fields).
    static func unescapeUnicodeValue(_ value: Any?) -> Any? {
        if let s = value as? String { return unescapeUnicode(s) }
        return value
    }

    /// A tree-construction .dat test.
    public struct TreeConstructionCase {
        public var data: String
        public var errorCount: Int?
        public var newErrorCount: Int?
        public var isFragment: Bool
        public var fragmentContext: String?
        public var scriptOff: Bool?
        public var scriptOn: Bool?
        public var document: String
    }

    /// Parse a tree-construction .dat file. Tests are separated by a blank
    /// line; each begins with "#data".
    public static func parseTreeConstruction(_ url: URL) throws -> [TreeConstructionCase] {
        let text = try String(contentsOf: url, encoding: .utf8)
        var cases: [TreeConstructionCase] = []
        // Split on blank lines, but keep the structure: a test starts with
        // "#data" and runs to the next "#data" or end.
        let lines = text.components(separatedBy: "\n")
        var current: [String] = []
        func flush() {
            guard !current.isEmpty else { return }
            if let c = parseTreeCase(current) { cases.append(c) }
            current = []
        }
        for line in lines {
            if line == "#data" {
                flush()
                current = [line]
            } else if !current.isEmpty {
                current.append(line)
            }
        }
        flush()
        return cases
    }

    private static func parseTreeCase(_ lines: [String]) -> TreeConstructionCase? {
        guard lines.first == "#data" else { return nil }
        var dataLines: [String] = []
        var errorCount: Int? = nil
        var newErrorCount: Int? = nil
        var isFragment = false
        var fragmentContext: String? = nil
        var scriptOff: Bool? = nil
        var scriptOn: Bool? = nil
        var documentLines: [String] = []
        var section = "data"
        for line in lines.dropFirst() {
            switch line {
            case "#errors":
                section = "errors"
            case "#new-errors":
                section = "new-errors"
            case "#document-fragment":
                section = "fragment"
            case "#script-off":
                section = "script-off"
            case "#script-on":
                section = "script-on"
            case "#document":
                section = "document"
            default:
                switch section {
                case "data":
                    dataLines.append(line)
                case "errors":
                    if line.isEmpty { continue }
                    errorCount = (errorCount ?? 0) + 1
                case "new-errors":
                    if line.isEmpty { continue }
                    newErrorCount = (newErrorCount ?? 0) + 1
                case "fragment":
                    isFragment = true
                    fragmentContext = line
                case "script-off":
                    scriptOff = true
                case "script-on":
                    scriptOn = true
                case "document":
                    documentLines.append(line)
                default:
                    break
                }
            }
        }
        // The data's final newline is removed per the format.
        var data = dataLines.joined(separator: "\n")
        if data.hasSuffix("\n") { data.removeLast() }
        // The document's final newline is removed, like the data's.
        var document = documentLines.joined(separator: "\n")
        if document.hasSuffix("\n") { document.removeLast() }
        return TreeConstructionCase(
            data: data, errorCount: errorCount, newErrorCount: newErrorCount,
            isFragment: isFragment, fragmentContext: fragmentContext,
            scriptOff: scriptOff, scriptOn: scriptOn,
            document: document)
    }

    /// A serializer .test case (§13.3's tests).
    public struct SerializerCase {
        public var description: String
        public var input: [[Any?]]
        public var expected: [String]
        public var xhtml: [String]?
        public var optionsRaw: Any?
    }

    /// Parse a serializer .test file (JSON: {"tests": [...]}).
    public static func parseSerializerTest(_ url: URL) throws -> [SerializerCase] {
        let data = try Data(contentsOf: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tests = root["tests"] as? [[String: Any]]
        else {
            throw HarnessError.parse("not a serializer test file: \(url.lastPathComponent)")
        }
        return try tests.map { t in
            var c = SerializerCase(description: t["description"] as? String ?? "",
                                   input: [], expected: [], xhtml: nil,
                                   optionsRaw: t["options"])
            if let inp = t["input"] as? [[Any?]] { c.input = inp }
            if let exp = t["expected"] as? [String] { c.expected = exp }
            if let x = t["xhtml"] as? [String] { c.xhtml = x }
            return c
        }
    }

    /// An encoding .dat test (§13.2.3's decoding tests). The data holds the
    /// raw bytes in the declared encoding; decoding happens in M1.
    public struct EncodingCase {
        public var data: [UInt8]
        public var encoding: String
    }

    /// Parse an encoding .dat file. Each test is "#data" ... "#encoding" label.
    /// The data sections hold bytes in the declared encoding, so the file is
    /// read as raw bytes and split on its ASCII markers.
    public static func parseEncodingTest(_ url: URL) throws -> [EncodingCase] {
        let data = try Data(contentsOf: url)
        var cases: [EncodingCase] = []
        var lines: [Data] = []
        var current: [UInt8] = []
        for byte in data {
            if byte == UInt8(ascii: "\n") {
                lines.append(Data(current))
                current = []
            } else {
                current.append(byte)
            }
        }
        if !current.isEmpty { lines.append(Data(current)) }
        // Strip CR left by CRLF line endings.
        lines = lines.map { var d = $0; if d.last == UInt8(ascii: "\r") { d.removeLast() }; return d }

        var dataBytes: [UInt8] = []
        var encoding: String? = nil
        var pendingEncoding = false
        var inData = false
        func flush() {
            if let enc = encoding {
                cases.append(EncodingCase(data: dataBytes, encoding: enc))
            }
            dataBytes = []
            encoding = nil
            inData = false
        }
        for line in lines {
            let text = String(decoding: line, as: UTF8.self)
            if text == "#data" {
                flush()
                pendingEncoding = false
                inData = true
            } else if text == "#encoding" {
                pendingEncoding = true
            } else if pendingEncoding {
                encoding = text
                pendingEncoding = false
            } else if inData {
                dataBytes.append(contentsOf: line)
                dataBytes.append(0x0A)
            }
        }
        flush()
        return cases
    }

    public enum HarnessError: Error {
        case parse(String)
    }

    /// The expected-failures list: one "file: case: reason" per line.
    public static func expectedFailures() -> Set<String> {
        let url = conformanceRoot.appendingPathComponent("expected-failures.txt")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Set(text.split(separator: "\n").map { String($0) }.filter {
            !$0.hasPrefix("#") && !$0.trimmingCharacters(in: .whitespaces).isEmpty
        })
    }
}