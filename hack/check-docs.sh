#!/usr/bin/env bash
# Keeps the README honest: the policy count and the module list must match
# what is actually in terraform/.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
readme="$root/README.md"
fail=0

count=$(find "$root/terraform/modules/policy/definitions" -name '*.json' | wc -l | tr -d ' ')
grep -q "${count} custom policy definitions" "$readme" \
  || { echo "README policy count is wrong: there are ${count} definitions"; fail=1; }

for d in "$root"/terraform/modules/*/; do
  m="$(basename "$d")"
  grep -qE "^ +${m}/" "$readme" || { echo "README does not list module: ${m}"; fail=1; }
done

[ "$fail" -eq 0 ] && echo "README matches the code"
exit $fail
