#!/usr/bin/env bats

CDOT_SH="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/cdot.sh"

setup() {
  export HOME="$BATS_TMPDIR/home"
  mkdir -p "$HOME/.config/claudedot"
  export CDOT_CLAUDE_DIR="$BATS_TMPDIR/claude"
  mkdir -p "$CDOT_CLAUDE_DIR"
  # shellcheck source=/dev/null
  source "$CDOT_SH"
}

# ---------------------------------------------------------------------------
# cdot version
# ---------------------------------------------------------------------------

@test "cdot version: output starts with 'cdot '" {
  run cdot version
  [ "$status" -eq 0 ]
  [[ "$output" == "cdot "* ]]
}

@test "cdot help: one page in sections, no screen clearing; unknown command gets one line" {
  clear() { echo CLEARED; }
  local a
  for a in help -h --help; do
    run cdot $a
    [ "$status" -eq 0 ]
    [[ "$output" == "cdot — "*"Sync"*"Projects"*"Memory"*"Setup and checks"* ]]
    [[ "$output" == *"Works with: cbox, flux"*"Docs: https://github.com/bpeterme/claudedot" ]]
    [[ "$output" != *CLEARED* ]]
  done
  run cdot nonsense
  [ "$status" -eq 1 ]
  [ "$output" = "✘ Unknown command: nonsense  (see cdot help)" ]
}

# A manual install links ~/.local/bin/cdot to a clone: the version comes from
# the clone, not from the folder of the link.
@test "cdot via a symlink: reports the version of the real file" {
  local bin="$BATS_TMPDIR/symlink-bin"
  mkdir -p "$bin"
  ln -sf "$CDOT_SH" "$bin/cdot"
  ln -sf "cdot" "$bin/cdot-relative"
  local show='source "$1"; echo "$_CDOT_VERSION"'
  run bash -c "$show" _ "$CDOT_SH"
  [ "$status" -eq 0 ]
  local expected="$output"
  run bash -c "$show" _ "$bin/cdot"
  [ "$status" -eq 0 ]
  [ "$output" = "$expected" ]
  run bash -c "$show" _ "$bin/cdot-relative"
  [ "$status" -eq 0 ]
  [ "$output" = "$expected" ]
}

# ---------------------------------------------------------------------------
# _cdot_project_dir
# ---------------------------------------------------------------------------

@test "_cdot_project_dir: prefixes name with -Workspace-" {
  run _cdot_project_dir "myproject"
  [ "$status" -eq 0 ]
  [ "$output" = "-Workspace-myproject" ]
}

@test "_cdot_project_dir: preserves hyphens in name" {
  run _cdot_project_dir "my-cool-project"
  [ "$status" -eq 0 ]
  [ "$output" = "-Workspace-my-cool-project" ]
}

# ---------------------------------------------------------------------------
# _cdot_history_branch
# ---------------------------------------------------------------------------

@test "_cdot_history_branch: returns history/<name>/<user>@<host>" {
  run _cdot_history_branch "myproject"
  [ "$status" -eq 0 ]
  [ "$output" = "history/myproject/${USER}@$(hostname -s)" ]
}

# ---------------------------------------------------------------------------
# _cdot_is_opted_in
# ---------------------------------------------------------------------------

@test "_cdot_is_opted_in: returns true when project is in list" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/opted-in-true"
  rm -rf "$CDOT_CLAUDE_DIR" && mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  git -C "$CDOT_CLAUDE_DIR" config user.email "t@t.com"
  git -C "$CDOT_CLAUDE_DIR" config user.name "T"
  git -C "$CDOT_CLAUDE_DIR" commit --allow-empty -m "test" 2>/dev/null
  local branch
  branch=$(_cdot_history_branch "bravo")
  git -C "$CDOT_CLAUDE_DIR" update-ref "refs/remotes/origin/$branch" \
    "$(git -C "$CDOT_CLAUDE_DIR" rev-parse HEAD)"
  run _cdot_is_opted_in "bravo"
  [ "$status" -eq 0 ]
}

@test "_cdot_is_opted_in: returns false when project is not in list" {
  CDOT_SYNC_PROJECTS="alpha charlie"
  run _cdot_is_opted_in "bravo"
  [ "$status" -ne 0 ]
}

@test "_cdot_is_opted_in: returns false when list is empty" {
  CDOT_SYNC_PROJECTS=""
  run _cdot_is_opted_in "bravo"
  [ "$status" -ne 0 ]
}

@test "_cdot_is_opted_in: does not match partial word" {
  CDOT_SYNC_PROJECTS="foobar"
  run _cdot_is_opted_in "foo"
  [ "$status" -ne 0 ]
}

@test "_cdot_is_opted_in: matches sole entry in list" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/opted-in-sole"
  rm -rf "$CDOT_CLAUDE_DIR" && mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  git -C "$CDOT_CLAUDE_DIR" config user.email "t@t.com"
  git -C "$CDOT_CLAUDE_DIR" config user.name "T"
  git -C "$CDOT_CLAUDE_DIR" commit --allow-empty -m "test" 2>/dev/null
  local branch
  branch=$(_cdot_history_branch "only")
  git -C "$CDOT_CLAUDE_DIR" update-ref "refs/remotes/origin/$branch" \
    "$(git -C "$CDOT_CLAUDE_DIR" rev-parse HEAD)"
  run _cdot_is_opted_in "only"
  [ "$status" -eq 0 ]
}

# ---------------------------------------------------------------------------
# _cdot_write_gitignore
# ---------------------------------------------------------------------------

@test "_cdot_write_gitignore: creates gitignore when absent" {
  local dir="$BATS_TMPDIR/gitignore-new"
  mkdir -p "$dir"
  _cdot_write_gitignore "$dir"
  [ -f "$dir/.gitignore" ]
}

@test "_cdot_write_gitignore: gitignore contains wildcard deny-all" {
  local dir="$BATS_TMPDIR/gitignore-content"
  mkdir -p "$dir"
  _cdot_write_gitignore "$dir"
  run grep -q "^\*$" "$dir/.gitignore"
  [ "$status" -eq 0 ]
}

@test "_cdot_write_gitignore: gitignore allows settings.json" {
  local dir="$BATS_TMPDIR/gitignore-allowlist"
  mkdir -p "$dir"
  _cdot_write_gitignore "$dir"
  run grep -q "^!settings.json" "$dir/.gitignore"
  [ "$status" -eq 0 ]
}

@test "_cdot_write_gitignore: allows only the memory folders under projects/" {
  local dir="$BATS_TMPDIR/gitignore-no-projects"
  rm -rf "$dir"; mkdir -p "$dir"
  _cdot_write_gitignore "$dir"
  run grep '^!projects/' "$dir/.gitignore"
  [ "$output" = $'!projects/\n!projects/*/\n!projects/*/memory/\n!projects/*/memory/**' ]
}

@test "_cdot_write_gitignore: skips write when already correct" {
  local dir="$BATS_TMPDIR/gitignore-skip"
  mkdir -p "$dir"
  printf '*\n!settings.json\n!skills/\n!skills/**\nsentinel\n' > "$dir/.gitignore"
  _cdot_write_gitignore "$dir"
  run grep "sentinel" "$dir/.gitignore"
  [ "$status" -eq 0 ]
}

