#!/usr/bin/env bash
# Remote Setup for Claude Code (unofficial, not affiliated with Anthropic) - Linux version.
# Run with --help for the options. Everything is in this one file.
set -euo pipefail

FOLDER="$HOME/claude-remote"
NAME="PC"
MODE=setup
NO_START=0
TITLE="Claude Remote Control"
ENTRY="claude-remote-control.desktop"
AUTOSTART="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"

die() { echo "Error: $*" >&2; exit 1; }
step() { printf '\n[%s] %s\n' "$1" "$2"; }

# ask "Question" y|n  - the letter is the answer for a plain Enter; no input at all always means no
ask() {
  local answer hint='[y/N]'
  if [ "$2" = y ]; then hint='[Y/n]'; fi
  printf '%s %s ' "$1" "$hint"
  if ! read -r answer; then echo; return 1; fi
  case "${answer:-$2}" in [yY]|[yY][eE][sS]) return 0 ;; *) return 1 ;; esac
}

usage() {
  cat <<'EOF'
Usage: remote-setup.sh [options]

  (no options)       Guided setup
  --check            Show the current state, change nothing
  --uninstall        Undo the setup; your work folder is kept
  --folder <path>    Folder to use (default: ~/claude-remote)
  --name <name>      Name shown on your phone (default: PC)
  --no-start         Do not offer to start Remote Control at the end
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --check) MODE=check ;;
    --uninstall) MODE=uninstall ;;
    --no-start) NO_START=1 ;;
    --folder) [ $# -ge 2 ] || die "--folder needs a value."; FOLDER=$2; shift ;;
    --name) [ $# -ge 2 ] || die "--name needs a value."; NAME=$2; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $1. Use --help." ;;
  esac
  shift
done

[[ $NAME =~ ^[A-Za-z0-9][A-Za-z0-9\ _-]{0,39}$ ]] || die "The session name can only use letters, digits, spaces, - and _ (40 characters at most)."
[[ $FOLDER == /* ]] || die "Use a full path, for example $HOME/claude-remote."
FOLDER="${FOLDER%/}"
# These characters would need special quoting in the menu entry.
[[ $FOLDER =~ ^[A-Za-z0-9/._\ -]+$ ]] || die "The folder path can only use letters, digits, spaces and / . _ -"
case "$FOLDER" in ''|"$HOME"|/home|/root|/usr|/etc) die "Use a separate folder, not your home folder or a system folder." ;; esac

# The official installer puts claude here, which may not be on PATH yet.
PATH="$PATH:$HOME/.local/bin"
STATE="$FOLDER/.remote-setup.txt"

version() { (cd / && claude --version 2>/dev/null </dev/null) | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1 || true; }

# Only two fields are read. The rest of the answer, such as the e-mail address, is dropped and never shown.
signed_in() {
  local json
  json="$(cd / && claude auth status --json 2>/dev/null </dev/null || true)"
  grep -qE '"loggedIn"[[:space:]]*:[[:space:]]*true' <<<"$json" && grep -qE '"authMethod"[[:space:]]*:[[:space:]]*"claude\.ai"' <<<"$json"
}

blockers() {
  local v
  for v in ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL CLAUDE_CODE_OAUTH_TOKEN CLAUDE_CODE_USE_BEDROCK \
           CLAUDE_CODE_USE_VERTEX CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC CLAUDE_CODE_DISABLE_FEATURE_FLAGS; do
    [ -n "${!v:-}" ] || continue
    if [ "$v" = ANTHROPIC_BASE_URL ] && [[ ${!v} =~ ^https://api\.anthropic\.com/?$ ]]; then continue; fi
    echo "$v"
  done
}

running() { pgrep -f 'claude[^ ]* remote-control( |$)' >/dev/null 2>&1; }
hash_of() { sha256sum "$1" | cut -d' ' -f1; }
desktop_dir() { xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop"; }
has_desktop() { [ -n "${XDG_CURRENT_DESKTOP:-}${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; }

claude_md() {
  cat <<'EOF'
@@CLAUDE.md@@
EOF
}

start_script() {
  cat <<'EOF'
#!/usr/bin/env bash
cd -- "$(dirname -- "$0")" || exit 1
PATH="$PATH:$HOME/.local/bin"
# Show the "Connected" line in orange (terminal color 6), and put the color back at the end.
if [ -t 1 ]; then
  printf '\033]0;Claude Remote Control\007\033]4;6;#D97757\007'
  trap 'printf "\033]104;6\007"' EXIT
fi
run=()
# Keep the computer awake, but only while Remote Control runs. No system setting is changed.
if [ "{{AWAKE}}" = yes ] && systemd-inhibit --what=idle:sleep --why=test true 2>/dev/null; then
  run=(systemd-inhibit --what=idle:sleep --who="Claude Remote Control" --why="Phone access")
fi
code=0
"${run[@]}" claude remote-control --name "{{NAME}}" || code=$?
if [ "$code" -ne 0 ] && [ "$code" -ne 130 ]; then
  echo
  echo "Claude Remote Control stopped with an error. See the message above."
  if [ -t 0 ]; then read -r -p "Press Enter to close."; fi
fi
exit "$code"
EOF
}

icon_base64() {
  cat <<'EOF'
@@icon.png@@
EOF
}

menu_entry() {
  cat <<EOF
[Desktop Entry]
Type=Application
Name=$TITLE
Comment=Start Claude Code Remote Control
Exec="$FOLDER/start-remote.sh"
Path=$FOLDER
Icon=$FOLDER/remote.png
Terminal=true
Categories=Utility;
EOF
}

# create <path> : writes standard input, never over an existing file, and remembers what was created
create() {
  if [ -e "$1" ]; then cat >/dev/null; echo "Kept existing $1"; return; fi
  mkdir -p "$(dirname "$1")"
  cat >"$1"
  echo "$(hash_of "$1") $1" >>"$STATE"
  echo "Created $1"
}

setup() {
  local v list awake=no typed
  [ "$(id -u)" -ne 0 ] || die "Run this as your normal user, not as root."

  step 1/6 "Claude Code"
  v="$(version)"
  if [ -z "$v" ]; then
    echo "Claude Code is not installed."
    if ! ask "Install it now with the official installer from claude.ai?" y; then
      echo "Install it yourself, then run this again: https://code.claude.com/docs/en/setup"
      exit 1
    fi
    curl -fsSL https://claude.ai/install.sh | bash
    v="$(version)"
    [ -n "$v" ] || die "Claude Code still cannot be found. Open a new terminal and run this again."
  fi
  echo "Found: $v"
  list="$(blockers)"
  if [ -n "$list" ]; then
    echo "These settings can block Remote Control (values are not shown, nothing was changed):"
    printf '%s\n' "$list" | sed 's/^/  - /'
    ask "Continue anyway?" n || exit 1
  fi

  step 2/6 "Sign in"
  if signed_in; then echo "Already signed in with a claude.ai account."
  else
    echo "Remote Control needs a claude.ai account with a paid plan. API keys do not work."
    ask "Open the official sign-in page?" y || exit 1
    (cd / && claude auth login --claudeai) || true
    signed_in || die "The sign-in did not finish. Run this again to retry."
    echo "Signed in."
  fi

  step 3/6 "Folder"
  mkdir -p "$FOLDER/work"
  if [ ! -e "$FOLDER/start-remote.sh" ] && command -v systemd-inhibit >/dev/null; then
    echo "Your phone cannot reach the computer while it sleeps."
    if ask "Keep it awake while Remote Control runs? This also applies on battery." n; then awake=yes; fi
  fi
  claude_md | create "$FOLDER/CLAUDE.md"
  start_script | sed -e "s/{{NAME}}/$NAME/" -e "s/{{AWAKE}}/$awake/" | create "$FOLDER/start-remote.sh"
  chmod u+x "$FOLDER/start-remote.sh"
  icon_base64 | base64 -d | create "$FOLDER/remote.png"

  step 4/6 "Menu and desktop"
  if has_desktop; then
    if ask "Add it to the applications menu?" y; then menu_entry | create "$APPS/$ENTRY"; fi
    if ask "Add a shortcut on the desktop?" y; then
      typed="$(desktop_dir)/$ENTRY"
      menu_entry | create "$typed"
      chmod u+x "$typed"
      echo "If your desktop asks, right-click the icon and choose Allow Launching."
    fi
  else echo "No desktop was found, so shortcuts were skipped."; fi

  step 5/6 "Start automatically"
  if has_desktop; then
    if ask "Start when you sign in to your desktop?" y; then menu_entry | create "$AUTOSTART/$ENTRY"; fi
  else echo "On a server, run it inside tmux so it survives a disconnect: tmux new -s remote '$FOLDER/start-remote.sh'"; fi

  step 6/6 "Start"
  echo "The first start asks two questions: whether you trust the folder and whether to enable Remote Control."
  echo "Then open the Claude app on your phone, go to Code and pick \"$NAME\"."
  echo "To undo everything: remote-setup.sh --uninstall --folder \"$FOLDER\""
  if [ "$NO_START" -eq 1 ]; then echo "Not started. Run $FOLDER/start-remote.sh when you are ready."
  elif running; then echo "Remote Control is already running, so a second one was not started."
  elif ask "Start it now in this terminal?" y; then exec "$FOLDER/start-remote.sh"; fi
}

uninstall() {
  local hash path
  [ -d "$FOLDER" ] || die "$FOLDER does not exist. Use --folder to point to the right one."
  [ -f "$STATE" ] || die "$FOLDER was not set up by this program."
  ask "Remove the shortcuts and setup files for $FOLDER? Your work is kept." n || exit 1
  while read -r hash path; do
    # Only files this program can have created, whatever the list says.
    case "$path" in
      "$FOLDER/CLAUDE.md"|"$FOLDER/start-remote.sh"|"$FOLDER/remote.png"|"$APPS/$ENTRY"|"$AUTOSTART/$ENTRY"|"$(desktop_dir)/$ENTRY") ;;
      *) continue ;;
    esac
    [ -f "$path" ] || continue
    if [ "$(hash_of "$path")" = "$hash" ]; then rm -- "$path"; echo "Removed $path"
    else echo "Kept $path (you changed it)"; fi
  done <"$STATE"
  rm -- "$STATE"
  echo "Done. Your files in $FOLDER and your Claude sign-in were not touched."
  echo "If Remote Control is still running, stop it with Ctrl+C. To sign out: claude auth logout"
}

check() {
  local v list
  v="$(version)"; list="$(blockers | paste -sd' ' -)"
  echo "Claude Code:         ${v:-not installed}"
  echo "Signed in:           $(if signed_in; then echo 'yes, claude.ai'; else echo no; fi)"
  echo "Blocking settings:   ${list:-none}"
  echo "Setup folder:        $FOLDER$([ -e "$FOLDER/start-remote.sh" ] || echo ' (not set up)')"
  echo "Starts with desktop: $(if [ -e "$AUTOSTART/$ENTRY" ]; then echo yes; else echo no; fi)"
  if running; then echo "Remote Control:      running"; else echo "Remote Control:      not running"; exit 2; fi
}

echo "Remote Setup for Claude Code (unofficial, not affiliated with Anthropic)"
"$MODE"
