# Status

- **Current milestone:** M0 (Skeleton, data, and CI)
- **Last done:** check.sh and CI workflow written; tokenizer harness green (2026-12-10).
- **Next step:** serializer and encoding harnesses, then commit M0 and watch CI.
- **Blocked on:** nothing.

## Starting pass counts (2026-12-10)

- Public API: 3/3 pass.
- Tokenizer: 0 of 6,749 unique cases pass (all listed in `expected-failures.txt` until M2).
- Tree construction, serializer, encoding: no harness tests yet.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-10: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-10: vendored conformance data at pinned commits, SPEC.md, table generator, tokenizer harness, expected-failures.txt (6,824 keys), check.sh, CI workflow.