@test "_cdot_write_gitignore: overwrites the old format that synced all of projects/" {
  local dir="$BATS_TMPDIR/gitignore-migrate"
  mkdir -p "$dir"
  printf '*\n!projects/\n!projects/**\n' > "$dir/.gitignore"
  _cdot_write_gitignore "$dir"
  run grep -qx '!projects/\*\*' "$dir/.gitignore"
  [ "$status" -ne 0 ]
  grep -qx '!skills/' "$dir/.gitignore"
}

# ---------------------------------------------------------------------------
# _cdot_exclude_symlinks
# ---------------------------------------------------------------------------

@test "_cdot_exclude_symlinks: no-op when .git does not exist" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/excl-no-git"
  mkdir -p "$CDOT_CLAUDE_DIR"
  run _cdot_exclude_symlinks
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "_cdot_exclude_symlinks: adds symlink path to .git/info/exclude" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/excl-add"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  local target="$BATS_TMPDIR/real-settings.json"
  echo '{}' > "$target"
  ln -sf "$target" "$CDOT_CLAUDE_DIR/settings.json"
  _cdot_exclude_symlinks
  run grep -Fx "settings.json" "$CDOT_CLAUDE_DIR/.git/info/exclude"
  [ "$status" -eq 0 ]
}

@test "_cdot_exclude_symlinks: does not duplicate entry in exclude" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/excl-dedup"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  local target="$BATS_TMPDIR/real-settings-dedup.json"
  echo '{}' > "$target"
  ln -sf "$target" "$CDOT_CLAUDE_DIR/settings.json"
  _cdot_exclude_symlinks
  _cdot_exclude_symlinks
  run bash -c "grep -Fc 'settings.json' '$CDOT_CLAUDE_DIR/.git/info/exclude'"
  [ "$output" -eq 1 ]
}

@test "_cdot_exclude_symlinks: untracks a previously tracked symlink" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/excl-untrack"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  git -C "$CDOT_CLAUDE_DIR" config user.email "test@test.com"
  git -C "$CDOT_CLAUDE_DIR" config user.name "Test"
  local target="$BATS_TMPDIR/real-settings-untrack.json"
  echo '{}' > "$target"
  ln -sf "$target" "$CDOT_CLAUDE_DIR/settings.json"
  git -C "$CDOT_CLAUDE_DIR" add -f settings.json
  _cdot_exclude_symlinks
  run git -C "$CDOT_CLAUDE_DIR" ls-files "settings.json"
  [ -z "$output" ]
}

@test "_cdot_exclude_symlinks: warns about broken symlinks" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/excl-broken"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  ln -sf "/nonexistent/path/settings.json" "$CDOT_CLAUDE_DIR/settings.json"
  run _cdot_exclude_symlinks
  [[ "$output" == *"Broken symlink"* ]]
}

@test "_cdot_exclude_symlinks: a claudebox container link is excluded without a warning" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/excl-container"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  ln -sf "/home/claude/.local/state/claude-sessions" "$CDOT_CLAUDE_DIR/sessions"
  HOME="$BATS_TMPDIR/mac-home" run _cdot_exclude_symlinks
  [ -z "$output" ]
  grep -qxF sessions "$CDOT_CLAUDE_DIR/.git/info/exclude"
  # Inside a container such a link is its own: a broken one is still reported.
  ln -sfn "/home/claude/.no-such-cdot-test-target" "$CDOT_CLAUDE_DIR/sessions"
  HOME=/home/claude run _cdot_exclude_symlinks
  [[ "$output" == *"Stale local symlink"*"sessions"* ]]
}

@test "_cdot_exclude_symlinks: no output for valid symlinks" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/excl-valid"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  local target="$BATS_TMPDIR/real-settings-valid.json"
  echo '{}' > "$target"
  ln -sf "$target" "$CDOT_CLAUDE_DIR/settings.json"
  run _cdot_exclude_symlinks
  [ -z "$output" ]
}

# ---------------------------------------------------------------------------
# _cdot_unlink
# ---------------------------------------------------------------------------

@test "_cdot_unlink: reports not initialized when .git absent" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/unlink-no-git"
  mkdir -p "$CDOT_CLAUDE_DIR"
  run _cdot_unlink --force
  [ "$status" -eq 0 ]
  [[ "$output" == *"not initialized"* ]]
}

@test "_cdot_unlink --force: removes .git directory" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/unlink-git"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  _cdot_unlink --force
  [ ! -d "$CDOT_CLAUDE_DIR/.git" ]
}

@test "_cdot_unlink --force: removes .gitignore" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/unlink-gitignore"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  echo "*" > "$CDOT_CLAUDE_DIR/.gitignore"
  _cdot_unlink --force
  [ ! -f "$CDOT_CLAUDE_DIR/.gitignore" ]
}


@test "_cdot_unlink: aborts without removing .git when user declines" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/unlink-abort"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  printf "n\n" | _cdot_unlink >/dev/null 2>&1 || true
  [ -d "$CDOT_CLAUDE_DIR/.git" ]
}

# ---------------------------------------------------------------------------
# _cdot_config
# ---------------------------------------------------------------------------

@test "_cdot_config: prompts for URL when no remote configured" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/config-no-remote"
  mkdir -p "$CDOT_CLAUDE_DIR"
  out=$(printf '\n' | _cdot_config 2>&1) || true
  [[ "$out" == *"Enter remote URL"* ]]
}

@test "_cdot_config: aborts when empty URL entered" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/config-empty-url"
  mkdir -p "$CDOT_CLAUDE_DIR"
  out=$(printf '\n' | _cdot_config 2>&1) || true
  [[ "$out" == *"Aborted"* ]]
}

@test "_cdot_config: shows remote when already configured" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/config-has-remote"
  rm -rf "$CDOT_CLAUDE_DIR" && mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  git -C "$CDOT_CLAUDE_DIR" remote add origin "https://example.com/repo.git"
  out=$(printf 'n\n' | _cdot_config 2>&1) || true
  [[ "$out" == *"https://example.com/repo.git"* ]]
}

@test "_cdot_config: keeps remote when user declines unlink" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/config-keep-remote"
  rm -rf "$CDOT_CLAUDE_DIR" && mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  git -C "$CDOT_CLAUDE_DIR" remote add origin "https://example.com/repo.git"
  printf "n\n" | _cdot_config >/dev/null 2>&1 || true
  run git -C "$CDOT_CLAUDE_DIR" remote get-url origin
  [ "$status" -eq 0 ]
  [[ "$output" == "https://example.com/repo.git" ]]
}

@test "_cdot_config: unlinks when user confirms" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/config-unlink"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  git -C "$CDOT_CLAUDE_DIR" remote add origin "https://example.com/repo.git"
  printf "y\n" | bash -c "source '$BATS_TEST_DIRNAME/../cdot.sh' 2>/dev/null; CDOT_CLAUDE_DIR='$CDOT_CLAUDE_DIR' _cdot_config" >/dev/null 2>&1 || true
  [ ! -d "$CDOT_CLAUDE_DIR/.git" ]
}

# ---------------------------------------------------------------------------
# _cdot_add guard conditions
# ---------------------------------------------------------------------------

@test "_cdot_add: reports not initialized when .git absent" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/add-no-git"
  mkdir -p "$CDOT_CLAUDE_DIR"
  run _cdot_add "myproject"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not initialized"* ]]
}

