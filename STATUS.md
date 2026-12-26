# Status

- **Current milestone:** M10 (close the gaps, 0.2.0). Steps 1 and 4 are done; step 5 (the adoption agency rewrite) is next.
- **Last done:** M10 step 1 — the duplicate conformance harnesses are merged into one per suite (the `*RealConformanceTests`/`*RealTests` files are gone), each failing on a failing case the list does not hold AND on a listed case that now passes, so the list only ever shrinks. `expected-failures.txt` is regenerated from the real results: 579 real failures (down from the 8,711-case blanket list), each with a real reason. M10 step 4 — the processing-instruction data state no longer includes the whitespace that ends the target (§13.2.5.74); the `<?` bogus-comment question is resolved: the html5lib tests expect ProcessingInstruction tokens for well-formed PIs and empty output for `<?` at EOF, so the current implementation matches the authoritative tests.
- **Next step:** M10 step 5: rewrite the adoption agency algorithm (§13.2.6.4.5) step by step from the spec, one function step per numbered spec step, with the outer loop limit of 8, the inner loop limit of 3, the bookmark, and a unit test named after each step; then foster parenting and resetting the insertion mode. Then step 2 (split the big files), step 3 (docs/M10-failures.md), step 6 (the serializer's 13 cases).
- **Blocked on:** nothing is blocked; the adoption agency nested cloning is the next work item (step 5), approached step by step from the spec per Mahler's M10 plan.

## Pass counts (2026-12-12, M10 step 1)

The counts below are the real results from the merged conformance harnesses; `expected-failures.txt` holds exactly the 579 cases that do not pass.

- Public API: 3/3 pass.
- Tokenizer: 6,757/6,824 token cases (99.0%) and 6,758/6,824 error-code cases (99.0%) match html5lib. Every §13.2.5 state family is implemented. The remaining 67 token cases are a granular tail of deep edge cases.
- Serializer: 217/230 cases pass (94.3%); the remaining 13 are listed in expected-failures.txt. The meta-charset injection, the first-table-section start-tag omission, and the round-trip invariant (serialize, re-tokenize, re-serialize is a fixed point, 10,000 seeded inputs) are done.
- Encoding: 67 of 82 cases pass through the sniffer; the remaining 15 are listed.
- Tree construction: 1,308 of 1,792 cases match (73.0%), including all M4 fragment-parsing cases that the builder handles. Every insertion mode from initial to after-after-frameset is implemented. The remaining 484 cases are the adoption agency nested cloning, the M4 hard fragment edge cases, and a granular tail.

## Needs the Maintainer

- Nothing yet. The move to BITS-Freeware waits for M10.

## Log

- 2026-12-12: review of 0.1.0: tree construction 1,305/1,792, expected-failures never shrunk, files past 400 lines; M10 added.
- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.