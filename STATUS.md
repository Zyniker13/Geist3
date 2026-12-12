# Status

- **Current milestone:** M5 (serialization), with M3's adoption agency and M4's hard fragment edge cases blocked
- **Last done:** the M5 HTML fragment serializer (§13.3, the html5lib serializer) is implemented: `SerializerOptions` (quoteChar, quoteAttrValues, useTrailingSolidus, minimizeBooleanAttributes, escapeLtInAttrs, escapeRcdata, stripWhitespace, injectMetaCharset, encoding), `SerializerToken` (startTag, endTag, emptyTag, characters, comment, doctype), and the `Serializer.serialize` algorithm with attribute-value quoting and escaping (auto quote selection, the `&`/`<`/`>`/quote escaping), character-data escaping (with RCDATA handling), void elements, boolean-attribute minimization, and whitespace stripping. The serializer conformance harness converts the html5lib token format and runs the serializer: 116/230 cases pass; the remaining 114 (mostly optionaltags.test's optional-tag omission and injectmeta.test's meta-charset injection) are listed in expected-failures.txt. The tree builder remains at 1,215/1,792 (67.9%) with every insertion mode from initial to after-after-frameset and all M4 fragment parsing in place (2026-12-12).
- **Next step:** M5 continues — implement the optional-tag omission (optionaltags.test, 181 cases: the html5lib serializer omits optional start/end tags for html, head, body, p, and the others based on the following token) and the meta-charset injection (injectmeta.test, 9 cases), then the round-trip invariant for 10,000 seeded inputs. The M3 adoption agency nested cloning and the M4 hard fragment edge cases (table-voodoo foster-parenting, foreign-content-in-table-modes, MathML integration points, heading close, html-context fragment) stay blocked pending deeper verification.
- **Blocked on:** the adoption agency nested cloning is the hardest remaining M3 work. It is partially implemented (adoption01 5/18): the simple no-furthestBlock and basic formatting-element cases pass, but the nested cloning (cases needing the Keep case's lastNode chaining, e.g. `<a>1<b>2</a>3</b>` wrapping the trailing text in a cloned `b`) and the table-voodoo foster-parenting interaction (e.g. `<table><a>1<p>2</a>3</p>`) are not. The inner loop's lastNode chaining is implemented and neutral. A spec-faithful rewrite of the final Keep section regressed the total by 11, because the exact tree structure cannot be determined without step-by-step verification against a consistent spec/test pair. An earlier aggressive rewrite also regressed by 12. So it is being done carefully on a branch rather than merged blind.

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