@test "_cdot_add: reports already opted in when project is in list" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/add-opted-in"
  local fake_remote="$BATS_TMPDIR/add-opted-in-remote.git"
  rm -rf "$CDOT_CLAUDE_DIR" "$fake_remote"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git init --bare "$fake_remote" 2>/dev/null
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  git -C "$CDOT_CLAUDE_DIR" config user.email "t@t.com"
  git -C "$CDOT_CLAUDE_DIR" config user.name "T"
  git -C "$CDOT_CLAUDE_DIR" remote add origin "$fake_remote"
  git -C "$CDOT_CLAUDE_DIR" commit --allow-empty -m "test" 2>/dev/null
  local branch head
  branch=$(_cdot_history_branch "myproject")
  head=$(git -C "$CDOT_CLAUDE_DIR" rev-parse HEAD)
  git -C "$CDOT_CLAUDE_DIR" push origin "$head:refs/heads/$branch" 2>/dev/null
  run _cdot_add "myproject"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already opted into"* ]]
}

@test "_cdot_add: reports failure and suggests reconfigure when remote is wrong" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/add-push-fail"
  rm -rf "$CDOT_CLAUDE_DIR"
  mkdir -p "$CDOT_CLAUDE_DIR/projects/-Workspace-myproject"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  git -C "$CDOT_CLAUDE_DIR" config user.email "test@test.com"
  git -C "$CDOT_CLAUDE_DIR" config user.name "Test"
  git -C "$CDOT_CLAUDE_DIR" remote add origin "/tmp/nonexistent-cdot-remote-$$"
  run _cdot_add "myproject"
  [ "$status" -ne 0 ]
  [[ "$output" == *"Failed to opt"* ]]
  [[ "$output" == *"reconfigure"* ]]
}

# ---------------------------------------------------------------------------
# _cdot_remove guard conditions
# ---------------------------------------------------------------------------

@test "_cdot_remove: reports not initialized when .git absent" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/remove-no-git"
  mkdir -p "$CDOT_CLAUDE_DIR"
  run _cdot_remove "myproject"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not initialized"* ]]
}

@test "_cdot_remove: reports not opted in when project not in list" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/remove-not-opted"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  CDOT_SYNC_PROJECTS=""
  run _cdot_remove "myproject"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not opted into history sync"* ]]
}

# ---------------------------------------------------------------------------
# _cdot_compact guard conditions
# ---------------------------------------------------------------------------

@test "_cdot_compact: reports not initialized when .git absent" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/compact-no-git"
  mkdir -p "$CDOT_CLAUDE_DIR"
  run _cdot_compact "myproject"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not initialized"* ]]
}

@test "_cdot_compact: reports not opted in when project not in list" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/compact-not-opted"
  mkdir -p "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" init 2>/dev/null
  CDOT_SYNC_PROJECTS=""
  run _cdot_compact "myproject"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not opted into history sync"* ]]
}

# ---------------------------------------------------------------------------
# _cdot_list_opted_in_names
# ---------------------------------------------------------------------------

_setup_history_repo() {
  local dir="$1"
  mkdir -p "$dir"
  git -C "$dir" init 2>/dev/null
  git -C "$dir" config user.email "t@t.com"
  git -C "$dir" config user.name "T"
  git -C "$dir" commit --allow-empty -m "test" 2>/dev/null
}

@test "_cdot_list_opted_in_names: returns empty when .git absent" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/opted-no-git"
  mkdir -p "$CDOT_CLAUDE_DIR"
  run _cdot_list_opted_in_names
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "_cdot_list_opted_in_names: returns project opted in on this machine" {
  local dir="$BATS_TMPDIR/opted-in"
  _setup_history_repo "$dir"
  CDOT_CLAUDE_DIR="$dir"
  local machine branch
  machine=$(_cdot_machine_id)
  branch="history/alpha/$machine"
  git -C "$dir" update-ref "refs/remotes/origin/$branch" \
    "$(git -C "$dir" rev-parse HEAD)"
  run _cdot_list_opted_in_names
  [ "$status" -eq 0 ]
  [ "$output" = "alpha" ]
}

