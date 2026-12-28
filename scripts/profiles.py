"""Profils d'agent : génération et contrôle.

  python3 -I scripts/profiles.py --write   régénère profiles/<nom>.toml et [tools] de mise.toml depuis les modules
  python3 -I scripts/profiles.py           contrôle (hors ligne) : fichiers synchrones, outils dans mise.lock,
                                           chaque profil se résout avec mise sur exactement ses outils.
Sortie : lignes PASS/FAIL ; code 1 si un contrôle échoue.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLATFORMS = ["linux-x64", "linux-arm64", "macos-arm64"]
bad = 0


def report(status: str, name: str, detail: str) -> None:
    global bad
    print(f"{status} {name} {detail}")
    if status == "FAIL":
        bad = 1


def load(path: Path) -> dict:
    with open(path, "rb") as fh:
        return tomllib.load(fh)


def fmt(value: object) -> str:
    if isinstance(value, dict):
        return "{ " + ", ".join(f"{k} = {fmt(v)}" for k, v in value.items()) + " }"
    return json.dumps(value)


def render(name: str, modules: list[str]) -> tuple[str, dict]:
    tools: dict = {}
    for mod in modules:
        for tool, version in load(ROOT / "modules" / f"{mod}.toml").get("tools", {}).items():
            tools[tool] = version
    lines = [
        f"# Profil {name} : GÉNÉRÉ par scripts/profiles.py --write depuis profiles.toml. Ne pas éditer.",
        f"# Modules : {', '.join(modules)}",
        "[tools]",
    ]
    lines += [f"{json.dumps(t)} = {fmt(v)}" for t, v in tools.items()]
    return "\n".join(lines) + "\n", tools


MARK = "# --- GÉNÉRÉ depuis modules/*.toml par scripts/profiles.py --write. Ne rien écrire dessous. ---\n"


def render_root() -> str:
    """mise.toml racine : partie écrite à la main jusqu'à MARK, puis tous les outils à plat."""
    manual, mark, _ = (ROOT / "mise.toml").read_text().partition(MARK)
    if not mark:
        sys.exit("FAIL mise.toml : ligne « GÉNÉRÉ » absente")
    tools: dict = {}
    for path in sorted((ROOT / "modules").glob("*.toml")):
        tools |= load(path).get("tools", {})
    return manual + MARK + "[tools]\n" + "".join(f"{json.dumps(t)} = {fmt(v)}\n" for t, v in sorted(tools.items()))


profiles: dict[str, list[str]] = load(ROOT / "profiles.toml")["profiles"]

if "--write" in sys.argv:
    (ROOT / "profiles").mkdir(exist_ok=True)
    for stale in (ROOT / "profiles").glob("*.toml"):
        if stale.stem not in profiles:
            stale.unlink()
    for name, modules in profiles.items():
        (ROOT / "profiles" / f"{name}.toml").write_text(render(name, modules)[0])
    (ROOT / "mise.toml").write_text(render_root())
    print(f"écrit {len(profiles)} profils et mise.toml")
    sys.exit(0)

if (ROOT / "mise.toml").read_text() != render_root():
    report("FAIL", "racine", "mise.toml désynchronisé des modules : python3 -I scripts/profiles.py --write")
else:
    report("PASS", "racine", "mise.toml suit les modules")

locked = set(load(ROOT / "mise.lock").get("tools", {}))
on_disk = {p.stem for p in (ROOT / "profiles").glob("*.toml")}
if on_disk != set(profiles):
    report("FAIL", "profils-fichiers", f"profiles/ et profiles.toml diffèrent : {sorted(on_disk ^ set(profiles))}")

for name, modules in profiles.items():
    missing_mod = [m for m in modules if not (ROOT / "modules" / f"{m}.toml").is_file()]
    if missing_mod:
        report("FAIL", f"profil-{name}", f"module inconnu : {missing_mod}")
        continue
    text, tools = render(name, modules)
    path = ROOT / "profiles" / f"{name}.toml"
    if not path.is_file() or path.read_text() != text:
        report("FAIL", f"profil-{name}", "fichier absent ou désynchronisé : python3 -I scripts/profiles.py --write")
        continue
    unlocked = set(tools) - locked
    if unlocked:
        report("FAIL", f"profil-{name}", f"hors mise.lock : {sorted(unlocked)}")
        continue
    # Résolution réelle comme un consommateur : un seul include, le lock copié.
    with tempfile.TemporaryDirectory() as tmp:
        tmpdir = Path(tmp)
        (tmpdir / "mise.toml").write_text(
            f'include = ["profiles/{name}.toml"]\n[settings]\nlockfile = true\n'
            f"lockfile_platforms = {json.dumps(PLATFORMS)}\n"
        )
        shutil.copy(ROOT / "mise.lock", tmpdir / "mise.lock")
        shutil.copytree(ROOT / "profiles", tmpdir / "profiles")
        env = {
            **os.environ,
            "MISE_TRUSTED_CONFIG_PATHS": tmp,
            "MISE_AUTO_INSTALL": "false",
            "MISE_CEILING_PATHS": str(tmpdir.parent),
        }
        res = subprocess.run(
            ["mise", "ls", "--current", "--json"], cwd=tmp, env=env, capture_output=True, text=True
        )
        if res.returncode != 0:
            report("FAIL", f"profil-{name}", f"mise ls échoue : {res.stderr.strip()[:200]}")
            continue
        got = set(json.loads(res.stdout))
    if got != set(tools):
        report("FAIL", f"profil-{name}", f"résolu {sorted(got ^ set(tools))} en écart")
    else:
        report("PASS", f"profil-{name}", f"{len(tools)} outils ({', '.join(modules)})")

# Un outil pipx verrouillé ne s'installe qu'avec un uv récent : le profil doit le fournir, pas la machine.
PIPX = {t for t, v in load(ROOT / "mise.lock")["tools"].items() if any("uv" in entry for entry in v)}
for name, modules in profiles.items():
    tools = render(name, modules)[1]
    if PIPX & set(tools) and "uv" not in tools:
        report("FAIL", f"uv-{name}", f"module python (uv) requis par {sorted(PIPX & set(tools))}")

# Aucun dépôt ne compile de Rust : le module rust reste disponible, mais aucun profil ne le porte.
for name, modules in profiles.items():
    if "rust" in modules:
        report("FAIL", f"rust-{name}", "rust n'entre dans aucun profil")

sys.exit(bad)
