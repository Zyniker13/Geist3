# Status

- **Current milestone:** M7 (limits and API) — complete; M8 (performance), M9 (documentation and 0.1.0) remain
- **Last done:** the M7 milestone is complete: the parser limits (ParserLimits: input size, tree depth, node count, and attribute count — all four enforced, each with a hostile-input test) and the tree API (navigation via childElements/descendantElements/elements(withLocalName:), attribute lookup by namespace and name, text content, and the streaming token API tokenize) are implemented and tested. The invariants hold for 10,000 seeded inputs (ParserInvariantTests): parsing never crashes within the limits, and bytes-in-UTF-8 and String parse to the same tree. Before that, the M6 multi-byte decoders and encoders (§10–§13) were implemented (39 tests), and the adoption-agency branch was merged to main with the tree builder at 1,308/1,792 (73.0%) and the serializer at 217/230 (94.3%) plus the round-trip invariant.
- **Next step:** M8 (performance: the benchmark parsing 100 MB and the html5lib tree-construction inputs, the scaling test in quick mode, and docs/PERF.md), then M9 (documentation and 0.1.0).
- **Blocked on:** the adoption agency nested cloning remains the hardest M3 work (adoption01 5/18): the nested cloning (the Keep case's lastNode chaining) and the table-voodoo foster-parenting interaction are not done; spec-faithful rewrites regressed the total, so it needs step-by-step verification against a consistent spec/test pair. The M4 hard fragment edge cases (table-voodoo foster-parenting, foreign-content-in-table-modes, MathML integration points in fragments, html-context fragment) and the serializer's 13 remaining bizarre/ambiguous cases stay listed in expected-failures.txt. The processing-instruction/EOF tokenizer area is a WHATWG-vs-html5lib divergence (PI tokens vs bogus comments); changing it regressed tokenizer conformance by 24, so it is left as the spec describes.

## Pass counts (2026-12-12)

- Public API: 3/3 pass.
- Tokenizer: 6,750/6,824 token cases (98.9%) and ~6,758/6,824 error-code cases (99.0%) match html5lib. Every §13.2.5 state family is implemented. The remaining gaps are a granular tail of deep edge cases.
- Serializer: 217/230 cases pass (94.3%); the remaining 13 (the ambiguous two-meta-charset case and intricate/bizarre optional-tag edge cases) are listed in expected-failures.txt. The meta-charset injection, the first-table-section start-tag omission, and the round-trip invariant (serialize, re-tokenize, re-serialize is a fixed point, 10,000 seeded inputs) are done.
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 1,305 of 1,792 cases match (72.8%), including all M4 fragment-parsing cases that the builder handles. Every insertion mode from initial to after-after-frameset is implemented. The remaining cases are the adoption agency nested cloning, the M4 hard fragment edge cases, and a granular tail.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.