@test "_cdot_list_opted_in_names: excludes projects from other machines" {
  local dir="$BATS_TMPDIR/opted-other"
  _setup_history_repo "$dir"
  CDOT_CLAUDE_DIR="$dir"
  git -C "$dir" update-ref "refs/remotes/origin/history/beta/other@host" \
    "$(git -C "$dir" rev-parse HEAD)"
  run _cdot_list_opted_in_names
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

# ---------------------------------------------------------------------------
# _cdot_list_all_project_names
# ---------------------------------------------------------------------------

@test "_cdot_list_all_project_names: returns empty when .git absent" {
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/all-no-git"
  mkdir -p "$CDOT_CLAUDE_DIR"
  run _cdot_list_all_project_names
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "_cdot_list_all_project_names: returns all unique project names" {
  local dir="$BATS_TMPDIR/all-projects"
  _setup_history_repo "$dir"
  CDOT_CLAUDE_DIR="$dir"
  local sha
  sha="$(git -C "$dir" rev-parse HEAD)"
  git -C "$dir" update-ref "refs/remotes/origin/history/alpha/user@host1" "$sha"
  git -C "$dir" update-ref "refs/remotes/origin/history/alpha/user@host2" "$sha"
  git -C "$dir" update-ref "refs/remotes/origin/history/beta/user@host1" "$sha"
  run _cdot_list_all_project_names
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'alpha\nbeta')" ]
}

# ---------------------------------------------------------------------------
# API version
# ---------------------------------------------------------------------------

@test "cdot _api-version: returns 2" {
  run cdot _api-version
  [ "$status" -eq 0 ]
  [ "$output" = "2" ]
}

# ---------------------------------------------------------------------------
# opencode config: no longer synced
# ---------------------------------------------------------------------------

@test "_cdot_write_gitignore: opencode.json is not in the allowlist" {
  local dir="$BATS_TMPDIR/gi-oc"
  rm -rf "$dir"; mkdir -p "$dir"
  _cdot_write_gitignore "$dir"
  [ -z "$(grep opencode "$dir/.gitignore")" ]
}

_oc_repo() {
  OC_DIR="$BATS_TMPDIR/oc-gone-$1"
  rm -rf "$OC_DIR"; mkdir -p "$OC_DIR"
  git -C "$OC_DIR" init -q
  git -C "$OC_DIR" config user.email "t@t.com"
  git -C "$OC_DIR" config user.name "T"
  printf '%s\n' '*' '!.gitignore' '!settings.json' '' \
    '# opencode config (synced alongside Claude config)' '!opencode.json' > "$OC_DIR/.gitignore"
  echo '{"provider":{"x":{"apiKey":"k"}}}' > "$OC_DIR/opencode.json"
  echo '{}' > "$OC_DIR/settings.json"
  git -C "$OC_DIR" add -A && git -C "$OC_DIR" commit -qm "old sync"
  CDOT_CLAUDE_DIR="$OC_DIR"
}

# Two machines' sync folders on one remote: PULL_DIR (this one) and
# PULL_OTHER, which already pushed a change to rules/b.md.
_pull_repos() {
  local root="$BATS_TMPDIR/pull-$1" d
  rm -rf "$root"; mkdir -p "$root"
  git init -q --bare -b main "$root/remote.git"
  for d in this other; do
    git clone -q "$root/remote.git" "$root/$d" 2>/dev/null
    git -C "$root/$d" config user.email "t@t.com"
    git -C "$root/$d" config user.name "T"
    git -C "$root/$d" checkout -q -b main 2>/dev/null || true
  done
  PULL_DIR="$root/this" PULL_OTHER="$root/other"
  mkdir -p "$PULL_DIR/rules"
  printf '*\n!.gitignore\n!settings.json\n!rules/\n!rules/**\n' > "$PULL_DIR/.gitignore"
  echo '{"a":1}' > "$PULL_DIR/settings.json"
  echo one > "$PULL_DIR/rules/b.md"
  CDOT_CLAUDE_DIR="$PULL_DIR" _cdot_heal "$PULL_DIR"   # an allowlist as this cdot writes it
  git -C "$PULL_DIR" add -A && git -C "$PULL_DIR" commit -qm init && git -C "$PULL_DIR" push -q -u origin main
  git -C "$PULL_OTHER" pull -q origin main && git -C "$PULL_OTHER" branch -q -u origin/main
  echo two > "$PULL_OTHER/rules/b.md"
  git -C "$PULL_OTHER" commit -qam other && git -C "$PULL_OTHER" push -q
  CDOT_CLAUDE_DIR="$PULL_DIR"
}

@test "_cdot_pull: changes another session made since its last sync are committed, then pulled onto" {
  _pull_repos dirty
  echo '{"a":2}' > "$PULL_DIR/settings.json"   # a running session changed it
  run _cdot_pull
  [ "$status" -eq 0 ]
  [[ "$output" != *"Sync pull failed"* ]]
  [ "$(cat "$PULL_DIR/rules/b.md")" = "two" ]          # the other machine's change arrived
  [ "$(cat "$PULL_DIR/settings.json")" = '{"a":2}' ]   # this one's stayed
  [ -z "$(git -C "$PULL_DIR" status --porcelain)" ]
  [[ "$(git -C "$PULL_DIR" log -1 --format=%s)" == "sync — "* ]]
  # Pull only: the commit goes out with the session end's push.
  [ "$(git -C "$PULL_DIR" rev-list --count origin/main..HEAD)" = "1" ]
}

@test "_cdot_pull: nothing changed locally: no commit of its own" {
  _pull_repos clean
  run _cdot_pull
  [ "$status" -eq 0 ]
  [ "$(git -C "$PULL_DIR" rev-parse HEAD)" = "$(git -C "$PULL_DIR" rev-parse origin/main)" ]
}

@test "_cdot_pull: a conflict leaves the local config as it was, without conflict markers" {
  _pull_repos conflict
  echo three > "$PULL_DIR/rules/b.md"
  run _cdot_pull
  [ "$status" -eq 1 ]
  [[ "$output" == *"Sync pull failed — continuing with local state"* ]]
  [ "$(cat "$PULL_DIR/rules/b.md")" = "three" ]
  ! _cdot_rebase_open "$PULL_DIR"
  [ -z "$(git -C "$PULL_DIR" status --porcelain)" ]
}

@test "_cdot_pull: a remote that needs a login fails at once with a hint, never waits for a prompt" {
  _pull_repos login
  # The remote over ssh, through an ssh that only accepts BatchMode (what
  # cdot adds) and then refuses the key, as with a locked passphrase.
  local fake="$BATS_TMPDIR/pull-login/ssh"
  printf '#!/bin/bash\n[[ " $* " == *" BatchMode=yes "* ]] || { echo "asked for a passphrase" >&2; exit 9; }\necho "git@example.com: Permission denied (publickey)." >&2\nexit 255\n' > "$fake"
  chmod +x "$fake"
  git -C "$PULL_DIR" remote set-url origin "git@example.com:me/claude.git"
  git -C "$PULL_DIR" config core.sshCommand "$fake"
  SSH_CONNECTION="" run _cdot_pull
  [ "$status" -eq 1 ]
  [[ "$output" == *"Sync pull failed — continuing with local state"* ]]
  [[ "$output" == *"Permission denied (publickey)"* ]]
  [[ "$output" != *"asked for a passphrase"* ]]
  [[ "$output" == *"run ssh-add"* ]]
}

@test "_cdot_login_hint: an SSH login on a Mac is told to unlock the keychain" {
  uname() { echo Darwin; }
  SSH_CONNECTION="1.2.3.4 5 6.7.8.9 22" run _cdot_login_hint "git@gitlab.com: Permission denied (publickey)."
  [[ "$output" == *"security unlock-keychain"* ]]
  run _cdot_login_hint "CONFLICT (content): Merge conflict in rules/b.md"
  [ -z "$output" ]
}

@test "_cdot_pull: a rebase left open by an earlier sync is not touched" {
  _pull_repos open
  mkdir -p "$PULL_DIR/.git/rebase-merge"
  echo '{"a":2}' > "$PULL_DIR/settings.json"
  run _cdot_pull
  [ "$status" -eq 1 ]
  [[ "$output" == *"Rebase in progress"* ]]
  [ -n "$(git -C "$PULL_DIR" status --porcelain)" ]   # nothing committed
}

@test "_cdot_push: an older sync's opencode.json leaves the sync folder and the allowlist" {
  _oc_repo a
  echo '{"mcp":{}}' > "$OC_DIR/opencode.json.rejected"
  git() { [[ "${*}" == *"push"* ]] && return 0; command git "$@"; }
  run _cdot_push
  [ "$status" -eq 0 ]
  [[ "$output" != *opencode* ]]
  [ ! -e "$OC_DIR/opencode.json" ]
  [ ! -e "$OC_DIR/opencode.json.rejected" ]
  [ -z "$(grep opencode "$OC_DIR/.gitignore")" ]
  grep -qx '!settings.json' "$OC_DIR/.gitignore"
  [ -z "$(command git -C "$OC_DIR" ls-files opencode.json)" ]
  [ -n "$(command git -C "$OC_DIR" ls-files settings.json)" ]
}

@test "_cdot_push: a locally changed opencode.json still leaves the sync folder" {
  _oc_repo b
  echo '{"changed":true}' > "$OC_DIR/opencode.json"
  git() { [[ "${*}" == *"push"* ]] && return 0; command git "$@"; }
  run _cdot_push
  [ "$status" -eq 0 ]
  [ ! -e "$OC_DIR/opencode.json" ]
  [ -z "$(command git -C "$OC_DIR" ls-files opencode.json)" ]
}

@test "cdot _pull-opencode and friends: an older cbox's calls succeed silently" {
  local c
  for c in _pull-opencode _push-opencode _pull-history-opencode _push-history-opencode; do
    run cdot "$c" myproject
    [ "$status" -eq 0 ]
    [ -z "$output" ]
  done
}

@test "_cdot_write_gitignore: excludes the plugin sync cache but keeps plugin config" {
  local dir="$BATS_TMPDIR/plugins-gi"
  rm -rf "$dir"; mkdir -p "$dir/plugins/synced/abc"
  git -C "$dir" init -q
  touch "$dir/plugins/synced/abc/.marketplaces.json" "$dir/plugins/known_marketplaces.json"
  _cdot_write_gitignore "$dir"
  run git -C "$dir" check-ignore -q plugins/synced/abc/.marketplaces.json
  [ "$status" -eq 0 ]
  run git -C "$dir" check-ignore -q plugins/known_marketplaces.json
  [ "$status" -ne 0 ]
}

@test "_cdot_push: untracks an already-committed plugin sync cache and keeps it on disk" {
  local dir="$BATS_TMPDIR/plugins-heal" remote="$BATS_TMPDIR/plugins-heal-remote.git"
  rm -rf "$dir" "$remote"
  git init -q --bare "$remote"
  mkdir -p "$dir/plugins/synced/abc"
  git -C "$dir" init -q -b main 2>/dev/null || { git -C "$dir" init -q && git -C "$dir" branch -M main; }
  git -C "$dir" config user.email "t@t.com"
  git -C "$dir" config user.name "T"
  printf '*\n!.gitignore\n!plugins/\n!plugins/**\n' > "$dir/.gitignore"
  echo '{}' > "$dir/plugins/synced/abc/.marketplaces.json"
  echo '{}' > "$dir/plugins/known_marketplaces.json"
  git -C "$dir" add -A && git -C "$dir" commit -q -m init
  git -C "$dir" remote add origin "$remote"
  git -C "$dir" push -q -u origin main
  CDOT_CLAUDE_DIR="$dir" CDOT_OPENCODE_CONFIG="/dev/null/nonexistent" _cdot_push
  [ -z "$(git -C "$dir" ls-files plugins/synced)" ]
  [ -f "$dir/plugins/synced/abc/.marketplaces.json" ]
  [ -n "$(git -C "$dir" ls-files plugins/known_marketplaces.json)" ]
  grep -qx "plugins/synced/" "$dir/.gitignore"
}

@test "_cdot_write_gitignore: excludes the per-machine plugin state" {
  local dir="$BATS_TMPDIR/plugins-store-gi"
  rm -rf "$dir"; mkdir -p "$dir/plugins/store"
  git -C "$dir" init -q
  touch "$dir/plugins/store/cc-plugin-x_builtin-abc.json"
  _cdot_write_gitignore "$dir"
  run git -C "$dir" check-ignore -q plugins/store/cc-plugin-x_builtin-abc.json
  [ "$status" -eq 0 ]
}

@test "_cdot_push: an older repo stops syncing committed plugin state and keeps it on disk" {
  local dir="$BATS_TMPDIR/plugins-store-heal" remote="$BATS_TMPDIR/plugins-store-heal-remote.git"
  rm -rf "$dir" "$remote"
  git init -q --bare "$remote"
  mkdir -p "$dir/plugins/store"
  git -C "$dir" init -q -b main 2>/dev/null || { git -C "$dir" init -q && git -C "$dir" branch -M main; }
  git -C "$dir" config user.email "t@t.com"
  git -C "$dir" config user.name "T"
  # As cdot wrote it before plugins/store/ was excluded.
  printf '*\n!.gitignore\n!skills/\n!plugins/\n!plugins/**\nplugins/synced/\n' > "$dir/.gitignore"
  echo '{"a":1}' > "$dir/plugins/store/cc-plugin-x_builtin-abc.json"
  echo '{}' > "$dir/plugins/known_marketplaces.json"
  git -C "$dir" add -A && git -C "$dir" commit -q -m init
  git -C "$dir" remote add origin "$remote"
  git -C "$dir" push -q -u origin main
  echo '{"a":2}' > "$dir/plugins/store/cc-plugin-x_builtin-abc.json"
  CDOT_CLAUDE_DIR="$dir" CDOT_OPENCODE_CONFIG="/dev/null/nonexistent" _cdot_push
  [ -z "$(git -C "$dir" ls-files plugins/store)" ]
  [ "$(cat "$dir/plugins/store/cc-plugin-x_builtin-abc.json")" = '{"a":2}' ]
  [ -n "$(git -C "$dir" ls-files plugins/known_marketplaces.json)" ]
  grep -qx "plugins/store/" "$dir/.gitignore"
  # The push removed it from the remote too, so other machines stop syncing it.
  [ -z "$(git -C "$remote" ls-tree -r --name-only main plugins/store)" ]
}

@test "_cdot_push: a repo made by an older cdot starts syncing skills, but not the claude.ai skill cache" {
  local dir="$BATS_TMPDIR/skills-heal" remote="$BATS_TMPDIR/skills-heal-remote.git"
  rm -rf "$dir" "$remote"
  git init -q --bare "$remote"
  mkdir -p "$dir/skills/team" "$dir/skills/synced/acct/pdf" "$dir/rules"
  git -C "$dir" init -q -b main 2>/dev/null || { git -C "$dir" init -q && git -C "$dir" branch -M main; }
  git -C "$dir" config user.email "t@t.com"
  git -C "$dir" config user.name "T"
  # As older cdot versions wrote it: no skills, rules, agents, output-styles.
  printf '*\n!.gitignore\n!settings.json\n!plugins/\n!plugins/**\nplugins/synced/\n' > "$dir/.gitignore"
  echo '{}' > "$dir/settings.json"
  git -C "$dir" add -A && git -C "$dir" commit -q -m init
  git -C "$dir" remote add origin "$remote"
  git -C "$dir" push -q -u origin main
  echo "# team" > "$dir/skills/team/SKILL.md"
  echo "# pdf" > "$dir/skills/synced/acct/pdf/SKILL.md"
  echo "rule" > "$dir/rules/a.md"
  CDOT_CLAUDE_DIR="$dir" CDOT_OPENCODE_CONFIG="/dev/null/nonexistent" _cdot_push
  [ -n "$(git -C "$dir" ls-files skills/team/SKILL.md)" ]
  [ -n "$(git -C "$dir" ls-files rules/a.md)" ]
  [ -z "$(git -C "$dir" ls-files skills/synced)" ]
  [ "$(grep -cx 'plugins/synced/' "$dir/.gitignore")" -eq 1 ]
  # A second run adds nothing more.
  before=$(cat "$dir/.gitignore")
  CDOT_CLAUDE_DIR="$dir" CDOT_OPENCODE_CONFIG="/dev/null/nonexistent" _cdot_push
  [ "$(cat "$dir/.gitignore")" = "$before" ]
}

@test "_cdot_push: untracks an already-committed claude.ai skill cache and skill trash, keeps them on disk" {
  local dir="$BATS_TMPDIR/skills-untrack" remote="$BATS_TMPDIR/skills-untrack-remote.git"
  rm -rf "$dir" "$remote"
  git init -q --bare "$remote"
  mkdir -p "$dir/skills/synced/acct/pdf" "$dir/skills/.trash/123-x/theme" "$dir/skills/team"
  git -C "$dir" init -q -b main 2>/dev/null || { git -C "$dir" init -q && git -C "$dir" branch -M main; }
  git -C "$dir" config user.email "t@t.com"
  git -C "$dir" config user.name "T"
  printf '*\n!.gitignore\n!skills/\n!skills/**\n' > "$dir/.gitignore"
  echo "# pdf" > "$dir/skills/synced/acct/pdf/SKILL.md"
  echo "# theme" > "$dir/skills/.trash/123-x/theme/SKILL.md"
  echo "# team" > "$dir/skills/team/SKILL.md"
  git -C "$dir" add -A && git -C "$dir" commit -q -m init
  git -C "$dir" remote add origin "$remote"
  git -C "$dir" push -q -u origin main
  CDOT_CLAUDE_DIR="$dir" CDOT_OPENCODE_CONFIG="/dev/null/nonexistent" _cdot_push
  [ -z "$(git -C "$dir" ls-files skills/synced skills/.trash)" ]
  [ -f "$dir/skills/synced/acct/pdf/SKILL.md" ] && [ -f "$dir/skills/.trash/123-x/theme/SKILL.md" ]
  [ -n "$(git -C "$dir" ls-files skills/team/SKILL.md)" ]
  # The push removed the trash from the remote too, so other machines stop syncing it.
  [ -z "$(git -C "$remote" ls-tree -r --name-only main skills/.trash)" ]
}

@test "_cdot_write_gitignore: syncs own skills, not the claude.ai skill cache or the skill trash" {
  local dir="$BATS_TMPDIR/skills-gi"
  rm -rf "$dir"; mkdir -p "$dir/skills/synced/acct" "$dir/skills/team" "$dir/skills/.trash/1-x/theme"
  git -C "$dir" init -q
  touch "$dir/skills/synced/acct/manifest.json" "$dir/skills/team/SKILL.md" "$dir/skills/.trash/1-x/theme/SKILL.md"
  _cdot_write_gitignore "$dir"
  run git -C "$dir" check-ignore -q skills/synced/acct/manifest.json
  [ "$status" -eq 0 ]
  run git -C "$dir" check-ignore -q skills/.trash/1-x/theme/SKILL.md
  [ "$status" -eq 0 ]
  run git -C "$dir" check-ignore -q skills/team/SKILL.md
  [ "$status" -ne 0 ]
}

# ---------------------------------------------------------------------------
# zsh completion (completions/_cdot)
# ---------------------------------------------------------------------------

# Runs the completion for `cdot <word> <TAB>` in a clean zsh, with cdot.env in
# $XDG_CONFIG_HOME pointing CDOT_CLAUDE_DIR at a repo with two history
# branches. Prints the candidates, then which variables leaked into the shell.
_complete_cdot() {
  local t="$BATS_TMPDIR/comp" comp
  comp="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/completions/_cdot"
  rm -rf "$t"; mkdir -p "$t/xdg/claudedot"
  git init -q "$t/claude"
  git -C "$t/claude" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
  git -C "$t/claude" update-ref refs/remotes/origin/history/projA/me@host HEAD
  git -C "$t/claude" update-ref refs/remotes/origin/history/projB/other@box HEAD
  printf 'CDOT_CLAUDE_DIR=%s\nLEAKME=1\n' "$t/claude" > "$t/xdg/claudedot/cdot.env"
  # A `cdot` executable on PATH, as Homebrew installs it, with this cdot.sh.
  mkdir -p "$t/bin"
  printf '#!/usr/bin/env bash\nexec bash %q "$@"\n' "$CDOT_SH" > "$t/bin/cdot"
  chmod +x "$t/bin/cdot"
  env -u CDOT_CLAUDE_DIR PATH="$t/bin:$PATH" XDG_CONFIG_HOME="$t/xdg" zsh -f -c '
    compadd() { [[ $1 == -a ]] && print -l -- "${(@P)2}" || print -l -- "$@"; }
    source "$1" >/dev/null 2>&1
    words=(cdot "$2"); CURRENT=3; _cdot
    print "leaked: LEAKME=${LEAKME-unset} CDOT_CLAUDE_DIR=${CDOT_CLAUDE_DIR-unset}"' _ "$comp" "$1"
}

@test "zsh completion: lists projects from CDOT_CLAUDE_DIR in \$XDG_CONFIG_HOME's cdot.env" {
  command -v zsh >/dev/null || skip "zsh not installed"
  run _complete_cdot delete
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "projA" ]
  [ "${lines[1]}" = "projB" ]
}

