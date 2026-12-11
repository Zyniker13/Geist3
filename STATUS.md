# Status

- **Current milestone:** M3 (tree construction)
- **Last done:** tree builder at 991/1,792 cases (55.3%); domjs-unsafe is 38/49. The in-column-group insertion mode (§13.2.6.4.15) is implemented: it foster parents text, inserts col elements, and switches back to in-table on a colgroup end tag or anything else; the in-table mode now switches to in-column-group on a colgroup start tag. The script data escaped and base end tag name states emit the character that ends a non-script end tag as text. The script data double escaped dash states replace NUL with U+FFFD. Template content elements follow a content element stack. The string parse path normalizes CR and CRLF to LF. The builder now handles every insertion mode from initial to after-after-frameset. The builder handles the table and template insertion modes, void elements, the in-body structural rules, the adoption agency, foreign content namespaces and integration points, and implied head/body at EOF (2026-12-11).
- **Next step:** the remaining domjs/template cases (the colgroup text foster-parenting, deep adoption agency), then M4.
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