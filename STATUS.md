# Status

- **Current milestone:** M2 (tokenizer)
- **Last done:** 6,674/6,824 token cases and 6,606/6,824 error-code cases match html5lib (96.8%); parse-error tracking with line/column implemented across every state family (2026-12-11).
- **Next step:** the processing-instruction errors, the remaining unexpected-null-character gaps, then M3.
- **Blocked on:** nothing.

## Pass counts (2026-12-11)

- Public API: 3/3 pass.
- Tokenizer: 6,674/6,824 token cases (97.8%) and 6,606/6,824 error-code cases (96.8%) match html5lib. Every §13.2.5 state family is implemented (data, character references, RCDATA/RAWTEXT, script data, PLAINTEXT, CDATA, tags, attributes, DOCTYPE, comments), and the parse errors are wired with line/column across all of them, including the input stream's control-character and noncharacter errors. The remaining error gaps are the processing-instruction errors (~49), some unexpected-null-character positions (~30), and a few attribute/doctype corners.
- Serializer: 0 of ~190 cases pass (listed until M5).
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 0 of 1,792 cases pass (listed until M3).

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.