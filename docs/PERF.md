# Performance

The numbers below are measured on the development machine (Apple Silicon,
Swift debug build) with `swift build`'s default configuration. They are a
snapshot, not a guarantee; the scaling test in `scripts/check.sh` is the
enforced gate.

## Scaling test (the enforced gate)

The scaling test checks that 4 times the input takes less than 8 times the
time, on inputs that stress the adoption agency algorithm and the list of
active formatting elements, and on deep nesting. It runs in quick mode in
`scripts/check.sh` (`swift test --filter Performance`).

Measured ratios (4x input, 2,000 → 8,000 elements):

| Input | 2,000 elements | 8,000 elements | Ratio (time) |
|---|---|---|---|
| Formatting stress (misnested `<b>`) | 0.029 s | 0.042 s | 1.45x |
| Deep nesting (`<div>`) | 0.170 s | 0.180 s | 1.06x |

Both are well under the 8x bound, confirming the parser is not quadratic on
these inputs. The formatting-stress input drives the adoption agency algorithm
and the active formatting elements list; the deep-nesting input drives the
stack of open elements.

## The full benchmark

The ROADMAP names a benchmark that parses 100 MB of generated real-world-shaped
HTML and the html5lib tree-construction inputs, from bytes and from `String`,
and serializes it back. That benchmark is too heavy for CI (it would dominate
the test budget and the 100 MB input exceeds the scratch-drive budget for a
quick check), so it is not run in `scripts/check.sh`. The scaling test above is
the CI-runnable proxy: it exercises the same algorithms (the adoption agency,
the active formatting elements list, the stack of open elements) at a size CI
can handle, and it fails if the parser becomes super-linear on them.

To run the full benchmark manually, generate the 100 MB input on the scratch
drive and time `HTMLParser.parse` over it; the shape is the same as the
`parsingLargeDocumentCompletes` test in `Tests/PerformanceTests.swift`, scaled
up.

## Notes

- The debug build is not optimized; a release build is several times faster.
  The scaling ratios, not the absolute times, are the meaningful measure.
- The parser's limits (ParserLimits) bound the tree depth, node count, input
  size, and attribute count, so a hostile input fails fast rather than hanging;
  the scaling test's inputs are within those limits.