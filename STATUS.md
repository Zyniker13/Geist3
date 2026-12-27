# Status

- **Current milestone:** M10 (close the gaps, 0.2.0). Steps 1–4 are done; step 5 (the adoption agency nested cloning) is in progress. The conformance tail is being ground down case by case.
- **Last done:** a long run of verified tree-construction fixes: the doctype states route their missing-quote anything-else to the bogus DOCTYPE state, the tree-construction harness renders doctype identifiers and namespaced attributes, the in-table `</table>`/input/style/script/template/text rules, the table scope's boundaries, the in-body title/textarea and heading close-a-p rules, the before-head whitespace rule, the in-frameset noframes rule, the pre/listing/textarea newline snapping, the nobr start-tag rule, the in-table text insertion mode, CDATA-in-foreign-content, foreign-content NUL replacement, self-closing foreign elements, the quirks-mode determination, the after-head body frameset-ok flag, the after-head head-element-pointer rule, and the fragment tokenizer start state for integration points. Tree construction is at 1,429/1,792, the tokenizer at 6,819/6,824 (99.9%), and the serializer at 217/230 plus the round-trip invariant.
- **Next step:** M10 step 5: the adoption agency nested cloning. The character-token reconstruction (§13.2.6.4.5's "any other character token: reconstruct the active formatting elements") is spec-correct and fixes adoption01 cases 1–2, but the nested-cloning cases (adoption01 cases 4–18, and the tests26/webkit02/tests_innerHTML_1 clusters) need a comprehensive fix with a unit test per spec step. The remaining tree-construction cases are the adoption agency nested cloning, the in-template mode-switching (template cases), the foreign-content end-tag handling, the after-frameset mode, and a granular tail; the tokenizer's last 5 cases are html5lib-specific quirks.
- **Blocked on:** nothing is blocked; the adoption agency nested cloning is the current work item, approached step by step from the spec per Mahler's M10 plan.

## Pass counts (2026-12-27, M10)

The counts below are the real results from the merged conformance harnesses; `expected-failures.txt` holds exactly the 392 cases that do not pass.

- Public API: 3/3 pass.
- Tokenizer: 6,819/6,824 token cases (99.9%) match html5lib. Every §13.2.5 state family is implemented. The remaining 5 cases are html5lib-specific quirks (the `lowercase endtags` script-data case, `<a a =>`, and the three xmlViolation cases).
- Serializer: 217/230 cases pass (94.3%); the remaining 13 are listed in expected-failures.txt. The meta-charset injection, the first-table-section start-tag omission, and the round-trip invariant (serialize, re-tokenize, re-serialize is a fixed point, 10,000 seeded inputs) are done.
- Encoding: 71 of 82 cases pass through the sniffer; the remaining 11 are listed.
- Tree construction: 1,429 of 1,792 cases match (79.7%), including all M4 fragment-parsing cases that the builder handles. Every insertion mode from initial to after-after-frameset is implemented. The remaining 363 cases are the adoption agency nested cloning, the in-template mode-switching, the M4 hard fragment edge cases, and a granular tail.

## Needs the Maintainer

- Nothing yet. The move to BITS-Freeware waits for M10.

## Log

- 2026-12-27: M10 conformance grind: tree construction 1,309 → 1,429 (+120 cases) via doctype states, in-table rules, table scope, close-a-p, before-head whitespace, in-frameset noframes, newline snapping, nobr rule, in-table text mode, CDATA-in-foreign-content, foreign NUL replacement, namespaced attributes, self-closing foreign elements, quirks mode, after-head body frameset-ok, after-head head-element-pointer, fragment integration-point start state. expected-failures 535 → 392.
- 2026-12-26: M10 conformance grind: bogus DOCTYPE state, domjs escape unescaping, empty numeric reference semicolon, encoding prescan quote handling. Tokenizer 6,809/6,824, encoding 71/82.
- 2026-12-12: review of 0.1.0: tree construction 1,305/1,792, expected-failures never shrunk, files past 400 lines; M10 added.
- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.