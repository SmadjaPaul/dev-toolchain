# dev-toolchain — point d'entrée agent

Source unique des outils de développement (mise) pour le Mac de Paul, les workers du cluster et Optio : un module par domaine et un `mise.lock` pour `linux-x64`, `linux-arm64` et `macos-arm64`. Ce dépôt ne contient ni secret, ni configuration de machine, ni dotfile.

Domaine : `identite` ; aucun produit servi (voir `taxonomy.yaml` d'Atlas).

## Prendre un ticket

Les tickets Linear passent par le skill `harness-core:take-ticket` de
[agent-harness](https://github.com/SmadjaPaul/agent-harness). Charger le contexte Atlas avec
`python3 scripts/ticket_context.py --domain identite` depuis
[Atlas](https://github.com/SmadjaPaul/Atlas), puis revenir ici. Les règles communes
(worktree depuis `origin/main`, une branche `claude/<sujet>` et une PR par ticket, commits en
français, aucun secret, politique de merge) vivent dans le `CLAUDE.md` du harness ; elles ne
sont pas répétées ici.

## Commandes

- Contrôle statique complet : `bash scripts/check.sh` (aussi lancé par `.github/workflows/ci.yml`, check requis `ci`).
- Régénérer le lock : `mise run lock` (nécessite le réseau ; commiter `mise.lock`).
- Dans un worktree : `MISE_TRUSTED_CONFIG_PATHS="$PWD" MISE_AUTO_INSTALL=false`.

## Carte du dépôt

- `modules/*.toml` : un module par domaine d'outils (cli, qualite, chiffrement, python, python-qualite, node, rust, kube-acces, kube-rendu, kube-gitops, iac, gcp, oracle, cloudflare, doppler, fnox, ci, go, security, data, confort). Uniquement `[tools]`, versions épinglées, aucun outil dans deux modules.
- `profiles.toml` et `profiles/` : profils d'agent (générés, voir README).
- `mise.toml` : `[settings]`, tâches, puis tous les outils à plat (partie générée par `scripts/profiles.py --write`).
- `copier.yml` et `consommateur/` : gabarit posé dans les dépôts qui suivent ce dépôt.
- `mise.lock` : versions, checksums et attestations par plateforme.
- `scripts/` : contrôles hors ligne.

## Règles propres au dépôt

- `include` de mise accepte `[tools]`, `[env]`, `[vars]`, `[hooks]` et `[bootstrap]` ; il refuse `[tasks]` et `[settings]`. Chaque consommateur définit donc ses propres réglages et tâches.
- Changer une version : dans `modules/*.toml` seulement, puis `python3 -I scripts/profiles.py --write` et `mise run lock`.
- Un dépôt suit un tag par copier et Renovate (README, « Brancher un dépôt ») ; son `.config/mise/config.toml` cite le SHA complet du tag. L'image CI et le Mac épinglent un SHA complet. Personne ne suit une branche. Règle : D-2026-12-22-02 (homelab-infra#1126), qui protège aussi les tags `v*` et `main` par des règles GitHub.
- Ne pas renommer `.github/workflows/ci.yml` : le tag vient de `run_number`, qui repartirait à 1. Les nouveaux tags seraient plus bas que les anciens, et plus personne ne recevrait de mise à jour.
- Le lock vérifie les téléchargements, pas les installations présentes : prouver une installation avec un dossier de données vide.
- Les backends `pipx:` et `npm:` (oci-cli, wrangler) sont figés par des fichiers `.mise/locks/` (uv, aube), à commiter avec `mise.lock`. Générer le lock avec uv 0.12.10 ou plus (`mise install uv` d'abord), sinon mise laisse l'entrée sans graphe de dépendances et `mise lock --check` échoue. Pour un nouvel outil `pipx:`, préférer l'option `python = "3.14"` (Python privé, graphe plus court ; voir README).
- Aucun secret ici. Les secrets passent par les tâches des dépôts consommateurs (`secrets = [...]`, fnox).

## Communication

Comptes rendus, handoffs et PR suivent
[STE80](https://github.com/SmadjaPaul/Atlas/blob/main/policies/communication-style.md).
Comptes rendus à Paul en français, conclusion d'abord.
