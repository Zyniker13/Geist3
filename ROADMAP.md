# Roadmap

Goal: `swift-html` 0.1.0, a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, Linux) that parses HTML exactly as the WHATWG HTML Standard's parsing section (§13.2) defines it, from bytes or text to a document tree, and serializes it back, with identical results on every platform.

Fixed choices:
- Swift Package Manager only; one library product, `HTML`; no dependencies outside the Swift standard library and Foundation, and no use of WebKit, libxml2, `XMLDocument`, or any C code; MIT license.
- `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`, free on public repositories).
- The spec is the WHATWG HTML Standard (parsing, §13.2, and serializing, §13.3) and the WHATWG Encoding Standard, at the dated snapshots named in `docs/SPEC.md`. Write each state, insertion mode, and algorithm from the spec text, with the section in a comment, and keep the code in the spec's own shape: one function per tokenizer state and per insertion mode.
- Data from the standards (the named character references in `entities.json`, and the Encoding Standard's index files) is vendored with its source and license in `Tests/Conformance/SOURCE.md` and turned into Swift tables by a script in `scripts/`. Generated tables are string literals decoded at first use, never large typed array or dictionary literals (those take the compiler past its memory on Linux). The generated files are committed, and `scripts/check.sh` regenerates them and fails on any difference.
- API: `HTMLParser.parse(_ bytes: some Collection<UInt8>, encoding:)`, `parse(_ string: String)`, and `parseFragment(_:context:)` return a `Document` or a list of nodes. The tree is a small value of the parser's own: `Document`, `DocumentType`, `Element` (with namespace, local name, and attributes in order, each with its namespace), `Text`, and `Comment`, with parent and child navigation. Parse errors are collected with their spec error code and position, never thrown; the parser always produces a tree.
- Safe by default: configurable limits on input size, tree depth (the spec's own nesting does not cap it), node count, and attribute count, with an error rather than a crash or a hang past each. Scripting is off by default, and a flag selects the scripting-enabled parse for `<noscript>`.

Oracles:
- html5lib-tests (github.com/html5lib/html5lib-tests, MIT), vendored at a pinned commit under `Tests/Conformance/html5lib-tests/` with `SOURCE.md`: every `tokenizer/*.test` case (with each initial state it lists, the double-escaped forms, and the error codes), every `tree-construction/*.dat` case (both with scripting off and on where the case says, the `#document-fragment` cases, and the `#errors` and `#new-errors` lists, checked as far as a decision in `docs/decisions/` sets out), every `serializer/*.test` case, and every `encoding/*.dat` case.
- The WHATWG Encoding Standard's index files: each single-byte and multi-byte decoder checked against its index for every byte or byte sequence the index covers, and each encoder for every code point.
- The standards themselves: each tokenizer state, insertion mode, and named algorithm (the adoption agency algorithm, reconstructing the active formatting elements, foster parenting, resetting the insertion mode, the encoding prescan) written into tests with its section number in the test name.
- Invariants on 10,000 seeded random inputs mixing tags, attributes, character references, comments, tables, formatting elements, and foreign content: parsing never crashes or hangs within the limits, parsing the serialization of a tree gives an equal tree, and parsing the same text as bytes in UTF-8 and as a `String` gives the same tree.

Every harness prints its pass count per file. Cases expected to fail for now are listed in `Tests/Conformance/expected-failures.txt`, one file, case, and reason per line, never skipped silently; the harness fails if a listed case starts passing, so the list only ever shrinks.

## M0: Skeleton, data, and CI
Package `HTML`, `scripts/check.sh` (swift build, swift test, regenerate tables and `git diff --exit-code`), `.github/workflows/ci.yml` on `ubuntu-latest` and `macos-latest`, the vendored test suite and data with `SOURCE.md`, `docs/SPEC.md`, the table generator, and the harnesses for the tokenizer, tree-construction, serializer, and encoding tests.
Done when: `scripts/check.sh` passes locally and on CI, and `STATUS.md` records the starting pass counts.

## M1: Input stream and encodings
The Encoding Standard's decoders for UTF-8, UTF-16LE, UTF-16BE, and every single-byte encoding, with its label table; the HTML encoding sniffing algorithm (§13.2.3: BOM, transport-layer hint, the prescan of the first 1024 bytes for `<meta>`, and the default); and input-stream preprocessing (newline normalization and the surrogate, noncharacter, and control-character errors).
Done when: every `encoding/*.dat` case passes, the decoders match their index files, and tests cover each step of the sniffing algorithm.

## M2: Tokenizer
Every tokenizer state in §13.2.5, the named character reference table from `entities.json` with the longest-match and legacy rules, numeric character references with their replacement table, and every parse error code.
Done when: every `tokenizer/*.test` case passes in every initial state it lists, with its error codes, and every state has a test named after it.

## M3: Tree construction
The tree builder (§13.2.6): the stack of open elements, the list of active formatting elements and its reconstruction, the adoption agency algorithm, foster parenting, every insertion mode from "initial" to "after after frameset", `<template>` with its insertion-mode stack, and foreign content (SVG and MathML, with attribute and tag-name adjustments and the integration points).
Done when: every `tree-construction/*.dat` document case passes with scripting off, and every insertion mode and named algorithm has a test named after it.

## M4: Fragments and scripting
Fragment parsing with a context element (§13.4), and the scripting-enabled parse.
Done when: every `#document-fragment` case and every case marked for scripting passes, and `expected-failures.txt` holds no tree-construction case.

## M5: Serialization
The HTML fragment serialization algorithm (§13.3) with the html5lib serializer options the tests use (quote characters, omitting optional tags, minimizing boolean attributes, escaping `<` and `>` in attributes, and the rest).
Done when: every `serializer/*.test` case passes, and the round-trip invariant holds for 10,000 seeded inputs.

## M6: Multi-byte encodings
The Encoding Standard's decoders and encoders for gb18030, GBK, Big5, EUC-JP, ISO-2022-JP, Shift_JIS, and EUC-KR, from their index files, and `replacement`.
Done when: each decoder and encoder matches its index file for every entry, the Standard's error handling for each has tests named after its steps, and `expected-failures.txt` is empty.

## M7: Limits and API
The limits from Fixed choices, each with a test that a hostile input fails within it (deep nesting, a huge attribute list, an endless comment, millions of misnested formatting elements), and the tree API: navigation, attribute lookup by namespace and name, text content, and a streaming token API for callers who don't need a tree.
Done when: each limit and each API has tests, and the invariants hold for 10,000 seeded inputs.

## M8: Performance
A benchmark (parse 100 MB of generated real-world-shaped HTML and the html5lib tree-construction inputs, from bytes and from `String`, and serialize it back) with a quick mode in `scripts/check.sh` and the numbers in `docs/PERF.md`. A scaling test in quick mode checks that 4 times the input takes less than 8 times the time, including inputs that stress the adoption agency algorithm and the list of active formatting elements.
Done when: the benchmark and the scaling test run in `scripts/check.sh`, and `docs/PERF.md` records the numbers.

## M9: Documentation and 0.1.0
README API guide with examples verified against the real API by a test, `CHANGELOG.md`, and tag `v0.1.0`.
Done when: the tag is pushed on a commit whose CI is green on both platforms. Then list "Move to BITS-Freeware" under Needs the Maintainer.
