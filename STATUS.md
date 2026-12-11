# Status

- **Current milestone:** M2 (tokenizer)
- **Last done:** 6,687/6,824 token cases and 6,738/6,824 error-code cases match html5lib (98.8%); parse-error tracking with line/column implemented across every state family (2026-12-11).
- **Next step:** the remaining granular error-code tail, then M3 (tree construction).
- **Blocked on:** nothing.

## Pass counts (2026-12-11)

- Public API: 3/3 pass.
- Tokenizer: 6,687/6,824 token cases (98.0%) and 6,738/6,824 error-code cases (98.8%) match html5lib. Every §13.2.5 state family is implemented (data, character references, RCDATA/RAWTEXT, script data, PLAINTEXT, CDATA, processing instructions, tags, attributes, DOCTYPE, comments), and the parse errors are wired with line/column across all of them. The remaining error gaps are a granular tail of deep edge cases (2-22 each): unexpected-null-character positions (~22, several are harness JSON-escape artifacts), eof-in-processing-instruction (~16), and a few attribute-name/unquoted-value/doctype corners.
- Serializer: 0 of ~190 cases pass (listed until M5).
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 0 of 1,792 cases pass (listed until M3).

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.