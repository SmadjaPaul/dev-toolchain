#!/usr/bin/env bash
# macOS arm64 : le pilote PostgreSQL que dbt télécharge est mal lié (symboles OpenSSL et libpgport
# absents) et dbt plante à la connexion. dbt charge le fichier présent dans son cache sans le
# revérifier : on y pose le pilote officiel Apache Arrow ADBC (wheel PyPI, empreinte figée).
# Sans effet ailleurs. À relancer si le cache est vidé. À retirer quand le pilote de dbt sera sain.
set -euo pipefail

DBT_VERSION=2.0.15 # doit suivre modules/data.toml (contrôlé par check.sh). À chaque montée, revérifier DRIVER.
DRIVER=libadbc_driver_postgresql-0.21.0+dbt0.21.0.dylib # nom attendu par ce dbt
URL=https://files.pythonhosted.org/packages/04/2f/79e0e9b471293320a79805a6dd77199ceaf8d73789dce35af5959b2db778/adbc_driver_postgresql-1.13.0-py3-none-macosx_11_0_arm64.whl
SHA256=7981ae7c5ecd7ba4c649cd00a96e81cf0e39475d3fa472901c5fd19b4e9de4a8

[ "$(uname -sm)" = "Darwin arm64" ] || { echo "DBT_ADBC_MACOS=SKIP plateforme $(uname -sm)"; exit 0; }
dest="$HOME/Library/Caches/com.getdbt/adbc/aarch64-apple-darwin"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL -o "$tmp/driver.whl" "$URL"
echo "$SHA256  $tmp/driver.whl" | shasum -a 256 -c - >/dev/null
unzip -q -j "$tmp/driver.whl" adbc_driver_postgresql/libadbc_driver_postgresql.so -d "$tmp"
mkdir -p "$dest"
mv "$tmp/libadbc_driver_postgresql.so" "$dest/$DRIVER"
echo "DBT_ADBC_MACOS=PASS dbt=$DBT_VERSION"
