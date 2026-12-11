# Status

- **Current milestone:** M2 (tokenizer)
- **Last done:** 6,672/6,824 token cases and 6,042/6,824 error-code cases match html5lib; parse-error tracking with line/column implemented (2026-12-11).
- **Next step:** the remaining error codes (input-stream control/noncharacter errors belong to §13.2.3.2's preprocessing layer), the CDATA state, then M3.
- **Blocked on:** nothing.

## Pass counts (2026-12-11)

- Public API: 3/3 pass.
- Tokenizer: 6,672/6,824 token cases (97.8%) and 6,042/6,824 error-code cases (88.5%) match html5lib. Every §13.2.5 state family is implemented, and the DOCTYPE, tag-open, markup-declaration, comment, and character-reference parse errors are wired with line/column. The largest remaining error gaps are control-character-in-input-stream and noncharacter-in-input-stream, which belong to §13.2.3.2's input-stream preprocessing (a separate layer the tokenizer probe does not run), plus the CDATA state and a few deep edge cases.
- Serializer: 0 of ~190 cases pass (listed until M5).
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 0 of 1,792 cases pass (listed until M3).

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.