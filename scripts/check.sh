#!/usr/bin/env bash
# The single gate for this repository: build, test, table drift.
# Must pass locally before every push and in CI.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== swift build =="
swift build

echo "== swift test =="
python3 scripts/run-bounded.py "${TEST_TIMEOUT:-600}" swift test

echo "== performance (quick mode: the scaling test) =="
python3 scripts/run-bounded.py 300 swift test --filter Performance

echo "== generated tables =="
python3 scripts/gen-tables.py --check

echo "check.sh: all green"