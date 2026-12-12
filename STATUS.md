# Status

- **Current milestone:** M4 (fragments and scripting), with M3's adoption agency nested cloning blocked
- **Last done:** tree builder at 1,199/1,792 cases (66.9%). M4 fragment parsing (§13.4) is implemented: `HTMLParser.parseFragment` now builds a real fragment with a fragment context element, a context-based tokenizer starting state (title/textarea→RCDATA, style/xmp/iframe/noembed/noframes→RAWTEXT, script→script data, plaintext→PLAINTEXT, else data), and the initial insertion mode reset from the context element (td/th→in cell, tr→in row, tbody/thead/tfoot→in table body, caption→in caption, colgroup→in column group, table→in table, template→in template, frameset→in frameset, head→in head, else in body). The tree-construction harness now counts the `#document-fragment` cases, which added +83 matches. The `parseFragmentReturnsNodes` public-API test now asserts real fragment output. M3's tree builder remains at every insertion mode from initial to after-after-frameset, with the in-head-noscript mode, form element pointer, in-caption mode, select handling, foreign content (breakout tags, tag-name and namespaced-attribute adjustment, title/textarea as foreign elements), list-item and close-a-p rules, plaintext state, and CR/CRLF normalization all in place (2026-12-12).
- **Next step:** M4 continues — the scripting-enabled parse and the remaining fragment cases (foreign-fragment, tests_innerHTML_1, tests6, math, svg contexts); then M5 (serialization). The adoption agency nested cloning (M3) stays blocked pending step-by-step verification.
- **Blocked on:** the adoption agency nested cloning is the hardest remaining M3 work. It is partially implemented (adoption01 5/17, adoption02 0/3): the simple no-furthestBlock and basic formatting-element cases pass, but the nested cloning (cases needing the Keep case's lastNode chaining, e.g. `<a>1<b>2</a>3</b>` wrapping the trailing text in a cloned `b`) and the table-voodoo foster-parenting interaction (e.g. `<table><a>1<p>2</a>3</p>`) are not. The inner loop's lastNode chaining is implemented and neutral. A spec-faithful rewrite of the final Keep section regressed the total by 11, because the exact tree structure cannot be determined without step-by-step verification against a consistent spec/test pair. An earlier aggressive rewrite also regressed by 12. So it is being done carefully on a branch rather than merged blind.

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