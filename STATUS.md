# Status

- **Current milestone:** M2 (tokenizer)
- **Last done:** 6,676 of 6,824 html5lib tokenizer cases pass (97.8%); all state families implemented, the remaining failures are edge cases (2026-12-11).
- **Next step:** the remaining edge cases (domjs script, xmlViolation, test3 attribute corners), then M3 (tree construction).
- **Blocked on:** nothing.

## Pass counts (2026-12-11)

- Public API: 3/3 pass.
- Tokenizer: 6,676 of 6,824 cases pass (97.8%). Every §13.2.5 state family is implemented: data, character references (named with longest-match and the attribute rule, numeric with the Windows-1252 table), RCDATA/RAWTEXT, script data (escape and double-escape), tags, attributes (lowercased, duplicate-dropping, NUL-replaced), DOCTYPE (all identifier forms), comments (all dash/bang states).
- Serializer: 0 of ~190 cases pass (listed until M5).
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 0 of 1,792 cases pass (listed until M3).

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.