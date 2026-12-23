#!/usr/bin/env bash
# Pose le profil dev-mac d'un tag de dev-toolchain dans ~/.config/mise, puis installe les outils verrouillés.
# Usage : bash scripts/mac-setup.sh v1.54.0
# Outils seulement : ni dotfile, ni application, ni secret. Rejouable sans effet si rien n'a changé.
set -euo pipefail

ref="${1:?Usage : bash scripts/mac-setup.sh <tag ou SHA de dev-toolchain>}"
dest="$HOME/.config/mise"

if [ -f "$dest/config.toml" ] && ! grep -q '^# GÉNÉRÉ par copier' "$dest/config.toml"; then
  echo "BLOCKED : $dest/config.toml n'est pas un fichier généré. Déplace-le d'abord." >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mise x uv@0.14.0 -- uvx copier@9.19.1 copy --quiet --defaults --data profil=dev-mac --vcs-ref="$ref" \
  https://github.com/SmadjaPaul/dev-toolchain.git "$tmp/rendu"

mkdir -p "$dest"
rm -rf "$dest/locks"
cp -R "$tmp/rendu/.config/mise/." "$dest/"

cd "$HOME"
mise install --locked
echo "Profil dev-mac posé ($ref). Activation du shell, une fois, dans ~/.zshrc :"
echo '  eval "$(mise activate zsh)"'
