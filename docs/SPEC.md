# The specifications this library follows

This library is written from the spec text, never from another
implementation's source. Every tokenizer state, insertion mode, and named
algorithm is implemented in the spec's own shape, with the section number
in a comment and in the test name.

## WHATWG HTML Standard

- Living Standard: https://html.spec.whatwg.org/multipage/
- Retrieval date of the data files: 2026-12-10 (entities.json Last-Modified
  2025-11-12).
- Sections used:
  - §13.2.3 The input stream (encoding sniffing, §13.2.3.1–13.2.3.2; the
    preprocessor, §13.2.3.2's newline normalization and error handling).
  - §13.2.5 The tokenizer (every state, §13.2.5.5–13.2.5.65; the numeric
    character reference end state; the named character reference
    tables).
  - §13.2.6 The tree construction (the stack of open elements, the list of
    active formatting elements, every insertion mode from "initial" to
    "after after frameset", the adoption agency algorithm, foster
    parenting, foreign content).
  - §13.2.6.5.2.3 and the scripting flag (§13.2.6.4.2's noscript handling,
    the scripting-enabled parse).
  - §13.4 Fragment parsing (parseFragment with a context element).
  - §13.3 The HTML fragment serialization algorithm (the serializer).

## WHATWG Encoding Standard

- Living Standard: https://encoding.spec.whatwg.org/
- Retrieval date: 2026-12-10.
- Sections used:
  - The encoding sniffing algorithm's prescan and default (§13.2.3.1 of
    the HTML Standard references the Encoding Standard's "decode" and
    "sniffing" steps).
  - The decoders and encoders for UTF-8, UTF-16LE, UTF-16BE, every
    single-byte encoding, and the multi-byte encodings (gb18030, GBK,
    Big5, EUC-JP, ISO-2022-JP, Shift_JIS, EUC-KR), from the index files
    in `Tests/Conformance/indexes.json`.
  - The replacement encoding's decoder and encoder.

## Data files

The named character references come from the HTML Standard's
`entities.json` and the indexes from the Encoding Standard's
`indexes.json`, both vendored under `Tests/Conformance/` with their
retrieval dates recorded in `Tests/Conformance/SOURCE.md`. They are turned
into Swift tables by `scripts/gen-tables.py`.