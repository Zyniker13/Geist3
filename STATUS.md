# Status

- **Current milestone:** M2 (tokenizer)
- **Last done:** 6,307 of 6,824 html5lib tokenizer cases pass (92%); the rest are script data states, CDATA, and probe artifacts from feeding raw input without preprocessing (2026-12-11).
- **Next step:** the script data state family, then M3 (tree construction).
- **Blocked on:** nothing.

## Pass counts (2026-12-11)

- Public API: 3/3 pass.
- Tokenizer: 6,307 of 6,824 cases pass. Named entities, numeric references, RCDATA/RAWTEXT, DOCTYPE (all identifier forms), comments (all dash/bang states), and attributes with character references are implemented. The conformance probe undercounts slightly because it feeds raw input without the input-stream preprocessing (CR→LF), so a few CR cases read as failures.
- Serializer: 0 of ~190 cases pass (listed until M5).
- Encoding: 67 of 82 cases pass through the sniffer.
- Tree construction: 0 of 1,792 cases pass (listed until M3).

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.
- 2026-12-11: M0 complete (check.sh, CI, four harnesses). M1 decoders and sniffing. M2 tokenizer states through 6,207/6,824 cases.