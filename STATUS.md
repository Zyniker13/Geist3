# Status

- **Current milestone:** M1 (input stream and encodings)
- **Last done:** legacy single-byte decoder, §9.1, with hole-pinning tests (2026-12-10).
- **Next step:** M1's UTF-8 and UTF-16 decoders, then the sniffing algorithm §13.2.3.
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