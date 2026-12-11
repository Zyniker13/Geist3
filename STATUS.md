# Status

- **Current milestone:** M3 (tree construction)
- **Last done:** tree builder at 787/1,792 cases (43.9%); tests16 is 174/197. The script data double escaped dash dash state now closes on `>` and returns to the script data state (§13.2.5.29); tokenizer errors rose to 6,758/6,824. The builder handles the initial/before-HTML/before-head/in-head/after-head/in-body/text modes, the table and template insertion modes, void elements, the in-body structural rules, the adoption agency, foreign content namespaces and integration points, and implied head/body at EOF (2026-12-11).
- **Next step:** the remaining tests16 edge cases (the noscript/scripting-off cases), then the adoption agency's tree restructuring, then M4.
- **Blocked on:** nothing.

## Pass counts (2026-12-11)

- Public API: 3/3 pass.
- Tokenizer: 6,713/6,824 token cases (98.4%) and 6,756/6,824 error-code cases (99.0%) match html5lib. Every §13.2.5 state family is implemented. The remaining error gaps are a granular tail of deep edge cases.
- Serializer: 0 of ~190 cases pass (listed until M5).
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 437 of 1,792 cases match (24.4%); blocks.dat is 48/48. The builder handles the initial/before-HTML/before-head/in-head/after-head/in-body/text modes, the table insertion modes, void elements, the in-body structural rules, and implied head/body at EOF. The byte-array parse path is wired to the decoder and tree builder.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.