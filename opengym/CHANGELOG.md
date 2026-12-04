# Changelog

## 1.4.6.1

- New option **More services on Funnel** (`extra_funnels`): publish other web apps, such as another add-on, on the same Tailscale address at port 8443 or 10000.

## 1.4.6

- openGym 1.4.6: https://github.com/DuarteSantos8/openGym/releases/tag/v1.4.6

## 1.4.5.2

- A Home Assistant notification shows openGym's address, the MCP address, and the Tailscale steps still to do.
- Funnel is retried every five minutes until the tailnet allows it, no restart needed.

## 1.4.5.1

- Quieter log: no nginx access lines.
- Clearer Tailscale login message.

## 1.4.5

- openGym 1.4.5: https://github.com/DuarteSantos8/openGym/releases/tag/v1.4.5
- First release: sidebar (ingress), own Tailscale machine with Funnel, MCP over HTTPS, monthly fallback backups.
