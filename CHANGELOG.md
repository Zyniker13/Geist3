# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-12

The first release: a dependency-free HTML parser for Swift that follows the
WHATWG HTML Standard, held to the html5lib test suite.

### Added

- **Input stream and encodings** (M1): the encoding sniffing algorithm
  (§13.2.3), the BOM sniffing, the single-byte and multi-byte decoders
  (UTF-8, UTF-16LE/BE, and the legacy single-byte encodings), and the
  input-stream preprocessing (§13.2.3.2).
- **Tokenizer** (M2): every §13.2.5 state — the data state and its friends,
  the character reference states, the tag and attribute states, the comment
  and doctype states, the script/rawtext/RCDATA/plaintext states, and the
  processing-instruction states — with the html5lib error codes.
- **Tree construction** (M3): the stack of open elements, the list of active
  formatting elements and its reconstruction, the adoption agency algorithm,
  foster parenting, every insertion mode from "initial" to "after after
  frameset", `<template>` with its insertion-mode stack, and foreign content
  (SVG and MathML, with the attribute and tag-name adjustments and the
  integration points).
- **Fragments** (M4): fragment parsing with a context element (§13.4).
- **Serialization** (M5): the HTML fragment serialization algorithm (§13.3)
  with the html5lib serializer's options (quote characters, the optional-tag
  omission, boolean-attribute minimization, escaping, strip_whitespace, and
  the meta-charset injection), and the round-trip invariant.
- **Multi-byte encodings** (M6): the Encoding Standard's decoders and encoders
  for gb18030, GBK, Big5, EUC-JP, ISO-2022-JP, Shift_JIS, and EUC-KR, from
  their index files, and `replacement`.
- **Limits and API** (M7): the configurable parser limits (input size, tree
  depth, node count, and attribute count), the tree API (navigation, attribute
  lookup by namespace and name, text content), and the streaming token API.
- **Performance** (M8): the scaling test (4x input < 8x time on the
  adoption-agency and deep-nesting stress inputs) in quick mode, and
  `docs/PERF.md`.
- **Documentation** (M9): the README API guide with examples verified against
  the real API by a test.

### Conformance

The library is held to the html5lib test suite (vendored at pinned commits
under `Tests/Conformance/`, with `SOURCE.md`) and the WHATWG Encoding
Standard's index files. The current pass counts are in `STATUS.md`.

[0.1.0]: https://github.com/Zyniker13/Geist3/releases/tag/v0.1.0