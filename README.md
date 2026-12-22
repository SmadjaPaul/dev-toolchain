# dev-toolchain

Outils de développement partagés (mise) pour le Mac, les workers du cluster et Optio. Voir `AGENTS.md`.

## Modules et profils

- `modules/*.toml` : un module par domaine d'outils (`[tools]`, versions épinglées).
- `profiles.toml` : la liste des profils, chacun une liste de modules.
- `profiles/<nom>.toml` : fichier **généré** (`python3 -I scripts/profiles.py --write`), un `[tools]` à plat. Il est plat parce que mise interdit `include` dans un fichier inclus.
- `mise.lock` (+ `.mise/locks/`) : un seul lock pour tous les modules. Un profil est un sous-ensemble : le consommateur copie ce lock au même SHA, `mise install --locked` n'installe que les outils du profil.

| Profil | Modules | Pour |
|---|---|---|
| `agent-base` | base, python | agent généraliste |
| `agent-data` | base, python, data | data platform (Orilue) |
| `agent-infra` | base, kube, iac, doppler, ci, gcp, oracle, node, cloudflare, security | cluster, IaC, cloud |
| `agent-go` | base, go, security | providers Terraform |
| `agent-web` | base, node, cloudflare | sites, wrangler |
| `ci` | ci | jobs de contrôle CI |
| `dev-mac` | base, kube, iac, python, node, rust, gcp, oracle, cloudflare, doppler | poste de Paul |

Rust n'est que dans `dev-mac` : aucun dépôt ne compile de Rust (providers en Go), `check.sh` l'impose.
Ajouter un profil : une ligne dans `profiles.toml`, puis `--write`, puis commiter.

## Utilisation par un dépôt consommateur

Un seul include (SHA complet, jamais une branche), et le `mise.lock` du même SHA :

```toml
include = ["git::https://github.com/SmadjaPaul/dev-toolchain.git//profiles/agent-data.toml?ref=<sha-complet>"]
[settings]
lockfile = true
lockfile_platforms = ["linux-x64", "linux-arm64", "macos-arm64"]
```

## Choix du profil par un pod Optio ou un job ARC (proposition, non appliquée)

Le profil est une variable `TOOLCHAIN_PROFILE` (défaut `agent-base`) ; le SHA reste épinglé dans le script du consommateur.
Extrait à ajouter à `.optio/setup.sh` (kube-ops, chemin réservé : à faire par la session PLT-925 ou par Paul) :

```bash
profile="${TOOLCHAIN_PROFILE:-agent-base}"; sha=<sha-complet-dev-toolchain>
d="$HOME/.toolchain"; mkdir -p "$d/.mise"
curl -fsSL "https://codeload.github.com/SmadjaPaul/dev-toolchain/tar.gz/$sha" | tar -xz -C "$d" --strip-components=1 \
  "dev-toolchain-$sha/profiles/$profile.toml" "dev-toolchain-$sha/mise.lock" "dev-toolchain-$sha/.mise"
cp "$d/profiles/$profile.toml" "$d/mise.toml"
MISE_LOCKED=1 mise -C "$d" install && eval "$(mise -C "$d" env -s bash)"
```

Dans un job ARC : même extrait, ou `include` du profil dans le `mise.toml` du dépôt. Valeurs prévues : `agent-data` pour Orilue, `agent-go` pour les providers, `ci` pour les contrôles.

## Contrôles

`bash scripts/check.sh` (hors ligne) : modules, lock sur trois plateformes, profils synchrones et résolubles. PostgreSQL n'est pas fourni par mise : il vient d'un service (CI) ou d'un conteneur.

## Graphes uv : Python privé épinglé

Sans option, mise écrit le `uv.lock` d'un outil `pipx:` pour toutes les versions de Python que le paquet accepte, et l'installation prend le Python du profil. Un outil dont une dépendance n'a pas encore de paquet binaire pour ce Python échoue alors à l'installation. L'option `python = "3.14"` donne à l'outil un Python privé et fige `requires-python = "==3.14.*"` : le graphe est plus court et ne dépend plus du profil. `mise.lock` porte aussi la micro-version et l'empreinte de ce Python privé.

Appliqué à semgrep, oci-cli, ansible-core et yamllint, avec une seule version privée (3.14). À retirer outil par outil quand il s'installe avec le Python du module `python`.

## dbt (module `data`)

`"github:dbt-labs/dbt"` : dbt v2 Core (Apache 2.0), binaire unique des releases GitHub, empreinte dans `mise.lock`. Plus de Python pour dbt.

- **PostgreSQL est un adaptateur expérimental** en v2 : le consommateur pose `DBT_ALLOW_EXPERIMENTAL_ADAPTERS=true`.
- **Pilote** : au premier lancement, dbt télécharge ses pilotes (PostgreSQL ; DuckDB pour `docs generate`) depuis `public.cdn.getdbt.com` (hors `mise.lock`) : le réseau doit l'autoriser.
- **macOS arm64** : ce pilote est mal lié et fait planter dbt. Lancer `bash scripts/dbt-adbc-macos.sh` depuis un clone de dev-toolchain (le profil inclus par `git::` n'apporte pas le script), et le relancer si le cache de dbt est vidé. Le pilote Linux n'a pas ce défaut de symboles (vérifié par inspection, pas à l'exécution).
- **Migration depuis la 1.x** : `require-dbt-version` en `>=2.0.0`, connexion en TCP (pas de socket Unix), `docs generate --write-catalog` pour obtenir `catalog.json`.
