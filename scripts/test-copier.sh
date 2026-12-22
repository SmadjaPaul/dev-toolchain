#!/usr/bin/env bash
# Pose chaque profil du commit courant dans un dépôt vide avec copier, puis contrôle le résultat hors ligne.
# Demande uv (fourni par le profil) et le réseau pour télécharger copier.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export MISE_TRUSTED_CONFIG_PATHS="$tmp" MISE_CEILING_PATHS="$tmp" MISE_AUTO_INSTALL=false
for file in profiles/*.toml; do
  profile="$(basename "$file" .toml)"
  uvx copier@9.19.1 copy --quiet --defaults --vcs-ref HEAD --data "profil=$profile" . "$tmp/$profile"
  grep -qx "# Source : dev-toolchain @ $(git rev-parse HEAD)" "$tmp/$profile/.config/mise/config.toml"
  mise -C "$tmp/$profile" lock --check >/dev/null
  diff <(grep -c '^"' "$file") <(mise -C "$tmp/$profile" ls --current --local --no-header 2>/dev/null | wc -l | tr -d ' ')
  # Aucun graphe manquant ni en trop : ce sont exactement ceux que cite le lock du profil.
  diff <(grep -oE 'path = "locks/[^"]+' "$tmp/$profile/.config/mise/mise.lock" | cut -d'"' -f2 | sort) \
    <(cd "$tmp/$profile/.config/mise" && if [ -d locks ]; then find locks -mindepth 2 -maxdepth 2 | sort; fi)
  echo "PASS copier-$profile"
done
