# Changelog

What changed for you in each release. Newest first; releases are named by date.

## 2026-12-20

- **A pull that needs a login fails at once:** the pull at a session start no longer waits for an SSH passphrase or git password nobody sees; it gives up within seconds and says what to do (`security unlock-keychain` in an SSH login on a Mac, `ssh-add` elsewhere). A host that does not answer is given up on after 15 seconds. claudebox shows the warning at the session start.

## 2026-12-10

- **No "Sync pull failed" with two sessions at once:** a session that starts while another one runs now gets the config of your other Macs too. The pull used to fail on what the running session had changed since its last sync; those changes are now committed first, as at the session end. If both Macs changed the same file, the session starts with your local copy, never with a half-merged one, and the sync at the session end asks you to resolve it. The sync commit no longer prints a line of its own.

- **Claude Code only:** `cdot` no longer syncs opencode's config. claudebox keeps it in a folder of its own, which cdot never synced, while cdot kept overwriting the opencode config on your Mac. To keep opencode's or Codex's config the same on every Mac, link it to your dotfiles. The copy an older `cdot` put in your sync repo, with its API keys, is removed with the next sync.

## 2026-12-08

- **One warning less:** `cdot` no longer calls claudebox's `sessions` link in your Claude folder stale. It points into the container, where it works.
- **Removed skills stay removed:** Claude Code's trash of skills you deleted (`skills/.trash`) is no longer synced. Copies already synced disappear from your Macs with the next sync; your own skills stay.

## 2026-12-04

- **Clearer help:** `cdot help` is grouped by purpose (sync, projects, memory, setup) and no longer clears the screen. A mistyped command gets one line instead of the whole help.
