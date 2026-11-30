# openGym add-on for Home Assistant (unofficial)

Runs [openGym](https://github.com/DuarteSantos8/openGym), the self-hosted gym and body-weight
tracker, as a Home Assistant add-on:

- **In the sidebar.** "Open Web UI" and the sidebar entry show openGym inside Home Assistant,
  at home and through Nabu Casa.
- **On its own Tailscale Funnel address.** The add-on runs its own small Tailscale machine, so
  only openGym, not Home Assistant, is published at `https://<name>.<tailnet>.ts.net`. That gives
  passkeys, the openGym phone app, and openGym's MCP server for Claude, ChatGPT and other AI
  assistants (OAuth connector or scoped tokens).
- **Backed up.** Its data is in every Home Assistant backup, plus a monthly fallback archive in
  `/share/opengym/backups` (newest 2 kept by default).
- **Kept current.** A nightly workflow follows openGym's releases, tests them and publishes the
  update; turn on Auto update in Home Assistant.

## Install

[![Add repository](https://my.home-assistant.io/badges/supervisor_add_addon_repository.svg)](https://my.home-assistant.io/redirect/supervisor_add_addon_repository/?repository_url=https%3A%2F%2Fgithub.com%2Fhollarob%2Fha-addon-opengym)

Or: Settings → Add-ons → Add-on Store → ⋮ → Repositories → add
`https://github.com/hollarob/ha-addon-opengym`, then install **openGym** and follow its
Documentation tab ([opengym/DOCS.md](opengym/DOCS.md)).

## How it is built

`opengym/Dockerfile` combines the images openGym publishes (`opengym-api`, `opengym-web`,
`opengym-mcp`) with Tailscale from Alpine. Inside, a small Node proxy
(`opengym/rootfs/opt/addon/front.js`) serves the two front doors in front of openGym's own
nginx: the ingress door adapts framing and the session cookie for the sidebar, and the Funnel
door refuses profile sign-ups from the internet. This repository contains no openGym code and
no exercise media.

Thanks to [syky27/hassio-opengym](https://github.com/syky27/hassio-opengym), whose ingress
packaging and release workflow this builds on.

## License

AGPL-3.0, the same as openGym. Not affiliated with the openGym project.
