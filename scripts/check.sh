#!/usr/bin/env bash
# Contrôle statique de dev-toolchain (hors ligne) : modules, inclusion, versions exactes, lock.
# Sortie : lignes PASS/FAIL, puis DEV_TOOLCHAIN_CHECK=PASS|FAIL.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

failed=0
report() {
  printf '%s %s %s\n' "$1" "$2" "$3"
  if [ "$1" = FAIL ]; then failed=1; fi
}

# 1. Chaque module est inclus par mise.toml, et chaque inclusion existe.
for f in modules/*.toml; do
  if grep -qF "\"$f\"" mise.toml; then report PASS "module-inclus" "$f"; else report FAIL "module-inclus" "$f absent de mise.toml"; fi
done
while read -r inc; do
  if [ -f "$inc" ]; then :; else report FAIL "inclusion" "$inc introuvable"; fi
done < <(grep -oE '"modules/[^"]+\.toml"' mise.toml | tr -d '"')

# 2. Contenu des modules : uniquement [tools], versions exactes (python en préfixe mineur toléré).
if python3 -I scripts/validate_modules.py modules/*.toml; then
  report PASS modules-valides "[tools] seulement, versions épinglées, pas de doublon entre modules"
else
  report FAIL modules-valides "voir le détail ci-dessus"
fi

# 3. Le lock est cohérent avec la configuration, sur trois plateformes.
if [ -f mise.lock ]; then
  if mise lock --check >/dev/null 2>&1; then report PASS lock-a-jour "mise lock --check"; else report FAIL lock-a-jour "mise lock --check échoue : mise run lock"; fi
  for p in linux-x64 linux-arm64 macos-arm64; do
    if grep -qF "platforms.$p" mise.lock; then report PASS "lock-$p" "présent"; else report FAIL "lock-$p" "absent"; fi
  done
else
  report FAIL lock-present "mise.lock absent"
fi

# 3b. Profils (profiles.toml) : fichiers générés synchrones, outils dans le lock, résolution réelle de chacun.
if python3 -I scripts/profiles.py; then report PASS profils "tous les profils se résolvent"; else report FAIL profils "voir le détail ci-dessus"; fi

# 3c. Le correctif macOS de dbt vise la version épinglée.
v=$(sed -n 's/^"github:dbt-labs\/dbt" = "\(.*\)"$/\1/p' modules/data.toml)
if grep -q "^DBT_VERSION=$v " scripts/dbt-adbc-macos.sh; then report PASS dbt-macos "$v"; else report FAIL dbt-macos "scripts/dbt-adbc-macos.sh ne suit pas dbt $v"; fi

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
