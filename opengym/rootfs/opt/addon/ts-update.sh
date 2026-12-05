#!/bin/sh
# Keeps Tailscale current without a new add-on release: when Tailscale's latest stable static
# build is newer than the one in use, it is downloaded, checked against its published SHA-256 and
# installed into /data/tailscale-bin (first on PATH, kept across restarts and updates).
# Exit 0: a newer version was installed. Exit 1: nothing to do or not possible right now.
set -eu
DIR="${TS_BIN_DIR:-/data/tailscale-bin}"
log() { echo "[tailscale-update] $*"; }
newer() { # is $1 a higher version than $2?
  awk -v a="$1" -v b="$2" 'BEGIN { split(a, x, "."); split(b, y, ".");
    for (i = 1; i <= 3; i++) { if (x[i] + 0 > y[i] + 0) exit 0; if (x[i] + 0 < y[i] + 0) exit 1 }
    exit 1 }'
}

# A build in the image newer than the downloaded one (after an add-on update) wins.
if [ -x "$DIR/tailscale" ] && ! newer "$("$DIR/tailscale" version 2>/dev/null | head -n1)" \
     "$(/usr/local/bin/tailscale version | head -n1)"; then
  rm -f "$DIR/tailscale" "$DIR/tailscaled"
fi

case "$(uname -m)" in aarch64|arm64) a=arm64 ;; x86_64|amd64) a=amd64 ;; *) exit 1 ;; esac
current="$(tailscale version 2>/dev/null | head -n1)"
latest="$(curl -fsS -m 20 'https://pkgs.tailscale.com/stable/?mode=json' | jq -r '.TarballsVersion // empty')" \
  || { log "could not check for a new version"; exit 1; }
[ -n "$latest" ] || exit 1
newer "$latest" "${current:-0}" || exit 1

log "updating Tailscale $current -> $latest"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
url="https://pkgs.tailscale.com/stable/tailscale_${latest}_${a}.tgz"
curl -fsS -m 300 -o "$tmp/ts.tgz" "$url" && sum="$(curl -fsS -m 20 "$url.sha256")" \
  || { log "download failed; staying on $current"; exit 1; }
[ "$(sha256sum "$tmp/ts.tgz" | cut -d' ' -f1)" = "$sum" ] \
  || { log "checksum mismatch; staying on $current"; exit 1; }
tar xzf "$tmp/ts.tgz" -C "$tmp"
"$tmp"/tailscale_*/tailscale version >/dev/null 2>&1 \
  || { log "the new build does not run here; staying on $current"; exit 1; }
mkdir -p "$DIR"
for b in tailscale tailscaled; do
  cp "$tmp"/tailscale_*/"$b" "$DIR/$b.new" && chmod +x "$DIR/$b.new" && mv -f "$DIR/$b.new" "$DIR/$b"
done
log "installed Tailscale $latest"
