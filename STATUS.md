# Status

- **Current milestone:** M3 (tree construction)
- **Last done:** tree builder at 1,116/1,792 cases (62.3%); tests16 is 188/197. The in-head-noscript insertion mode (§13.2.6.4.16) is implemented for scripting-disabled noscript: the noscript start tag in head inserts a normal element and switches to it, the noscript end tag pops back to in-head, head-allowed tokens are processed by the in-head rules, and anything else pops the noscript and reprocesses (+9). The form element pointer and form start tag rules are implemented. Title and textarea inside foreign content are inserted as foreign elements. The in-body mode ignores caption, col, colgroup, frame, head, tbody, td, tfoot, th, thead, and tr start tags. The in-frameset mode processes character tokens character by character. The in-head mode inserts whitespace character tokens. An html start tag in body merges its attributes into the html element. The in-caption insertion mode is implemented. The select start tag pops to an open select or inserts through the in-body path. The before-html mode ignores whitespace. A dd or dt start tag closes the first dd or dt found. A numeric character reference with no digits emits the original x or X. The plaintext element switches the tokenizer to the PLAINTEXT state. The dd, dt, and li start tags walk up the stack. A br end tag in body is acted on as a br start tag. Closing a p element generates implied end tags except for p and uses button scope. The rp and rt start tags generate implied end tags except for rtc elements. The namespaced attribute table fixes xlink and xml attributes; the body element carries the token's attributes. The SVG tag-name adjustment table restores camelCase SVG element names. An HTML breakout start tag in foreign content pops the foreign elements. The option and optgroup start tags close an open option. A formatting element start tag inside foreign content is inserted in the foreign namespace. The CR/CRLF normalization is fixed. The in-column-group insertion mode is implemented. The script data escaped and base end tag name states emit the character that ends a non-script end tag as text. The script data double escaped dash states replace NUL with U+FFFD. Template content elements follow a content element stack. The builder now handles every insertion mode from initial to after-after-frameset. The builder handles the table and template insertion modes, void elements, the in-body structural rules, the adoption agency, foreign content namespaces and integration points, and implied head/body at EOF (2026-12-11).
- **Next step:** the adoption agency nested cloning (the biggest remaining chunk), the option-without-select case, then M4.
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