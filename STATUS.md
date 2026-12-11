# Status

- **Current milestone:** M2 (tokenizer)
- **Last done:** 6,672/6,824 token cases and 6,320/6,824 error-code cases match html5lib; parse-error tracking with line/column implemented across the DOCTYPE, tag, comment, attribute, and character-reference states (2026-12-11).
- **Next step:** the input-stream control/noncharacter errors (§13.2.3.2, a separate layer), the CDATA state, then M3.
- **Blocked on:** nothing.

## Pass counts (2026-12-11)

- Public API: 3/3 pass.
- Tokenizer: 6,672/6,824 token cases (97.8%) and 6,320/6,824 error-code cases (92.6%) match html5lib. Every §13.2.5 state family is implemented, and the parse errors are wired with line/column across the DOCTYPE, tag-open, markup-declaration, comment, attribute, and character-reference states. The largest remaining error gaps are control-character-in-input-stream (116) and noncharacter-in-input-stream (68), which belong to §13.2.3.2's input-stream preprocessing — a separate layer from the tokenizer (§13.2.5) that the html5lib tokenizer harness runs but this tokenizer probe does not; plus the CDATA state and a few deep edge cases.
- Serializer: 0 of ~190 cases pass (listed until M5).
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 0 of 1,792 cases pass (listed until M3).

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.