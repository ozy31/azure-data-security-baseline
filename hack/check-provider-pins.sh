#!/usr/bin/env bash
# Fails if modules and examples pin different azurerm constraints.
# Dependabot bumps them as one group; a directory left on an older major
# would plan against a different schema from the rest and hide breakage.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

pins=$(grep -h -A2 'source *= *"hashicorp/azurerm"' "$root"/terraform/modules/*/versions.tf "$root"/terraform/examples/*/versions.tf \
  | sed -n 's/.*version *= *"\(.*\)".*/\1/p' | sort -u)

count=$(printf '%s\n' "$pins" | grep -c . || true)
if [ "$count" -ne 1 ]; then
  echo "azurerm constraints differ across directories:"
  grep -H -A2 'source *= *"hashicorp/azurerm"' "$root"/terraform/*/*/versions.tf | grep version
  exit 1
fi

files=$(ls "$root"/terraform/modules/*/versions.tf "$root"/terraform/examples/*/versions.tf | wc -l | tr -d ' ')
echo "all $files directories pin azurerm $pins"