@test "zsh completion: nothing from cdot.env leaks into the interactive shell" {
  command -v zsh >/dev/null || skip "zsh not installed"
  run _complete_cdot delete
  [[ "$output" == *"leaked: LEAKME=unset CDOT_CLAUDE_DIR=unset"* ]]
}

@test "_cdot_complete: offers every command the dispatcher handles" {
  run _cdot_complete
  local cmd
  for cmd in $(awk '/^cdot\(\) \{/{f=1} f && /^    [a-z|-]+\)/{s=$1; gsub(/\)/,"",s); gsub(/\|/," ",s); print s} f && /^}/{exit}' "$CDOT_SH"); do
    [[ "$cmd" == cbox || "$cmd" == flux || "$cmd" == --help || "$cmd" == -h ]] && continue
    [[ $'\n'"$output"$'\n' == *$'\n'"$cmd"$'\n'* ]] || { echo "missing: $cmd"; false; }
  done
}

@test "_cdot_complete: read offers other machines, then their projects" {
  _cdot_machine_id() { echo "me@here"; }
  git init -q "$CDOT_CLAUDE_DIR"
  git -C "$CDOT_CLAUDE_DIR" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
  local b
  for b in projA/me@here projA/you@there projB/you@there projC/them@far; do
    git -C "$CDOT_CLAUDE_DIR" update-ref "refs/remotes/origin/history/$b" HEAD
  done
  [ "$(_cdot_complete read | tr '\n' ' ')" = "them@far you@there " ]
  [ "$(_cdot_complete read you@there | tr '\n' ' ')" = "projA projB " ]
  [ -z "$(_cdot_complete read you@there projA)" ]
  [ "$(_cdot_complete remove)" = "projA" ]
  rm -rf "$CDOT_CLAUDE_DIR/.git"
}

