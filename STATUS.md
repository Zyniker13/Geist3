# Status

- **Current milestone:** M3 (tree construction)
- **Last done:** tree builder at 438/1,792 cases. isInScope now uses the scope boundaries (applet, caption, html, table, td, th, marquee, object, template), not the special-element set; the adoption agency creates the formatting-element clone but its tree restructuring for `<a><p></a></p>` is not yet right (2026-12-11).
- **Next step:** the adoption agency's tree restructuring — the expected `<a><p></a></p>` is body > a (empty) + p > a-clone (siblings, not nested), so the original formatting element must be removed from its position and the clone placed in furthestBlock; then foreign content (SVG/MathML) and templates, then M4.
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