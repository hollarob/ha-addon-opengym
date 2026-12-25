# Changelog

## 1.4.7.1

- No more "openGym is online" notification after every update, restart and nightly backup: the address is announced once, and again only if it changes. Tailscale steps that need you still show up, and clear themselves once done.

## 1.4.7

- openGym 1.4.7: https://github.com/DuarteSantos8/openGym/releases/tag/v1.4.7

## 1.4.6.1

- Tailscale 1.106.4 (security update), now from Tailscale's own static build instead of Alpine's older package.
- Tailscale now keeps itself up to date: at every start and once a day the add-on installs Tailscale's latest stable build (checked against its SHA-256) and restarts only Tailscale. The login and Funnel address stay.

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
