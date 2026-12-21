#!/usr/bin/env bash
# Fails if an example creates a storage account or PostgreSQL server that
# the backup module does not protect. A data store without a vaulted copy
# is the gap ADR 0007 exists to close, and it is easy to add one and forget.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
fail=0

for main in "$root"/terraform/examples/*/main.tf; do
  ex="$(basename "$(dirname "$main")")"

  # Module names whose source is the storage or postgres module.
  stores=$(awk '
    /^module "/ { gsub(/"/, "", $2); name = $2 }
    /source *= *"\.\.\/\.\.\/modules\/(storage|postgres)"/ { print name }
  ' "$main")

  # Text of the backup module block, if there is one.
  backup=$(awk '
    /^module "/ { block = ""; cur = 1 }
    cur { block = block $0 "\n" }
    cur && /^}/ { if (block ~ /modules\/backup"/) printf "%s", block; cur = 0 }
  ' "$main")

  for s in $stores; do
    if ! grep -q "module\.${s}\.id" <<<"$backup"; then
      echo "examples/${ex}: module.${s} is not protected by the backup module"
      fail=1
    fi
  done
done

[ "$fail" -eq 0 ] && echo "every data store in the examples has a vaulted backup"
exit $fail
