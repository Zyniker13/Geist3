# Status

- **Current milestone:** complete through M9 (0.1.0 tagged, CI green on both platforms); the repository is ready to move to BITS-Freeware
- **Last done:** the M9 milestone is complete: the README API guide with examples verified against the real API by a test (READMEExampleTests), the SerializerToken.from converter, CHANGELOG.md, and the v0.1.0 tag pushed on a commit whose CI is green on both platforms (ubuntu-latest and macos-latest). Before that, the M8 scaling test and docs/PERF.md, the M7 limits/tree-API/invariants, the M6 decoders and encoders, and the adoption-agency branch merge (tree builder 1,308/1,792, serializer 217/230 plus the round-trip invariant) were completed.
- **Next step:** the repository is done through M9; the remaining work is the move to BITS-Freeware (listed under Needs the Maintainer). The blocked M3 adoption agency nested cloning and M4 hard fragment edge cases stay listed in expected-failures.txt for a future pass.
- **Blocked on:** the adoption agency nested cloning remains the hardest M3 work (adoption01 5/18): the nested cloning (the Keep case's lastNode chaining) and the table-voodoo foster-parenting interaction are not done; spec-faithful rewrites regressed the total, so it needs step-by-step verification against a consistent spec/test pair. The M4 hard fragment edge cases (table-voodoo foster-parenting, foreign-content-in-table-modes, MathML integration points in fragments, html-context fragment) and the serializer's 13 remaining bizarre/ambiguous cases stay listed in expected-failures.txt. The processing-instruction/EOF tokenizer area is a WHATWG-vs-html5lib divergence (PI tokens vs bogus comments); changing it regressed tokenizer conformance by 24, so it is left as the spec describes.

## Pass counts (2026-12-12)

- Public API: 3/3 pass.
- Tokenizer: 6,750/6,824 token cases (98.9%) and ~6,758/6,824 error-code cases (99.0%) match html5lib. Every §13.2.5 state family is implemented. The remaining gaps are a granular tail of deep edge cases.
- Serializer: 217/230 cases pass (94.3%); the remaining 13 (the ambiguous two-meta-charset case and intricate/bizarre optional-tag edge cases) are listed in expected-failures.txt. The meta-charset injection, the first-table-section start-tag omission, and the round-trip invariant (serialize, re-tokenize, re-serialize is a fixed point, 10,000 seeded inputs) are done.
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 1,305 of 1,792 cases match (72.8%), including all M4 fragment-parsing cases that the builder handles. Every insertion mode from initial to after-after-frameset is implemented. The remaining cases are the adoption agency nested cloning, the M4 hard fragment edge cases, and a granular tail.

## Needs the Maintainer

- Move to BITS-Freeware: the swift-html library is complete through M9 (0.1.0 tagged, CI green on both platforms). Per the ROADMAP, the repository moves to BITS-Freeware when it is done.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.