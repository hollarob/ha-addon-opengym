# openGym (unofficial add-on)

[openGym](https://github.com/DuarteSantos8/openGym) is a self-hosted gym and body-weight
tracker. This add-on runs it on Home Assistant with two ways in:

| Way in | Address | Sign-in | For |
|---|---|---|---|
| **Sidebar / Open Web UI** | inside Home Assistant (ingress) | openGym password | looking at your dashboard from Home Assistant, at home or through Nabu Casa |
| **Its own Tailscale address** | `https://<name>.<tailnet>.ts.net` | passkey or password | the openGym phone app, a browser anywhere, Claude and other AI assistants (MCP) |

The Tailscale address belongs to a separate machine in your tailnet that only this add-on
runs. With Funnel on, that address (and nothing of Home Assistant) is reachable from the
internet. It does not use or change the Tailscale add-on you may already have.

## First start

The add-on keeps a Home Assistant **notification** up to date with what is left to do: the
Tailscale login link, the Funnel permission, and finally openGym's address and MCP address.
The address is announced once, not again after updates or restarts; the **Log** tab always shows it.
The steps below are the same, in full.

1. In the Tailscale admin console, once per tailnet:
   - **DNS** page: turn on **MagicDNS** and **HTTPS Certificates**.
   - **Access controls**: allow Funnel, for example
     ```json
     "nodeAttrs": [{ "target": ["autogroup:member"], "attr": ["funnel"] }]
     ```
     (Tailscale's policy editor also has a "Funnel" toggle that adds this.)
2. Optional: create an auth key (Settings → Keys) and paste it into **Tailscale auth key**.
   Without one, start the add-on and open the login link it prints in its **Log** tab.
3. Pick the **Tailscale machine name** (default `gym`) before anybody makes a passkey: passkeys
   are bound to the address and stop working if it changes.
4. Start the add-on, turn on **Show in sidebar** and **Watchdog**, then open **openGym** from the
   sidebar and create your profile with a password. The first profile becomes the admin.
5. The log shows the public address, for example `Funnel on: https://gym.tail1234.ts.net`.
   Open it in a browser or the phone app and sign in with the same profile. There you can add a
   passkey under Settings → Account.

New profiles can only be created in the sidebar, never through the public address, unless
**Allow new profiles from the internet** is on.

## AI assistants (MCP)

With **MCP server** on, openGym's tools are at `https://<name>.<tailnet>.ts.net/mcp`.

- **Claude (web, desktop, mobile):** Customize → Connectors → Add custom connector, paste the
  address, leave the OAuth fields empty, Connect, and approve in openGym. ChatGPT works the same.
  These need Funnel on, because the assistants call from their own servers.
- **Claude Code and other clients:** openGym → Settings → Integrations → API tokens → New token,
  then for example
  `claude mcp add --transport http opengym https://gym.tail1234.ts.net/mcp --header "Authorization: Bearer ogt_…"`.

Tokens only see the categories you tick and can be revoked one by one.

## Backups

- **Home Assistant backups** include openGym's data (it lives in the add-on's own folder), so
  your normal and Nabu Casa backups cover it. The add-on stops for a few seconds while a backup
  is taken, so the copy is consistent.
- **Monthly fallback:** on the first day of each month (or the first start in a new month) the
  add-on writes `/share/opengym/backups/opengym-YYYY-MM.tar.gz` and keeps the newest
  **Monthly fallback backups to keep** (default 2). It never touches Home Assistant's backups.
  To restore one, stop the add-on and unpack it into the add-on's data folder (`opengym/`).

## Updates

A nightly job in this add-on's repository follows openGym's releases: it moves to the new
version, builds and starts it, and only then publishes it. Turn on **Auto update** on the
add-on page and Home Assistant installs it by itself. Home Assistant builds the add-on on your
device, which takes a few minutes per update.

Tailscale updates itself, independent of openGym: at every start and once a day the add-on
checks Tailscale's latest stable release, installs it into its data folder after checking its
SHA-256, and restarts only Tailscale. The login and the Funnel address stay the same.

## Notes

- Behind Tailscale, openGym sees every visitor as the same local address, so its per-address
  sign-in throttle applies to everyone together. Use strong passwords.
- If Tailscale is not connected at start, openGym still opens in the sidebar on its last known
  address, and the add-on restarts itself once Tailscale connects (with Watchdog on).
- Exercise pictures and animations come from openGym's images and are licensed for use within
  openGym only.