@test "_cdot_complete: prune offers its options, nothing where a value is due" {
  [ "$(_cdot_complete prune | tr '\n' ' ')" = "--older-than --over --all --force " ]
  [ -z "$(_cdot_complete prune --older-than)" ]
  [ "$(_cdot_complete prune --older-than 30d | head -1)" = "--older-than" ]
}

@test "bash completion (sourced cdot.sh): several words, inherited newline IFS" {
  run bash -c 'source "$1" >/dev/null 2>&1
    COMP_WORDS=(cdot prune --a); COMP_CWORD=2; _cdot_bash_complete; printf "%s\n" "${COMPREPLY[@]}"' _ "$CDOT_SH"
  [ "$status" -eq 0 ]
  [ "$output" = "--all" ]
}

@test "sourced in an interactive shell: no config or internals leak, cdot still works" {
  local sh xdg="$BATS_TMPDIR/src-xdg"
  mkdir -p "$xdg/claudedot"
  printf 'LEAKME=1\n' > "$xdg/claudedot/cdot.env"
  for sh in bash zsh; do
    command -v "$sh" >/dev/null || continue
    run env -u CDOT_CLAUDE_DIR XDG_CONFIG_HOME="$xdg" "$sh" -i -c 'source "$1" 2>/dev/null
      echo "LEAKME=${LEAKME-unset} DIR=${CDOT_CLAUDE_DIR-unset}"
      typeset -f _cdot_push >/dev/null 2>&1 && echo "internals leaked"
      cdot version' _ "$CDOT_SH"
    [[ "$output" == *"LEAKME=unset DIR=unset"* ]] || { echo "$sh: $output"; false; }
    [[ "$output" != *"internals leaked"* ]] || { echo "$sh: $output"; false; }
    [[ "$output" == *"cdot "* ]] || { echo "$sh: $output"; false; }
  done
}

