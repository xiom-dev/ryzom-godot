#!/usr/bin/env bash
# Recree les trois archives de la demo Silan (exporter_demo.py) puis met a
# jour page.html de xiom.be/ryzom-godot : date du jour et taille de chaque
# archive. Il reste ensuite a verser page.html et les trois .zip.
#   bash ~/jeu/ryzom/ryzom-godot/outils/preparer_page_silan.sh
set -euo pipefail

python3 /home/ludo/jeu/ryzom/ryzom-godot/outils/exporter_demo.py && python3 - <<'PY'
from pathlib import Path
from datetime import datetime
import re

dossier = Path("/home/ludo/jeu/ryzom/xiom-dev/site-domaine/ryzom-godot")
page = dossier / "page.html"
texte = page.read_text(encoding="utf-8")
date = datetime.now().strftime("%d/%m/%Y")
texte, nombre = re.subn(r"(version du )\d{2}/\d{2}/\d{4}",
                       lambda m: m[1] + date, texte)
assert nombre == 1, "Date introuvable dans page.html"

for nom in ("Silan-windows.zip", "Silan-linux.zip", "Silan-sources.zip"):
    taille = (dossier / nom).stat().st_size / 1_000_000
    motif = (r'(<a href="fichier\.php\?f=' + re.escape(nom)
             + r'">.*? · )[\d.,]+ Mo(</span>)')
    texte, nombre = re.subn(
        motif, lambda m: f"{m[1]}{taille:.1f} Mo{m[2]}", texte)
    assert nombre == 1, f"Lien introuvable : {nom}"

page.write_text(texte, encoding="utf-8")
print("Trois archives prêtes et page.html actualisée dans :", dossier)
PY
