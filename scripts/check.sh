#!/usr/bin/env bash
# Contrôle statique de dev-toolchain (hors ligne) : modules, inclusion, versions exactes, lock.
# Sortie : lignes PASS/FAIL, puis DEV_TOOLCHAIN_CHECK=PASS|FAIL.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# La config globale du poste (profil dev-mac) ne doit pas entrer dans la résolution des profils.
MISE_CONFIG_DIR=$(mktemp -d)
export MISE_CONFIG_DIR
trap 'rm -rf "$MISE_CONFIG_DIR"' EXIT

failed=0
report() {
  printf '%s %s %s\n' "$1" "$2" "$3"
  if [ "$1" = FAIL ]; then failed=1; fi
}

# 1. Contenu des modules : uniquement [tools], versions exactes (python en préfixe mineur toléré).
if python3 -I scripts/validate_modules.py modules/*.toml; then
  report PASS modules-valides "[tools] seulement, versions épinglées, pas de doublon entre modules"
else
  report FAIL modules-valides "voir le détail ci-dessus"
fi

# 2. Le lock est cohérent avec la configuration, sur trois plateformes.
if [ -f mise.lock ]; then
  if mise lock --check >/dev/null 2>&1; then report PASS lock-a-jour "mise lock --check"; else report FAIL lock-a-jour "mise lock --check échoue : mise run lock"; fi
  for p in linux-x64 linux-arm64 macos-arm64; do
    if grep -qF "platforms.$p" mise.lock; then report PASS "lock-$p" "présent"; else report FAIL "lock-$p" "absent"; fi
  done
else
  report FAIL lock-present "mise.lock absent"
fi

# 3. Racine et profils (profiles.toml) : fichiers générés synchrones, outils dans le lock, résolution réelle de chacun.
if python3 -I scripts/profiles.py; then report PASS profils "tous les profils se résolvent"; else report FAIL profils "voir le détail ci-dessus"; fi

# 3b. Le correctif macOS de dbt vise la version épinglée.
v=$(sed -n 's/^"github:dbt-labs\/dbt" = "\(.*\)"$/\1/p' modules/data.toml)
if grep -q "^DBT_VERSION=$v " scripts/dbt-adbc-macos.sh; then report PASS dbt-macos "$v"; else report FAIL dbt-macos "scripts/dbt-adbc-macos.sh ne suit pas dbt $v"; fi

# 3c. Surcharge semgrep (PLT-1029) : mcp et wcmatch corrigés, hors des bornes déclarées par semgrep. Un `mise lock --bump` la supprimerait.
sg=$(ls .mise/locks/pipx-semgrep/*/uv.lock 2>/dev/null | head -1)
if [ -n "$sg" ] && grep -A1 '^name = "mcp"$' "$sg" | grep -q '^version = "1\.30\.0"$' && grep -A1 '^name = "wcmatch"$' "$sg" | grep -q '^version = "13\.0\.2"$'; then
  report PASS semgrep-surcharge "mcp 1.30.0, wcmatch 13.0.2"
else
  report FAIL semgrep-surcharge "uv.lock de semgrep : mcp 1.30.0 et wcmatch 13.0.2 attendus (voir README, « Surcharge semgrep »)"
fi

# 4. Aucun secret ni adresse personnelle dans le dépôt.
if grep -rIiE 'BEGIN [A-Z ]*PRIVATE KEY|dp\.st\.|ghp_|token *= *"[^"]+"|password *=' --exclude-dir=.git --exclude=check.sh . >/dev/null 2>&1; then
  report FAIL secrets "motif de secret trouvé"
else
  report PASS secrets "aucun motif de secret"
fi

if [ "$failed" = 0 ]; then echo "DEV_TOOLCHAIN_CHECK=PASS"; else
  echo "DEV_TOOLCHAIN_CHECK=FAIL"
  exit 1
fi