# ---------------------------------------------------------------------------
# memory — projects/<dir>/memory/ on main, shared by all machines
# ---------------------------------------------------------------------------

# A sync dir ("machine") at $BATS_TMPDIR/mem/$1 on the bare remote
# $BATS_TMPDIR/mem/remote.git; the first call creates and seeds the remote.
_mem_machine() {
  local root="$BATS_TMPDIR/mem" dir="$BATS_TMPDIR/mem/$1"
  mkdir -p "$root"
  if [[ ! -d "$root/remote.git" ]]; then
    git init -q --bare "$root/remote.git"
    git -C "$root/remote.git" symbolic-ref HEAD refs/heads/main
  fi
  if git -C "$root/remote.git" rev-parse -q --verify refs/heads/main >/dev/null; then
    git clone -q "$root/remote.git" "$dir"
  else
    mkdir -p "$dir"
    git -C "$dir" init -q -b main
    git -C "$dir" remote add origin "$root/remote.git"
  fi
  git -C "$dir" config user.email "t@t.com"
  git -C "$dir" config user.name "T"
  _cdot_write_gitignore "$dir"
  if ! git -C "$dir" rev-parse -q --verify HEAD >/dev/null; then
    git -C "$dir" add -A && git -C "$dir" commit -q -m init
    git -C "$dir" push -q -u origin main
  fi
}

_mem_note() {  # machine project file text
  mkdir -p "$BATS_TMPDIR/mem/$1/projects/-Workspace-$2/memory"
  printf '%s\n' "$4" >> "$BATS_TMPDIR/mem/$1/projects/-Workspace-$2/memory/$3"
}

_mem_sync() {  # machine [push|pull]
  CDOT_CLAUDE_DIR="$BATS_TMPDIR/mem/$1" CDOT_OPENCODE_CONFIG="/dev/null/nonexistent" \
    "_cdot_${2:-push}" >/dev/null 2>&1
}

@test "memory: synced on main, conversations and session folders are not" {
  rm -rf "$BATS_TMPDIR/mem"
  _mem_machine a
  local dir="$BATS_TMPDIR/mem/a"
  _mem_note a proj MEMORY.md "- [Rule](rule.md) — x"
  mkdir -p "$dir/projects/-Workspace-proj/abc-session/subagents"
  echo '{}' > "$dir/projects/-Workspace-proj/abc.jsonl"
  echo '{}' > "$dir/projects/-Workspace-proj/abc-session/subagents/x.jsonl"
  _mem_sync a
  run git -C "$BATS_TMPDIR/mem/remote.git" ls-tree -r --name-only main
  [[ "$output" == *"projects/-Workspace-proj/memory/MEMORY.md"* ]]
  [[ "$output" == *".gitattributes"* ]]
  [[ "$output" != *".jsonl"* ]]
}

@test "memory: an older sync repo gets the memory lines on its next push" {
  rm -rf "$BATS_TMPDIR/mem"
  _mem_machine a
  local dir="$BATS_TMPDIR/mem/a"
  printf '*\n!.gitignore\n!skills/\n!skills/**\n' > "$dir/.gitignore"
  rm -f "$dir/.gitattributes"
  _mem_note a proj note.md "x"
  _mem_sync a
  grep -qx '!projects/\*/memory/\*\*' "$dir/.gitignore"
  grep -qx 'projects/\*/memory/\*\* merge=union' "$dir/.gitattributes"
  [ -n "$(git -C "$dir" ls-files projects/-Workspace-proj/memory/note.md)" ]
}

@test "memory: notes written on another machine arrive on the next pull" {
  rm -rf "$BATS_TMPDIR/mem"
  _mem_machine a; _mem_machine b
  _mem_note b proj handoff.md "build X next session"
  _mem_sync b
  _mem_sync a pull
  grep -q "build X next session" "$BATS_TMPDIR/mem/a/projects/-Workspace-proj/memory/handoff.md"
}

@test "memory: two machines adding to MEMORY.md at once keep both lines" {
  rm -rf "$BATS_TMPDIR/mem"
  _mem_machine a
  _mem_note a proj MEMORY.md "- [Base](base.md) — base"
  _mem_sync a
  _mem_machine b
  _mem_note a proj MEMORY.md "- [From A](a.md) — a"
  _mem_note b proj MEMORY.md "- [From B](b.md) — b"
  _mem_sync a
  _mem_sync b
  local idx="$BATS_TMPDIR/mem/b/projects/-Workspace-proj/memory/MEMORY.md"
  grep -q "From A" "$idx"
  grep -q "From B" "$idx"
  [ ! -d "$BATS_TMPDIR/mem/b/.git/rebase-merge" ]
}

@test "memory: a file changed on two machines keeps both versions and is reported" {
  rm -rf "$BATS_TMPDIR/mem"
  _mem_machine a
  _mem_note a proj fact.md "---"
  _mem_sync a
  _mem_machine b
  _mem_note a proj fact.md "name: fact-a"
  _mem_note b proj fact.md "name: fact-b"
  _mem_sync a
  run env CDOT_CLAUDE_DIR="$BATS_TMPDIR/mem/b" CDOT_OPENCODE_CONFIG=/dev/null/x \
    bash -c "source '$CDOT_SH'; _cdot_push"
  [[ "$output" == *"both versions kept"* ]]
  [[ "$output" == *"projects/-Workspace-proj/memory/fact.md"* ]]
}

@test "memory wipe: deletes a project's memory here and, at the next pull, everywhere" {
  rm -rf "$BATS_TMPDIR/mem"
  _mem_machine a; _mem_machine b
  _mem_note a proj note.md "x"
  _mem_note a other keep.md "y"
  _mem_sync a
  _mem_sync b pull
  [ -f "$BATS_TMPDIR/mem/b/projects/-Workspace-proj/memory/note.md" ]
  run bash -c "export CDOT_CLAUDE_DIR='$BATS_TMPDIR/mem/a' CDOT_OPENCODE_CONFIG=/dev/null/x
    source '$CDOT_SH'; echo y | _cdot_memory wipe proj"
  [ "$status" -eq 0 ]
  [[ "$output" == *"2 files"* || "$output" == *"1 files"* ]]
  [ ! -f "$BATS_TMPDIR/mem/a/projects/-Workspace-proj/memory/note.md" ]
  _mem_sync b pull
  [ ! -f "$BATS_TMPDIR/mem/b/projects/-Workspace-proj/memory/note.md" ]
  [ -f "$BATS_TMPDIR/mem/b/projects/-Workspace-other/memory/keep.md" ]
}

@test "memory wipe: anything but y keeps the memory" {
  rm -rf "$BATS_TMPDIR/mem"
  _mem_machine a
  _mem_note a proj note.md "x"
  run bash -c "export CDOT_CLAUDE_DIR='$BATS_TMPDIR/mem/a'
    source '$CDOT_SH'; echo n | _cdot_memory wipe proj"
  [[ "$output" == *"Aborted."* ]]
  [ -f "$BATS_TMPDIR/mem/a/projects/-Workspace-proj/memory/note.md" ]
}

