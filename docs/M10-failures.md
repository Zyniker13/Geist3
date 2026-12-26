# M10 failures, grouped by cause

This document groups the conformance cases the library does not yet pass
(see `Tests/Conformance/expected-failures.txt` for the exact list) by their
cause, with the spec section for each cause and the count it covers. The
counts are from the merged conformance harnesses (M10 step 1); each cause is
fixed one at a time, largest first, and this file and the counts are updated
after each fix (M10 step 3).

Current totals: tokenizer 6,800/6,824 (24 fail), tree construction
1,308/1,792 (483 fail), serializer 217/230 (13 fail), encoding 67/82 (15
fail). The `expected-failures.txt` list holds exactly the 535 cases that do
not pass.

## Tree construction (483 cases)

### Adoption agency nested cloning (§13.2.6.4.5, "an end tag whose tag name is ...")

The adoption agency algorithm's nested-cloning cases: when a formatting
element's end tag must adopt a furthest block that itself contains formatting
elements, the algorithm clones the chain and re-parents it. The simple
no-furthestBlock and basic formatting-element cases pass; the nested cloning
(the Keep case's lastNode chaining, e.g. `<a>1<b>2</a>3</b>` wrapping the
trailing text in a cloned `b`) and the table-voodoo foster-parenting
interaction (e.g. `<table><a>1<p>2</a>3</p>`) do not. A spec-faithful rewrite
of the final Keep section was tried and regressed the total (it fixed
webkit02 case 15 but broke adoption01 cases 2–3, tests1 case 24, tests2 case
10, and tricky01 case 1), because the inner loop's lastNode/children handling
needs step-by-step verification against a consistent spec/test pair. Files:
adoption01.dat (13), and cases across tests1, tests2, tests19, tricky01,
webkit01, webkit02.

### Fragment parsing edge cases (§13.4)

The `#document-fragment` cases with foreign contexts (svg, math), table
contexts, and the html-context fragment. Files: tests_innerHTML_1.dat (52),
foreign-fragment.dat (14), and cases across template.dat and webkit02.dat.

### Template insertion mode (§13.2.6.4.11)

The template element's content fragment and insertion-mode stack edge cases.
File: template.dat (46).

### Plain-text and frameset interactions (§13.2.6.4.6, §13.2.6.4.18)

The plaintext element's interaction with the surrounding tree and the
frameset-in-body rules. Files: plain-text-unsafe.dat (26), tests7.dat (18),
and cases across tests1, tests6.

The plain-text-unsafe.dat cases (27) are a NUL-handling divergence: html5lib's
tree-construction expectations drop the NUL character token entirely (no text
node), while this parser is spec-correct and emits a U+FFFD (or keeps the NUL)
text node, per §13.2.5.5's "unexpected-null-character ... emit a U+FFFD
REPLACEMENT CHARACTER character token". The tokenizer matches html5lib (it
keeps the NUL byte and reports the error); the difference is in how the
tree-construction harness compares the resulting text node. Fixing this means
matching html5lib's tree-construction NUL behavior, which contradicts the
spec, so it is left as a documented divergence.

### CDATA in foreign content (§13.2.5.10, §13.2.5.69)

`<![CDATA[...]]>` inside SVG or MathML is a CDATA section whose content is
text, but this parser's tokenizer emits it as a bogus comment. The spec's
markup-declaration-open state switches to the CDATA section state only when
"the adjusted current node's parser namespace is not the HTML namespace" —
a tree-construction fact the tokenizer does not have, because this parser
tokenizes the whole input before building the tree (§13.2.6 runs them as two
passes). Fixing it needs the tokenizer and tree builder interleaved (or the
tree builder pushing the current foreign namespace into the tokenizer), which
is an architectural change. Files: tests21.dat (3 cases: 10, 15, 16) and a
few template.dat cases.

### DOCTYPE and misc edge cases (§13.2.6.4.1–§13.2.6.4.3)

The doctype01.dat cases (22) and the granular tail across tests1 (40),
tests3 (14), tests10 (11), tests15 (9), tests16 (9), tests18 (9), tests19
(18), tests21 (16), tests26 (16), tables01 (9), and the remaining files.

## Tokenizer (24 cases)

### NUL and control characters (§13.2.5.5, §13.2.5.81)

The NUL replacement in comments, script HTML comments, and the raw NUL
replacement cases. Files: domjs.test (7), test3.test (the `<? \u0000` and
DOCTYPE-with-NUL cases).

### Attribute and tag edge cases (§13.2.5.7–§13.2.5.9)

The `<a a =>` (equals-sign attribute) and the remaining attribute edge cases.
Files: test3.test (the `<a a =>` case and a few others).

### Numeric character reference edge cases (§13.2.5.38–§13.2.5.46)

The empty decimal numeric entity and the lookahead-region cases (U+0000,
U+0080, U+1FFFF, U+FDD1 in the lookahead region). Files: test4.test (5).

### Comment and XML-violation cases (§13.2.5.48–§13.2.5.52)

The comment dash cases and the XML-violation cases (double hyphen, non-XML
character, non-XML space). Files: test1.test (2), xmlViolation.test (3).

## Serializer (13 cases)

The ambiguous two-meta-charset injectmeta case and the intricate
context-dependent optional-tag omission cases (the "following another"
table-section start-tag omission and the tr/td/th end-tag-followed-by-start-tag
cases, which need multi-token lookahead and table-structure state). Files:
injectmeta.test (1), optionaltags.test (12).

## Encoding (15 cases)

The encoding sniffing cases the sniffer does not resolve (the meta-charset
and pragma edge cases in tests1.dat and tests2.dat). Files: tests1.dat (12),
tests2.dat (3).