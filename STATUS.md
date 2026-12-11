# Status

- **Current milestone:** M3 (tree construction)
- **Last done:** tree builder foundation — the stack of open elements, the insertion-mode dispatch, and the initial/before-HTML/before-head/in-head/after-head/in-body modes wired to the tokenizer; the tree-construction conformance harness runs (0/1,792 matched, the builder is at its start) (2026-12-11).
- **Next step:** implement the tree builder's insertion modes (§13.2.6.4) and the named algorithms (the adoption agency, foster parenting, foreign content), then M4 (fragments and scripting).
- **Blocked on:** nothing.

## Pass counts (2026-12-11)

- Public API: 3/3 pass.
- Tokenizer: 6,713/6,824 token cases (98.4%) and 6,756/6,824 error-code cases (99.0%) match html5lib. Every §13.2.5 state family is implemented. The remaining error gaps are a granular tail of deep edge cases.
- Serializer: 0 of ~190 cases pass (listed until M5).
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 0 of 1,792 cases match (the builder is at its start; M3 in progress).

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.