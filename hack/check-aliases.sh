#!/usr/bin/env bash
# Checks that every policy alias used in terraform/modules/policy/definitions
# exists in Azure. Needs `az login`; read-only.
set -euo pipefail

dir="$(cd "$(dirname "$0")/.." && pwd)/terraform/modules/policy/definitions"
aliases=$(jq -r '.. | objects | select(has("field")) | .field' "$dir"/*.json | grep '/' | sort -u)

fail=0
for alias in $aliases; do
  ns="${alias%%/*}"
  if az provider show --namespace "$ns" --expand "resourceTypes/aliases" \
      --query "resourceTypes[].aliases[?name=='$alias'].name" -o tsv | grep -q .; then
    echo "ok       $alias"
  else
    echo "MISSING  $alias"
    fail=1
  fi
done
exit $fail
