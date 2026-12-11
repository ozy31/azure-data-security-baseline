#!/usr/bin/env bash
# Fails if a module or example is missing from the CI matrix or the Makefile.
# A new module that CI never validates or tests is a silent gap.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
ci="$root/.github/workflows/ci.yml"
mk="$root/Makefile"

fail=0
for d in "$root"/terraform/modules/* "$root"/terraform/examples/*; do
  [ -d "$d" ] || continue
  rel="${d#"$root"/}"
  grep -qE "^ +- ${rel}\$" "$ci" || { echo "missing from CI matrix: $rel"; fail=1; }
  grep -qE "(^| )${rel}( |\$)" "$mk" || { echo "missing from Makefile DIRS: $rel"; fail=1; }
done

[ "$fail" -eq 0 ] && echo "every module and example is covered"
exit $fail
