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

Sans option, mise écrit le `uv.lock` d'un outil `pipx:` pour toutes les versions de Python que le paquet accepte (3.10, 3.11, PyPy…), et l'installation prend le Python présent. L'option `python = "3.12"` donne à l'outil un Python privé et fige `requires-python = "==3.12.*"` : le graphe est plus court et ne dépend plus du profil. Le lock fige les paquets Python, pas le binaire de l'interpréteur privé (micro-version choisie à l'installation). Appliqué à semgrep 1.189.0 (1 948 → 1 005 lignes) et à dbt-postgres 1.11.0 (1 929 → 878 lignes).

## dbt (module `data`)

`"pipx:dbt-postgres" = { version = "1.11.0", python = "3.12", expose = ["dbt-core"] }` : `expose` met sur le `PATH` l'exécutable `dbt`, qui vient de dbt-core (dbt-postgres n'en a pas). Le graphe résout **dbt-core 1.12.0** : toutes les versions 1.12.1 à 1.12.8 dépendent de `dbt-core-experimental-parser`, publié seulement en sdist dont le build télécharge un binaire. mise refuse un graphe sans wheel (`Python graph locks require wheels`), et ce téléchargement échapperait au lock. dbt-core 1.12.0 tire ce parser en version alpha 2.0.0a4, la dernière publiée avec des wheels (épinglée par hash). Orilue installe encore dbt-core 1.12.8 par son `requirements.txt` : l'aligner sur ce profil est la tranche suivante de PLT-925.
