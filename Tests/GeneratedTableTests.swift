import Testing
import Foundation
@testable import HTML

@Suite("Generated tables")
struct GeneratedTableTests {
    @Test func namedCharacterReferencesDecode() {
        let table = NamedCharacterReferences.table
        #expect(!table.isEmpty, "entities table did not decode")
        // &amp; -> U+0026
        let amp = table["&amp;"]
        #expect(amp != nil)
        #expect(amp?.codepoints == [38])
        #expect(amp?.characters == "&")
        // &lt; -> U+003C
        #expect(table["&lt;"]?.codepoints == [60])
        // The semicolon-less form is in the table too.
        #expect(table["&AMP"]?.codepoints == [38])
    }

    @Test func encodingIndexesDecode() {
        let table = EncodingIndexes.table
        #expect(!table.isEmpty, "indexes table did not decode")
        // windows-1252 is a 128-entry single-byte index.
        let w1252 = table["windows-1252"]
        #expect(w1252?.count == 128)
        // The first entry is U+20AC (euro sign, code point 8364).
        #expect(w1252?[0] == 8364)
        // big5 has 19782 entries (126 leads x 157 trails).
        #expect(table["big5"]?.count == 19782)
    }

    @Test func encodingLabelsDecode() {
        let table = EncodingLabels.table
        #expect(!table.isEmpty, "labels table did not decode")
        #expect(table["UTF-8"]?.contains("utf-8") == true)
        // The label table's names are the spec's own capitalization.
        #expect(table["windows-1252"]?.contains("windows-1252") == true)
        #expect(table["Shift_JIS"]?.contains("shift_jis") == true)
    }

    @Test func tablesAreStringLiteralsNotTypedArrays() {
        // The generated files must be string literals, not typed array or
        // dictionary literals: those take the compiler past its memory on
        // Linux. Check the source files' shape.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/HTML/Generated")
        for name in ["NamedCharacterReferences.swift", "EncodingIndexes.swift",
                     "EncodingLabels.swift"] {
            let url = root.appendingPathComponent(name)
            let source = try! String(contentsOf: url, encoding: .utf8)
            #expect(source.contains("public let"), "\(name) has no string literal constant")
            #expect(!source.contains("[Int] = ["), "\(name) has a typed array literal")
            #expect(!source.contains("[:]"), "\(name) has a dictionary literal")
        }
    }
}