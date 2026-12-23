#!/usr/bin/env bash
# Runs dist/remote-setup.sh against a fake claude, with a temporary home folder.
# It never signs in or starts the real Remote Control.
set -uo pipefail
repo="$(cd -- "$(dirname -- "$0")/.." && pwd)"
script="$repo/dist/remote-setup.sh"
root="$(mktemp -d)"
trap 'rm -rf -- "$root"' EXIT
failed=0

ok() { # ok "what" command...
  local what=$1; shift
  if "$@"; then echo "  ok    $what"; else echo "  FAIL  $what"; failed=$((failed + 1)); fi
}
has() { grep -qF -- "$1" <<<"$out"; }
lacks() { ! has "$1"; }
missing() { [ ! -e "$1" ]; }
run() { # run "answers" options... ; answers are separated by spaces
  local answers=$1; shift
  # shellcheck disable=SC2086
  out="$(printf '%s\n' $answers | bash "$script" "$@" 2>&1)"; code=$?
}

# The temporary home also hides a real claude in ~/.local/bin.
export HOME="$root/home" XDG_CURRENT_DESKTOP=test
unset XDG_CONFIG_HOME XDG_DATA_HOME ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL CLAUDE_CODE_OAUTH_TOKEN
mkdir -p "$HOME" "$root/bin"
cat >"$root/bin/claude" <<'EOF'
#!/usr/bin/env bash
here="$(dirname -- "$0")"
case "$1 ${2:-}" in
  "--version ") echo "9.9.9 (fake)" ;;
  "auth login") echo "$*" >"$here/login.txt" ;;
  "auth status")
    if [ -e "$here/login.txt" ]; then echo '{"loggedIn": true, "authMethod": "claude.ai", "email": "secret@example.com"}'
    else echo '{"loggedIn": false, "authMethod": "none"}'; fi ;;
  "remote-control "*) echo "ARGS $*"; exit "${FAKE_EXIT:-0}" ;;
esac
EOF
chmod +x "$root/bin/claude"
# Stand-ins, so the result does not depend on the machine the tests run on.
printf '#!/usr/bin/env bash\necho "%s"\n' "$HOME/Desktop" >"$root/bin/xdg-user-dir"
cat >"$root/bin/systemd-inhibit" <<'EOF'
#!/usr/bin/env bash
while [[ ${1:-} == --* ]]; do shift; done
[ "$1" = true ] || echo INHIBITED
exec "$@"
EOF
chmod +x "$root/bin/xdg-user-dir" "$root/bin/systemd-inhibit"
export PATH="$root/bin:/usr/bin:/bin"
if [ "$(command -v claude)" != "$root/bin/claude" ]; then echo "The fake claude is not first, so the tests were not run."; exit 1; fi

folder="$HOME/my folder"
entry="claude-remote-control.desktop"

echo "Declined sign-in"
run "n" --folder "$folder" --no-start
ok "stops with an error code" [ "$code" -eq 1 ]
ok "creates nothing" missing "$folder"

echo "Setup"
run "y y y y y" --folder "$folder" --name "Test PC" --no-start
ok "succeeds" [ "$code" -eq 0 ]
ok "uses the claude.ai sign-in" grep -q "auth login --claudeai" "$root/bin/login.txt"
ok "does not show the e-mail address" lacks "secret@example"
ok "creates the work folder" [ -d "$folder/work" ]
ok "CLAUDE.md matches the template" diff -q <(tr -d '\r' <"$repo/templates/CLAUDE.md") "$folder/CLAUDE.md"
ok "icon matches" cmp -s "$repo/assets/icon.png" "$folder/remote.png"
ok "start script can run" [ -x "$folder/start-remote.sh" ]
for f in "$HOME/.local/share/applications/$entry" "$HOME/Desktop/$entry" "$HOME/.config/autostart/$entry"; do
  ok "shortcut ${f#"$HOME"/}" grep -qF "Exec=\"$folder/start-remote.sh\"" "$f"
done
if command -v desktop-file-validate >/dev/null; then
  ok "shortcut is valid" desktop-file-validate "$HOME/Desktop/$entry"
fi

echo "Start script"
printf '#!/bin/sh\necho HIJACKED\n' >"$folder/claude"; chmod +x "$folder/claude"
out="$("$folder/start-remote.sh" 2>&1 </dev/null)"; code=$?
ok "passes the name" has "ARGS remote-control --name Test PC"
ok "keeps the computer awake" has "INHIBITED"
ok "ignores a claude inside the folder" lacks "HIJACKED"
ok "succeeds" [ "$code" -eq 0 ]
out="$(FAKE_EXIT=3 "$folder/start-remote.sh" 2>&1 </dev/null)"; code=$?
ok "reports errors" has "stopped with an error"
ok "keeps the error code" [ "$code" -eq 3 ]

echo "Second run"
echo "my own rule" >>"$folder/CLAUDE.md"
run "y y y" --folder "$folder" --no-start
ok "does not ask to sign in again" has "Already signed in"
ok "keeps edited files" grep -q "my own rule" "$folder/CLAUDE.md"

echo "Check"
run "" --check --folder "$folder"
ok "shows the state" has "yes, claude.ai"

echo "Uninstall"
echo "keep me" >"$folder/work/result.txt"
echo "0000 $HOME/precious.txt" >>"$folder/.remote-setup.txt"; echo x >"$HOME/precious.txt"
run "y" --uninstall --folder "$folder"
ok "succeeds" [ "$code" -eq 0 ]
ok "removes the shortcuts" [ -z "$(find "$HOME" -name "$entry")" ]
ok "removes the start script" missing "$folder/start-remote.sh"
ok "keeps edited CLAUDE.md" [ -e "$folder/CLAUDE.md" ]
ok "keeps work files" [ -e "$folder/work/result.txt" ]
ok "ignores other files in its list" [ -e "$HOME/precious.txt" ]

echo "Bad input"
for bad in "--name a;b" "--folder relative" "--folder /usr" "--folder $HOME" "--nope"; do
  # shellcheck disable=SC2086
  run "" $bad
  ok "rejects ${bad%% *} ${bad##*/}" [ "$code" -eq 1 ]
done

if [ "$failed" -ne 0 ]; then echo "$failed check(s) failed"; exit 1; fi
echo "All checks passed"
