# Status

- **Current milestone:** M5 (serialization), with M3's adoption agency and M4's hard fragment edge cases blocked
- **Last done:** the M5 HTML fragment serializer (§13.3, the html5lib serializer) is implemented and extended: `SerializerOptions`, `SerializerToken`, and `Serializer.serialize` with attribute-value quoting/escaping (empty values quoted), alphabetical attribute sorting, character-data escaping (with RCDATA handling), void elements, boolean-attribute minimization, the strip_whitespace option (collapsing whitespace runs to a single space, with pre/textarea/RCDATA disabling stripping for all descendants via a nesting-depth counter, and the CR LF grapheme cluster handled by Unicode-scalar iteration) — the optional-tag omission for html, head, body, p, li, dt, dd, optgroup, option, colgroup, thead, tbody, tfoot, tr, td, and th (including the first table section's start tag after the table start tag) — and the meta-charset injection (§13.3's inject_meta_charset: replace an existing charset meta's value, or inject `<meta charset=encoding>` at the start of the head). The serializer conformance harness: 217/230 cases pass; the remaining 13 (the ambiguous two-meta-charset case and intricate/bizarre optional-tag edge cases: "following another" table sections and end-tag-followed-by-start-tag) are listed in expected-failures.txt. The round-trip invariant (SerializerRoundTripTests) holds for 10,000 seeded inputs. The tree builder remains at 1,215/1,792 (67.9%) with every insertion mode and all M4 fragment parsing in place (2026-12-12).
- **Next step:** M5 continues — the round-trip invariant and the meta-charset injection are done; the remaining serializer cases are the ambiguous two-meta-charset injectmeta case and the intricate context-dependent optional-tag omission (optionaltags.test, ~15 cases: first-vs-subsequent colgroup/tbody start-tag omission and the tr/td/th end-tag-followed-by-start-tag cases need multi-token lookahead). The M3 adoption agency nested cloning and the M4 hard fragment edge cases (table-voodoo foster-parenting, foreign-content-in-table-modes, MathML integration points, heading close, html-context fragment) stay blocked pending deeper verification.
- **Blocked on:** the adoption agency nested cloning is the hardest remaining M3 work. It is partially implemented (adoption01 5/18): the simple no-furthestBlock and basic formatting-element cases pass, but the nested cloning (cases needing the Keep case's lastNode chaining, e.g. `<a>1<b>2</a>3</b>` wrapping the trailing text in a cloned `b`) and the table-voodoo foster-parenting interaction (e.g. `<table><a>1<p>2</a>3</p>`) are not. The inner loop's lastNode chaining is implemented and neutral. A spec-faithful rewrite of the final Keep section regressed the total by 11, because the exact tree structure cannot be determined without step-by-step verification against a consistent spec/test pair. An earlier aggressive rewrite also regressed by 12. So it is being done carefully on a branch rather than merged blind.

## Pass counts (2026-12-12)

- Public API: 3/3 pass.
- Tokenizer: 6,750/6,824 token cases (98.9%) and ~6,758/6,824 error-code cases (99.0%) match html5lib. Every §13.2.5 state family is implemented. The remaining gaps are a granular tail of deep edge cases.
- Serializer: 217/230 cases pass (94.3%); the remaining 13 (the ambiguous two-meta-charset case and intricate/bizarre optional-tag edge cases) are listed in expected-failures.txt. The meta-charset injection, the first-table-section start-tag omission, and the round-trip invariant (serialize, re-tokenize, re-serialize is a fixed point, 10,000 seeded inputs) are done.
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 1,221 of 1,792 cases match (68.1%), including all M4 fragment-parsing cases that the builder handles. Every insertion mode from initial to after-after-frameset is implemented. The remaining cases are the adoption agency nested cloning, the M4 hard fragment edge cases, the frameset-in-body rules, and a granular tail.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.