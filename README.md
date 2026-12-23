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
| `agent-infra` | base, python, kube, iac, doppler, ci, gcp, oracle, node, cloudflare, security | cluster, IaC, cloud |
| `agent-go` | base, python, go, security | providers Terraform |
| `agent-check` | base, python, security | contrôles d'un dépôt de documentation et de scripts (Atlas) |
| `agent-code` | base, python, node, security | dépôt de scripts Python et Node (agent-harness) |
| `agent-web` | base, python, node, cloudflare | sites, wrangler |
| `ci` | ci, python | jobs de contrôle CI |
| `dev-mac` | base, kube, iac, python, node, rust, gcp, oracle, cloudflare, doppler, mac | poste de Paul |

Rust n'est que dans `dev-mac` : aucun dépôt ne compile de Rust (providers en Go), `check.sh` l'impose.
Un profil qui porte un outil `pipx:` porte aussi `python`, pour uv : avec l'uv trop ancien d'une machine, l'installation verrouillée échoue. `check.sh` l'impose.
Ajouter un profil : une ligne dans `profiles.toml`, puis `--write`, puis commiter.

## Poser le Mac

Prérequis : Homebrew, puis `brew install mise` (2026.12.2 ou plus, la version de la CI ; la 2026.11.14 refuse l'attestation de uv). Compter environ 5 Gio libres.

```bash
bash scripts/mac-setup.sh <SHA complet du dernier tag>
```

Le script remplace `~/.config/mise/config.toml`, `mise.lock` et `locks/`, puis lance `mise install --locked`. Il refuse d'écraser un `config.toml` écrit à la main. Activer le shell une fois : `eval "$(mise activate zsh)"` dans `~/.zshrc`. Les applications (casks) et les dotfiles restent hors de ce dépôt.

## Brancher un dépôt

Le gabarit [copier](https://copier.readthedocs.io) de ce dépôt pose le profil, son lock et ses graphes dans `.config/mise/`. Il n'exécute aucune commande.

```bash
uvx copier@9.19.1 copy --data profil=agent-check https://github.com/SmadjaPaul/dev-toolchain.git .
```

1. Retirer de `mise.toml` les outils du profil. mise lit les deux fichiers.
2. Commiter `.copier-answers.yml` et `.config/mise/`. Ne jamais les éditer à la main.
3. Contrôler dans la CI du dépôt : `mise lock --check` (hors ligne), puis `mise install --locked`.
4. Contrôler la provenance : le tag de `_commit` est sur `main` de ce dépôt, et le reposer avec copier dans un dossier vide redonne les mêmes fichiers. Ce contrôle vit dans le dépôt consommateur, jamais dans le gabarit : un faux gabarit pourrait le retirer, ou mentir dans `.copier-answers.yml`.
5. Ajouter à `renovate.json` :

```json
"packageRules": [
  { "matchManagers": ["copier"], "allowedVersions": "/^v1\\.\\d+\\.0$/", "prConcurrentLimit": 0, "prHourlyLimit": 0, "prPriority": 10 },
  { "matchManagers": ["mise"], "matchFileNames": [".config/mise/**"], "enabled": false }
]
```

**Outil propre au dépôt, ou exception de version** : le déclarer dans `mise.toml` avec sa raison en commentaire, puis `mise lock`. Il va dans le `mise.lock` de la racine et passe avant le profil. Les mises à jour du gabarit n'y touchent jamais.

Le profil est copié et non inclus par `git::` : sans réseau ni cache, l'inclusion bloque toute commande mise, même avec les outils installés. Le Mac pose le profil `dev-mac` avec sa propre tâche, au SHA complet du dernier tag.

## Propagation

1. Renovate monte les versions dans ce dépôt seulement. À la main : changer `modules/*.toml`, puis `python3 -I scripts/profiles.py --write` et `mise run lock`.
2. Après la fusion et une CI verte, `main` reçoit un tag `v1.<n>.0`.
3. Renovate ouvre dans chaque dépôt branché une PR vers ce tag : profil, lock et graphes ensemble.

Ordre de fusion : l'image CI (kube-ops), puis les dépôts. L'ordre inverse fonctionne, mais chaque job retélécharge les outils changés. Un correctif de sécurité peut donc passer sans attendre l'image.

Aucune montée n'attend une approbation, un créneau ou une limite de débit. La fusion reste manuelle. Limites : gcloud n'est pas suivi par Renovate ; kubectl est plafonné par la version du cluster ; une montée de dbt fait échouer `check.sh` tant que `scripts/dbt-adbc-macos.sh` n'est pas mis à jour.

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

`bash scripts/check.sh` (hors ligne) : modules, lock sur trois plateformes, profils synchrones et résolubles. `bash scripts/test-copier.sh` (réseau) : pose de chaque profil dans un dépôt vide. PostgreSQL n'est pas fourni par mise : il vient d'un service (CI) ou d'un conteneur.

## Graphes uv : Python privé épinglé

Sans option, mise écrit le `uv.lock` d'un outil `pipx:` pour toutes les versions de Python que le paquet accepte, et l'installation prend le Python du profil. Un outil dont une dépendance n'a pas encore de paquet binaire pour ce Python échoue alors à l'installation. L'option `python = "3.14"` donne à l'outil un Python privé et fige `requires-python = "==3.14.*"` : le graphe est plus court et ne dépend plus du profil. `mise.lock` porte aussi la micro-version et l'empreinte de ce Python privé.

Appliqué à semgrep, oci-cli, ansible-core et yamllint, avec une seule version privée (3.14). À retirer outil par outil quand il s'installe avec le Python du module `python`.

## dbt (module `data`)

`"github:dbt-labs/dbt"` : dbt v2 Core (Apache 2.0), binaire unique des releases GitHub, empreinte dans `mise.lock`. Plus de Python pour dbt.

- **PostgreSQL est un adaptateur expérimental** en v2 : le consommateur pose `DBT_ALLOW_EXPERIMENTAL_ADAPTERS=true`.
- **Pilote** : au premier lancement, dbt télécharge ses pilotes (PostgreSQL ; DuckDB pour `docs generate`) depuis `public.cdn.getdbt.com` (hors `mise.lock`) : le réseau doit l'autoriser.
- **macOS arm64** : ce pilote est mal lié et fait planter dbt. Lancer `bash scripts/dbt-adbc-macos.sh` depuis un clone de dev-toolchain (le profil inclus par `git::` n'apporte pas le script), et le relancer si le cache de dbt est vidé. Le pilote Linux n'a pas ce défaut de symboles (vérifié par inspection, pas à l'exécution).
- **Migration depuis la 1.x** : `require-dbt-version` en `>=2.0.0`, connexion en TCP (pas de socket Unix), `docs generate --write-catalog` pour obtenir `catalog.json`.
