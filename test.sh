#!/bin/bash
# Checks the sync_list rewrite and name validation. Touches nothing outside stdin/stdout.
set -euo pipefail
cd "$(dirname "$0")"

got=$(printf '/A\n/B/sub\n# note\n!/A/tmp\n/C' | ./onedrive-folders rewrite --add D --add A --remove B)
want=$'/A\n# note\n!/A/tmp\n/C\n/D'
[[ $got == "$want" ]] || { printf 'rewrite mismatch:\n%s\n' "$got"; exit 1; }

for bad in '' .. 'a/b' '<b>*' $'a\nb'; do
  if ./onedrive-folders rewrite --add "$bad" </dev/null 2>/dev/null; then echo "accepted bad name: $bad"; exit 1; fi
done
echo ok
