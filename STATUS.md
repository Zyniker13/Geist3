# Status

- **Current milestone:** M1 (input stream and encodings)
- **Last done:** byte-stream decoder with BOM handling and preprocessing; encoding conformance runs through the sniffer (2026-12-11).
- **Next step:** M1's remaining single-byte coverage, then the tokenizer (M2).
- **Blocked on:** nothing.

## Starting pass counts (2026-12-10)

- Public API: 3/3 pass.
- Tokenizer: 0 of 6,749 unique cases pass (all listed in `expected-failures.txt` until M2).
- Serializer: 0 of ~190 cases pass (listed until M5).
- Encoding: 67 of 82 cases pass through the sniffer; the rest listed until M1 completes.
- Tree construction: 0 of 1,792 cases pass (listed until M3).

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.