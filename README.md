# dev-toolchain

Outils de développement partagés (mise) pour le Mac, les workers du cluster et Optio. Voir `AGENTS.md`.

## Modules et profils

- `modules/*.toml` : un module par domaine d'outils (`[tools]`, versions épinglées).
- `profiles.toml` : la liste des profils, chacun une liste de modules.
- `profiles/<nom>.toml` : fichier **généré** (`python3 -I scripts/profiles.py --write`), un `[tools]` à plat. Il est plat parce que mise interdit `include` dans un fichier inclus.
- `mise.lock` (+ `.mise/locks/`) : un seul lock pour tous les modules. Un profil est un sous-ensemble : le consommateur copie ce lock au même SHA, `mise install --locked` n'installe que les outils du profil.

`commun` désigne les cinq modules cli, qualite, chiffrement, python et python-qualite.

| Profil | Modules | Pour |
|---|---|---|
| `agent-leger` | cli, python, node | socle d'agent minimal (8 outils) |
| `agent-base` | commun | agent généraliste |
| `agent-data` | commun, data | data platform (Orilue) |
| `agent-infra` | commun, kube-acces, kube-rendu, kube-gitops, iac, doppler, fnox, ci, gcp, oracle, node, cloudflare, security | cluster, IaC, cloud |
| `agent-go` | commun, go, security | providers Terraform |
| `agent-check` | commun, security | contrôles d'un dépôt de documentation et de scripts (Atlas) |
| `agent-code` | commun, node, security | dépôt de scripts Python et Node (agent-harness) |
| `agent-web` | commun, node, cloudflare | sites, wrangler |
| `ci` | ci, python, python-qualite | jobs de contrôle CI |
| `dev-mac` | cli, python, node, kube-acces, doppler, confort | poste de travail macOS (13 outils) |

`dev-mac` ne porte que le nécessaire hors dépôt. Les autres outils viennent du profil du dépôt où l'on travaille.
Rust est un module sans profil : aucun dépôt ne compile de Rust (providers en Go), `check.sh` l'impose.
Un profil qui porte un outil `pipx:` porte aussi `python`, pour uv : avec l'uv trop ancien d'une machine, l'installation verrouillée échoue. `check.sh` l'impose.
Ajouter un profil : une ligne dans `profiles.toml`, puis `--write`, puis commiter.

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

## Surcharge semgrep (PLT-1029)

semgrep 1.190.0 borne `wcmatch<9` et laisse `mcp` libre ; or `mcp` 1.29.0 et `wcmatch` 8.5.2 portent des avis OSV (GHSA-5h93-6whr-6q8j, GHSA-84m7-p3x7-pcfv, GHSA-qx49-fqc8-xw99, GHSA-rwrf-2pqf-9j8j, GHSA-w4fh-qvv9-3v23 ; GHSA-53pm-wgxf-c6qf, GHSA-5fhc-4v76-7q52). Le graphe `.mise/locks/pipx-semgrep/*/uv.lock` fige donc `mcp` 1.30.0 et `wcmatch` 13.0.2.

mise ne sait pas porter une surcharge uv : l'option `with` respecte les bornes de semgrep, et un `pyproject.toml` modifié est rejeté. La surcharge est donc dans `uv.lock` seul (`[manifest] overrides`), et `mise lock` en accepte l'empreinte.

- `mise lock --bump pipx:semgrep` supprime la surcharge ; `check.sh` échoue alors (`semgrep-surcharge`). Pour la refaire : ajouter temporairement `[tool.uv] override-dependencies = ["mcp==1.30.0", "wcmatch==13.0.2"]` au `pyproject.toml` du dossier, lancer `uv lock` dans ce dossier, rétablir le `pyproject.toml`, puis `mise lock`.
- Retirer la surcharge quand une version de semgrep accepte `wcmatch` 13 sans elle.

## dbt (module `data`)

`"github:dbt-labs/dbt"` : dbt v2 Core (Apache 2.0), binaire unique des releases GitHub, empreinte dans `mise.lock`. Plus de Python pour dbt.

- **PostgreSQL est un adaptateur expérimental** en v2 : le consommateur pose `DBT_ALLOW_EXPERIMENTAL_ADAPTERS=true`.
- **Pilote** : au premier lancement, dbt télécharge ses pilotes (PostgreSQL ; DuckDB pour `docs generate`) depuis `public.cdn.getdbt.com` (hors `mise.lock`) : le réseau doit l'autoriser.
- **macOS arm64** : ce pilote est mal lié et fait planter dbt. Lancer `bash scripts/dbt-adbc-macos.sh` depuis un clone de dev-toolchain (le profil inclus par `git::` n'apporte pas le script), et le relancer si le cache de dbt est vidé. Le pilote Linux n'a pas ce défaut de symboles (vérifié par inspection, pas à l'exécution).
- **Migration depuis la 1.x** : `require-dbt-version` en `>=2.0.0`, connexion en TCP (pas de socket Unix), `docs generate --write-catalog` pour obtenir `catalog.json`.
