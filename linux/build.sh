#!/usr/bin/env bash
# Builds dist/remote-setup.sh: one file with the CLAUDE.md template and the icon inside.
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
mkdir -p dist
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in
    @@CLAUDE.md@@) tr -d '\r' <templates/CLAUDE.md ;;
    @@icon.png@@) base64 -w 76 assets/icon.png ;;
    *) printf '%s\n' "$line" ;;
  esac
done < <(tr -d '\r' <linux/remote-setup.sh) >dist/remote-setup.sh
chmod +x dist/remote-setup.sh
bash -n dist/remote-setup.sh
(cd dist && sha256sum remote-setup.sh | sed 's/ \*/  /' >remote-setup.sh.sha256)
echo "Built dist/remote-setup.sh"
