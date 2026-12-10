# Changelog

What changed for you in each release. Newest first; releases are named by date.

## Unreleased

- **Claude Code only:** `cdot` no longer syncs opencode's config. claudebox keeps it in a folder of its own, which cdot never synced, while cdot kept overwriting the opencode config on your Mac. To keep opencode's or Codex's config the same on every Mac, link it to your dotfiles. The copy an older `cdot` put in your sync repo, with its API keys, is removed with the next sync.

## 2026-12-08

- **One warning less:** `cdot` no longer calls claudebox's `sessions` link in your Claude folder stale. It points into the container, where it works.
- **Removed skills stay removed:** Claude Code's trash of skills you deleted (`skills/.trash`) is no longer synced. Copies already synced disappear from your Macs with the next sync; your own skills stay.

## 2026-12-04

- **Clearer help:** `cdot help` is grouped by purpose (sync, projects, memory, setup) and no longer clears the screen. A mistyped command gets one line instead of the whole help.
