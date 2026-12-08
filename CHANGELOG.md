# Changelog

What changed for you in each release. Newest first; releases are named by date.

## Unreleased

- **One warning less:** `cdot` no longer calls claudebox's `sessions` link in your Claude folder stale. It points into the container, where it works.
- **Removed skills stay removed:** Claude Code's trash of skills you deleted (`skills/.trash`) is no longer synced. Copies already synced disappear from your Macs with the next sync; your own skills stay.

## 2026-12-04

- **Clearer help:** `cdot help` is grouped by purpose (sync, projects, memory, setup) and no longer clears the screen. A mistyped command gets one line instead of the whole help.
