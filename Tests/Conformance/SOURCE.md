# Vendored conformance data

This directory holds the test suites and standard data this library is held
to. Everything here is committed as-is from its upstream source; the only
edits allowed are updates from upstream, recorded in the commit.

## html5lib-tests

- Source: https://github.com/html5lib/html5lib-tests (MIT license, see
  `html5lib-tests/LICENSE`).
- Pinned commits:
  - `html5lib-tests/` (tokenizer, serializer, encoding tests, LICENSE,
    README): commit `c5495c539ca8a79c3c5107f5f14010bcff9a35d5`
    ("Fix incorrect error order and remove obsolete tests", 2026-12-10).
  - `html5lib-tests/tree-construction/`: commit
    `9329e64694e7835d0dcff9811e22856ef6ad16f9` ("Add test for AAA step
    4.3", 2026-06-22). The tree-construction tests were removed from
    html5lib-tests in commit `224991e` ("Tree construction tests have
    moved to WPT", 2026-06-26); this directory pins the last commit that
    still had them, so the suite the ROADMAP names is available. They are
    also maintained at
    https://github.com/web-platform-tests/wpt/tree/master/html/syntax/parsing
    and can be re-synced from there if upstream changes.
- Layout: `tokenizer/*.test` (JSON), `tree-construction/*.dat`,
  `serializer/*.test` (JSON), `encoding/*.dat`, `encoding/scripted/`,
  `encoding/chardet/`.

## WHATWG data files

- `entities.json`: the WHATWG HTML Standard's named character references,
  from https://html.spec.whatwg.org/entities.json, retrieved 2026-12-10
  (Last-Modified: Wed, 12 Nov 2025 00:20:03 GMT). License: the HTML
  Standard's data files are community-specified; this library's use follows
  the Standard's terms.
- `indexes.json`: the WHATWG Encoding Standard's index files, from
  https://encoding.spec.whatwg.org/indexes.json, retrieved 2026-12-10
  (Last-Modified: Thu, 10 Dec 2026 14:34:38 GMT).
- `encodings.json`: the WHATWG Encoding Standard's encoding and label
  table, from https://encoding.spec.whatwg.org/encodings.json, retrieved
  2026-12-10 (same Last-Modified).

These three files are turned into Swift tables by `scripts/gen-tables.py`;
the generated files are committed under `Sources/HTML/Generated/` and
`scripts/check.sh` regenerates them and fails on any difference.

## expected-failures.txt

Cases that fail for now, one `file: case: reason` per line. The harness
fails if a listed case starts passing, so the list only ever shrinks.