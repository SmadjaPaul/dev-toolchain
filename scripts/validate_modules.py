"""Valide les modules mise : uniquement [tools], versions épinglées, aucun outil déclaré deux fois."""

import re
import sys
import tomllib

EXACT = re.compile(r"^\d+(\.\d+){0,3}$")  # 1.2.3 ; 3.12 (python) ; 2026.12.2
ALLOWED_OPTIONS = {"version", "python", "expose"}
seen: dict[str, str] = {}
bad = 0
for path in sys.argv[1:]:
    with open(path, "rb") as fh:
        data = tomllib.load(fh)
    extra = set(data) - {"tools"}
    if extra:
        print(f"FAIL {path} : sections interdites {sorted(extra)}")
        bad += 1
    for tool, spec in data.get("tools", {}).items():
        # Forme table admise si `version` est épinglée et les options en liste blanche
        # (refus de postinstall, uvx_args, etc., qui exécutent du shell ou changent l'index).
        version = spec.get("version") if isinstance(spec, dict) else spec
        if isinstance(spec, dict) and set(spec) - ALLOWED_OPTIONS:
            print(
                f"FAIL {path} : {tool} option non admise {sorted(set(spec) - ALLOWED_OPTIONS)}"
            )
            bad += 1
        if not isinstance(version, str) or not EXACT.match(version):
            print(
                f"FAIL {path} : {tool} doit avoir une version épinglée, trouvé {spec!r}"
            )
            bad += 1
        if tool in seen:
            print(f"FAIL {path} : {tool} déjà déclaré dans {seen[tool]}")
            bad += 1
        seen[tool] = path
sys.exit(1 if bad else 0)
