#!/bin/sh
# Monthly fallback copy of openGym's data, next to (not instead of) Home Assistant's backups.
# Writes /share/opengym/backups/opengym-YYYY-MM.tar.gz once per month and keeps the newest $1.
# Never touches /backup, so Home Assistant and Nabu Casa backups are left alone.
set -eu
keep=${1:-2}
[ "$keep" -gt 0 ] || exit 0
dir=/share/opengym/backups
src=${DATA_DIR:-/data/opengym}
[ -d "$src" ] || exit 0
mkdir -p "$dir"
f="$dir/opengym-$(date +%Y-%m).tar.gz"
[ -e "$f" ] && exit 0
tar czf "$f.tmp" -C "$(dirname "$src")" "$(basename "$src")"
mv "$f.tmp" "$f"
echo "[backup] wrote $f"
ls -1 "$dir"/opengym-*.tar.gz | sort -r | tail -n +"$((keep + 1))" | while read -r old; do
  rm -f "$old" && echo "[backup] removed $old"
done
