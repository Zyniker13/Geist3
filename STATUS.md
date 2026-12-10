# Status

- **Current milestone:** M0 (Skeleton, data, and CI)
- **Last done:** all four harnesses (tokenizer, serializer, encoding, tree construction) green (2026-12-10).
- **Next step:** M1, the Encoding Standard decoders and sniffing.
- **Blocked on:** nothing.

## Starting pass counts (2026-12-10)

- Public API: 3/3 pass.
- Tokenizer: 0 of 6,749 unique cases pass (all listed in `expected-failures.txt` until M2).
- Serializer: 0 of ~190 cases pass (listed until M5).
- Encoding: 0 cases pass (listed until M1).
- Tree construction: 0 of 1,792 cases pass (listed until M3).

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.