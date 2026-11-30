#!/bin/sh
set -eu
opt() { jq -r "(.$1 // \"\") | tostring" /data/options.json; }
flag() { [ "$(opt "$1")" = true ] && echo 1 || echo 0; }
log() { echo "[opengym] $*"; }
# Line-by-line prefix for child output (busybox sed has no -u, and buffering hides logs).
prefix() { while IFS= read -r line; do echo "$1 $line"; done; }

mkdir -p /data/opengym /data/tailscale /run/tailscale
TS="tailscale --socket=/run/tailscale/tailscaled.sock"
pids=
trap 'kill $pids 2>/dev/null; exit 0' TERM INT

# ---------- Tailscale: its own tailnet machine, so Funnel publishes openGym and nothing else ----
HOSTNAME_TS="$(opt tailscale_hostname)"
AUTHKEY="$(opt tailscale_auth_key)"
tailscaled --tun=userspace-networking --statedir=/data/tailscale \
  --socket=/run/tailscale/tailscaled.sock 2>&1 | prefix '[tailscaled]' &
pids="$pids $!"
sleep 2
( $TS up --hostname="$HOSTNAME_TS" --accept-dns=false ${AUTHKEY:+--auth-key="$AUTHKEY"} 2>&1 \
    | prefix '[tailscale]' ) &

ts_state() { $TS status --json 2>/dev/null | jq -r '.BackendState // ""'; }
ts_name() { $TS status --json 2>/dev/null | jq -r '.Self.DNSName // ""' | sed 's/\.$//'; }

state=
i=0
while [ $i -lt 60 ]; do
  state="$(ts_state)"
  [ "$state" = Running ] && break
  if [ "$state" = NeedsLogin ] && [ $((i % 15)) -eq 0 ]; then
    url="$($TS status --json 2>/dev/null | jq -r '.AuthURL // ""')"
    [ -n "$url" ] && log "Tailscale needs a login. Open this link to add this add-on to your tailnet (it restarts by itself once connected): $url"
  fi
  i=$((i + 1)); sleep 1
done

TS_ORIGIN=
if [ "$state" = Running ] && [ -n "$(ts_name)" ]; then
  TS_ORIGIN="https://$(ts_name)"
  echo "$TS_ORIGIN" > /data/origin
  $TS serve reset >/dev/null 2>&1 || true
  if [ "$(opt funnel)" = true ]; then
    if out="$(timeout 30 $TS funnel --bg http://127.0.0.1:8088 2>&1)"; then
      echo "$out" | sed 's/^/[funnel] /'
      log "Funnel on: $TS_ORIGIN is reachable from the internet."
    else
      echo "$out" | sed 's/^/[funnel] /'
      log "Funnel could not start. Allow it for this machine in the Tailscale admin console" \
          "(HTTPS certificates on, 'funnel' node attribute in the access policy). Using tailnet-only Serve."
      $TS serve --bg http://127.0.0.1:8088 2>&1 | prefix '[serve]' || true
    fi
  else
    $TS serve --bg http://127.0.0.1:8088 2>&1 | prefix '[serve]' || true
    log "Funnel off: $TS_ORIGIN works inside your tailnet only."
  fi
else
  log "Tailscale is not connected yet (state: ${state:-unknown}). The sidebar works; the Funnel address does not."
fi

# ---------- openGym's settings ------------------------------------------------------------------
# One https origin (the tailnet name) for passkeys, cookies, OAuth and MCP. Reused from the last
# successful start if Tailscale is slow today, so the origin (and every passkey) never wanders.
ORIGIN="$TS_ORIGIN"
[ -n "$ORIGIN" ] || ORIGIN="$(cat /data/origin 2>/dev/null || true)"
[ -n "$ORIGIN" ] || ORIGIN="http://homeassistant.local:8123"
RP_ID="${ORIGIN#*://}"; RP_ID="${RP_ID%%[:/]*}"
export ORIGIN RP_ID
export DATA_DIR=/data/opengym
export PASSWORD_LOGIN="$(flag password_login)"
export FIRST_USER_ADMIN=1
export SESSION_DAYS="$(opt session_days)"
[ -z "$(opt default_lang)" ] || export DEFAULT_LANG="$(opt default_lang)"
[ "$(opt allow_signup_from_internet)" = true ] && export FUNNEL_BLOCK_SIGNUP=0 || export FUNNEL_BLOCK_SIGNUP=1
log "origin $ORIGIN"

# ---------- processes ---------------------------------------------------------------------------
if [ "$(opt mcp)" = true ]; then
  export MCP=on
  ( cd /opt/mcp/mcp && exec env OPENGYM_API_URL=http://127.0.0.1:3000 MCP_PORT=3100 \
      su node -s /bin/sh -c 'exec node src/http.js' ) & pids="$pids $!"
fi
( cd /app && exec node server.js ) & pids="$pids $!"
nginx -g 'daemon off;' & pids="$pids $!"
node /opt/addon/front.js & pids="$pids $!"

KEEP="$(opt monthly_backups_keep)"
n=0
# Polled: busybox's `wait -n` does not reliably return when a child dies.
while :; do
  for p in $pids; do kill -0 "$p" 2>/dev/null || break 2; done
  if [ $((n % 720)) -eq 0 ]; then /opt/addon/backup.sh "$KEEP" || log "monthly backup failed"; fi
  # Tailscale came up after openGym started on a fallback origin: restart onto the real one.
  if [ -z "$TS_ORIGIN" ] && [ $((n % 12)) -eq 6 ] && [ "$(ts_state)" = Running ]; then
    log "Tailscale is connected now; restarting to use its address."; break
  fi
  n=$((n + 1))
  sleep 5 & wait $!
done
kill $pids 2>/dev/null || true
exit 1
