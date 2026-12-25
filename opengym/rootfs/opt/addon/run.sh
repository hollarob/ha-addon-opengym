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
trap 'kill $pids 2>/dev/null; pkill -x tailscaled 2>/dev/null; exit 0' TERM INT

# ---------- Tailscale: its own tailnet machine, so Funnel publishes openGym and nothing else ----
HOSTNAME_TS="$(opt tailscale_hostname)"
AUTHKEY="$(opt tailscale_auth_key)"
# Tailscale updates itself (ts-update.sh): at every start and once a day, into /data/tailscale-bin.
export PATH="/data/tailscale-bin:$PATH"
timeout 360 /opt/addon/ts-update.sh || true
# Watched by the main loop, not in $pids: it is restarted after an update or if it stops.
start_tailscaled() {
  tailscaled --tun=userspace-networking --statedir=/data/tailscale \
    --socket=/run/tailscale/tailscaled.sock 2>&1 | prefix '[tailscaled]' &
}
start_tailscaled
log "Tailscale $(tailscale version | head -n1)"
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

# ---------- Home Assistant notification: what to do in Tailscale, then the address once --------
# One notification (same id), replaced as the state changes. Needs homeassistant_api in config.
ha_notification() { # create|dismiss, JSON on stdin
  curl -fsS -m 10 -X POST -H "Authorization: Bearer $SUPERVISOR_TOKEN" \
    -H "Content-Type: application/json" -d @- \
    "http://supervisor/core/api/services/persistent_notification/$1" >/dev/null 2>&1
}
notify() {
  [ -n "${SUPERVISOR_TOKEN:-}" ] || return 0
  jq -n --arg t "$1" --arg m "$2" '{notification_id: "opengym_addon", title: $t, message: $m}' \
    | ha_notification create \
    || { log "could not post the Home Assistant notification"; return 1; }
}
# The address is news only once: restarts, updates and nightly backups on an address already
# announced post nothing, and clear a setup step that is done by now.
announce() { # title, message
  if [ "$(cat /data/announced 2>/dev/null)" = "$TS_ORIGIN" ]; then
    [ -z "${SUPERVISOR_TOKEN:-}" ] || echo '{"notification_id": "opengym_addon"}' \
      | ha_notification dismiss || log "could not clear the Home Assistant notification"
  elif notify "$1" "$2"; then
    echo "$TS_ORIGIN" > /data/announced
  fi
}
# Installs from before /data/announced existed were already told their address.
[ -f /data/announced ] || cat /data/origin > /data/announced 2>/dev/null || true
notify_login() {
  notify "openGym: connect it to Tailscale" "openGym runs, and you can use it from the sidebar. For its own public address (phone app, passkeys, Claude via MCP), this add-on joins your Tailscale network as the machine **$HOSTNAME_TS**:

1. Open **[this login link]($1)** and approve the machine.
2. The add-on restarts by itself within a minute and then shows its address here, or clears this message if you already know it.

Prefer not to click? Put a Tailscale auth key into the add-on's configuration instead."
}
notify_funnel_setup() {
  notify "openGym: allow Tailscale Funnel" "openGym is in your tailnet at **$TS_ORIGIN**, but Tailscale does not let it onto the internet yet. In the [Tailscale admin console](https://login.tailscale.com/admin):

1. **DNS** page: turn on **MagicDNS** and **HTTPS Certificates**.
2. **Access controls**: allow Funnel (the policy editor's Funnel toggle, or add \`\"nodeAttrs\": [{\"target\": [\"autogroup:member\"], \"attr\": [\"funnel\"]}]\`).
3. **Machines** → **$HOSTNAME_TS** → ⋯ → **Disable key expiry**, so it never drops off.

The add-on checks again every few minutes and replaces or clears this notification when Funnel is on."
}
notify_online() {
  announce "openGym is online" "**Address:** $TS_ORIGIN (open it in a browser or the openGym phone app; add a passkey there under Settings → Account)
**MCP for AI assistants:** $TS_ORIGIN/mcp

- **Claude** (web, desktop, mobile): Settings → Connectors → Add custom connector, paste the MCP address, leave OAuth empty, Connect, approve in openGym.
- **Claude Code and others:** openGym → Settings → Integrations → API tokens, then \`claude mcp add --transport http opengym $TS_ORIGIN/mcp --header \"Authorization: Bearer ogt_…\"\`

Tip: in the [Tailscale admin console](https://login.tailscale.com/admin/machines), disable key expiry for **$HOSTNAME_TS**. New profiles can only be created in the Home Assistant sidebar."
}
notify_tailnet_only() {
  announce "openGym is in your tailnet" "**Address:** $TS_ORIGIN (only on devices with Tailscale; Funnel is off in the add-on's configuration).
**MCP:** $TS_ORIGIN/mcp (Claude Code and other clients on your tailnet; Claude's web connector needs Funnel)."
}

# Funnel publishes openGym on the internet; without the tailnet's permission it falls back to
# tailnet-only Serve, and try_funnel is retried every few minutes until it is allowed.
FUNNEL_OK=0
try_funnel() {
  if out="$(timeout 20 $TS funnel --bg http://127.0.0.1:8088 2>&1)"; then
    echo "$out" | prefix '[funnel]'
    FUNNEL_OK=1; log "Funnel on: $TS_ORIGIN is reachable from the internet."; notify_online
  else
    echo "$out" | prefix '[funnel]'
    $TS serve --bg http://127.0.0.1:8088 >/dev/null 2>&1 || true
    return 1
  fi
}

TS_ORIGIN=
if [ "$state" = Running ] && [ -n "$(ts_name)" ]; then
  TS_ORIGIN="https://$(ts_name)"
  echo "$TS_ORIGIN" > /data/origin
  $TS serve reset >/dev/null 2>&1 || true
  if [ "$(opt funnel)" = true ]; then
    if ! try_funnel; then
      log "Funnel is not allowed for this machine yet. See the Home Assistant notification for the Tailscale steps."
      notify_funnel_setup || true
    fi
  else
    $TS serve --bg http://127.0.0.1:8088 2>&1 | prefix '[serve]' || true
    log "Funnel off: $TS_ORIGIN works inside your tailnet only."
    notify_tailnet_only
  fi
else
  log "Tailscale is not connected yet (state: ${state:-unknown}). The sidebar works; the Funnel address does not."
  [ -z "${url:-}" ] || notify_login "$url" || true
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
  if ! pgrep -x tailscaled >/dev/null; then log "tailscaled stopped; starting it again"; start_tailscaled; fi
  # Once a day: a newer Tailscale is installed and tailscaled restarted on it (its login and the
  # Funnel/Serve settings live in /data/tailscale, so the address is back within seconds).
  if [ $((n % 17280)) -eq 8640 ] && timeout 360 /opt/addon/ts-update.sh; then
    pkill -x tailscaled || true; sleep 2; start_tailscaled
    log "Tailscale $(tailscale version | head -n1)"
  fi
  # Tailscale came up after openGym started on a fallback origin: restart onto the real one.
  if [ -z "$TS_ORIGIN" ] && [ $((n % 12)) -eq 6 ] && [ "$(ts_state)" = Running ]; then
    log "Tailscale is connected now; restarting to use its address."; break
  fi
  # Funnel was not allowed at start: try again every five minutes.
  if [ -n "$TS_ORIGIN" ] && [ "$(opt funnel)" = true ] && [ "$FUNNEL_OK" = 0 ] && [ $((n % 60)) -eq 30 ]; then
    try_funnel >/dev/null 2>&1 || true
  fi
  n=$((n + 1))
  sleep 5 & wait $!
done
kill $pids 2>/dev/null || true
pkill -x tailscaled 2>/dev/null || true
exit 1
