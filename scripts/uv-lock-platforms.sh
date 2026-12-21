#!/usr/bin/env bash
# Réduit le graphe uv d'un outil pipx (.mise/locks/pipx-<outil>/<version>) aux trois plateformes du lock
# et à Python >= 3.12 : mise écrit un uv.lock pour toutes les plateformes (Windows, PyPy, Python 3.10…),
# ce qui dépasse le plafond de PR pour semgrep. Le pyproject.toml de mise n'est pas modifié (mise le compare
# à l'outil demandé) ; seul uv.lock est réécrit, avec la même date exclude-newer, puis `mise lock` accepte
# le graphe édité (nouveau digest).
# Usage : bash scripts/uv-lock-platforms.sh .mise/locks/pipx-semgrep/1.189.0 && mise run lock
set -euo pipefail

dir="${1:?usage: $0 .mise/locks/pipx-<outil>/<version>}"
test -f "$dir/pyproject.toml" && test -f "$dir/uv.lock"

exclude_newer="$(sed -n 's/^exclude-newer = "\(.*\)"$/\1/p' "$dir/uv.lock")"
test -n "$exclude_newer"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# Résolution neuve (sans reprendre les versions de l'ancien graphe), à la même date exclude-newer.
cp "$dir/pyproject.toml" "$tmp/"
cat >> "$tmp/pyproject.toml" <<'EOF'

[tool.uv]
environments = [
  "sys_platform == 'linux' and platform_machine == 'x86_64' and python_full_version >= '3.12'",
  "sys_platform == 'linux' and platform_machine == 'aarch64' and python_full_version >= '3.12'",
  "sys_platform == 'darwin' and platform_machine == 'arm64' and python_full_version >= '3.12'",
]
EOF
# --no-build comme mise : un graphe Python verrouillé n'accepte que des wheels.
uv lock --quiet --no-build --project "$tmp" --exclude-newer "$exclude_newer"
cp "$tmp/uv.lock" "$dir/uv.lock"
echo "UV_LOCK_PLATFORMS=PASS $dir ($(wc -l < "$dir/uv.lock") lignes)"