@test "memory: per-project warning names the project over the limit" {
  local dir="$BATS_TMPDIR/memsize"
  rm -rf "$dir"; mkdir -p "$dir/projects/-Workspace-big/memory" "$dir/projects/-Workspace-small/memory"
  head -c 3000 /dev/zero | tr '\0' x > "$dir/projects/-Workspace-big/memory/a.md"
  echo x > "$dir/projects/-Workspace-small/memory/a.md"
  CDOT_CLAUDE_DIR="$dir" CDOT_MEMORY_WARN_KB=2 run _cdot_memory_size_check
  [[ "$output" == *"big: 3 KB, 1 files"* ]]
  [[ "$output" != *"small"* ]]
  [[ "$output" != *"All project memory"* ]]   # 4 KB total, limit 2 projects × 2 KB
}

@test "memory: combined warning when all projects together pass projects × limit" {
  local dir="$BATS_TMPDIR/memsize"
  rm -rf "$dir"
  for p in a b; do
    mkdir -p "$dir/projects/-Workspace-$p/memory"
    head -c 2500 /dev/zero | tr '\0' x > "$dir/projects/-Workspace-$p/memory/n.md"
  done
  CDOT_CLAUDE_DIR="$dir" CDOT_MEMORY_WARN_KB=2 run _cdot_memory_size_check
  [[ "$output" == *"All project memory together is 6 KB (threshold: 4 KB)"* ]]
  CDOT_CLAUDE_DIR="$dir" CDOT_MEMORY_WARN_KB=2 CDOT_MEMORY_TOTAL_WARN_KB=10 run _cdot_memory_size_check
  [[ "$output" != *"All project memory"* ]]
}

@test "memory: history branches leave memory out, both ways" {
  rm -rf "$BATS_TMPDIR/mem"
  _mem_machine a
  local dir="$BATS_TMPDIR/mem/a" branch
  branch=$(_cdot_history_branch proj)
  _mem_note a proj note.md "old"
  echo '{}' > "$dir/projects/-Workspace-proj/s.jsonl"
  # opt in: the branch exists on the remote
  git -C "$dir" push -q origin "HEAD:refs/heads/$branch"
  git -C "$dir" fetch -q origin "refs/heads/$branch:refs/remotes/origin/$branch"
  CDOT_CLAUDE_DIR="$dir" _cdot_push_history proj >/dev/null
  run git -C "$dir" ls-tree -r --name-only "refs/remotes/origin/$branch"
  [[ "$output" == *"s.jsonl"* ]]
  [[ "$output" != *"memory/note.md"* ]]
  # a branch that still carries an old memory copy must not overwrite notes
  local tree commit
  git -C "$dir" update-ref -d "refs/remotes/origin/$branch"
  printf 'old copy\n' > "$BATS_TMPDIR/oldnote"
  tree=$(cd "$dir" && blob=$(git hash-object -w "$BATS_TMPDIR/oldnote") \
    && printf '100644 blob %s\tprojects/-Workspace-proj/memory/note.md\n' "$blob" \
    | GIT_INDEX_FILE="$BATS_TMPDIR/idx" git update-index --index-info \
    && GIT_INDEX_FILE="$BATS_TMPDIR/idx" git write-tree)
  rm -f "$BATS_TMPDIR/idx"
  commit=$(git -C "$dir" commit-tree "$tree" -m old)
  git -C "$dir" push -q -f origin "$commit:refs/heads/$branch"
  echo "new" > "$dir/projects/-Workspace-proj/memory/note.md"
  CDOT_CLAUDE_DIR="$dir" _cdot_pull_history proj >/dev/null
  [ "$(cat "$dir/projects/-Workspace-proj/memory/note.md")" = "new" ]
}

@test "cdot _complete memory: offers wipe, then projects with memory" {
  local dir="$BATS_TMPDIR/memcomp"
  rm -rf "$dir"; mkdir -p "$dir/projects/-Workspace-alpha/memory" "$dir/projects/-Workspace-empty/memory"
  echo x > "$dir/projects/-Workspace-alpha/memory/a.md"
  run _cdot_complete memory
  [ "$output" = "wipe" ]
  CDOT_CLAUDE_DIR="$dir" run _cdot_complete memory wipe
  [ "$output" = "alpha" ]
}

@test "spinner: off without a terminal — output passes through unchanged" {
  _try() {
    _cdot_spin_start "syncing..."
    { echo line; echo err >&2; } 2>&1 | _cdot_relay
    _cdot_spin_stop
    echo "spinner=[$_CDOT_SPINNER_PID]"
  }
  run _try
  [ "$status" -eq 0 ]
  [ "$output" = $'line\nerr\nspinner=[]' ]
}

@test "cdot list: without any history branch says so and succeeds (set -e)" {
  local remote="$BATS_TMPDIR/list-empty-remote.git" dir="$BATS_TMPDIR/list-empty"
  rm -rf "$remote" "$dir"
  git init -q --bare "$remote"
  _setup_history_repo "$dir"
  git -C "$dir" remote add origin "$remote"
  git -C "$dir" push -q -u origin HEAD 2>/dev/null
  # As a program, so cdot runs under set -euo pipefail like the real command.
  USER="${USER:-t}" CDOT_CLAUDE_DIR="$dir" run bash "$CDOT_SH" list
  [ "$status" -eq 0 ]
  [[ "$output" == *"No projects opted into history sync"* ]]
}

@test "cdot list: CDOT_WORKSPACE_DIRS leaves projects without a folder out of this machine" {
  local remote="$BATS_TMPDIR/list-ws-remote.git" dir="$BATS_TMPDIR/list-ws" ws="$BATS_TMPDIR/list-ws-projects"
  rm -rf "$remote" "$dir" "$ws"
  git init -q --bare "$remote"
  _setup_history_repo "$dir"
  git -C "$dir" remote add origin "$remote"
  git -C "$dir" push -q -u origin HEAD 2>/dev/null
  export USER="${USER:-t}"
  CDOT_CLAUDE_DIR="$dir"
  local m; m=$(_cdot_machine_id)
  # Opted in here: Genesis (folder present) and SONA (folder deleted)
  git -C "$dir" push -q origin "HEAD:refs/heads/history/Genesis/$m" "HEAD:refs/heads/history/SONA/$m" 2>/dev/null
  # Memory synced from elsewhere: Network (folder present), Website (not)
  mkdir -p "$dir/projects/-Workspace-Network/memory" "$dir/projects/-Workspace-Website/memory"
  mkdir -p "$ws/Genesis" "$ws/Network"

  CDOT_WORKSPACE_DIRS="" run _cdot_list
  [[ "$output" == *"SONA"* && "$output" == *"Website"* ]]

  CDOT_WORKSPACE_DIRS="/nonexistent:$ws" run _cdot_list
  [ "$status" -eq 0 ]
  [[ "$output" == *"Genesis"* ]]
  [[ "$output" == *"Network"*"not opted in"* ]]
  [[ "$output" != *"SONA"* ]]
  [[ "$output" != *"Website"* ]]
}

@test "cdot.sh is committed as executable" {
  # The manual install links ~/.local/bin/cdot to the clone's cdot.sh: programs that
  # look cdot up on PATH (flux, scripts) run that file, so it needs the exec bit.
  run git -C "$BATS_TEST_DIRNAME/.." ls-files -s cdot.sh
  [[ "$output" == 100755* ]]
}
