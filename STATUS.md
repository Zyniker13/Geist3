# Status

- **Current milestone:** M10 (close the gaps, 0.2.0). Steps 1–4 are done; step 5 (the adoption agency nested cloning) is in progress.
- **Last done:** M10 step 1 (the duplicate conformance harnesses are merged into one per suite, each failing on unlisted failures and on listed cases that now pass; `expected-failures.txt` regenerated from the real results), step 2 (every source file is under 400 lines — the big files InsertionModes, TokenizerStates, Tokenizer, Serializer, and MultiByteDecoder are split by spec group with no behavior change), step 3 (docs/M10-failures.md groups the failing cases by cause with spec sections), and step 4 (the tokenizer fixes: the processing-instruction data state, the conformance harness's sorted attribute rendering, and the self-closing start tag's reconsume — the tokenizer is at 6,800/6,824, 99.6%). The tree builder is at 1,309/1,792 and the serializer at 217/230 plus the round-trip invariant.
- **Next step:** M10 step 5: the adoption agency nested cloning. The character-token reconstruction (§13.2.6.4.5's "any other character token: reconstruct the active formatting elements") is spec-correct and fixes adoption01 case 4, but it exposes incomplete nested-cloning handling in tests1 case 81 and tricky01 case 1 (net −1), so it needs a comprehensive nested-cloning fix with a unit test per spec step. Then step 6 (the serializer's 13 cases) and the 0.2.0 release.
- **Blocked on:** nothing is blocked; the adoption agency nested cloning is the current work item, approached step by step from the spec per Mahler's M10 plan.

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