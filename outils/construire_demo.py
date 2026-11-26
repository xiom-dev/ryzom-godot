#!/usr/bin/env python3
"""Reconstruit les trois archives de Silan puis actualise page.html.

Usage depuis n'importe quel dossier : python3 /chemin/du/projet/outils/construire_demo.py
"""
from datetime import datetime
from pathlib import Path
import re
import subprocess
import sys

from exporter_demo import DESTINATION_ARCHIVES

ARCHIVES = ("Silan-windows.zip", "Silan-linux.zip", "Silan-sources.zip")


def actualiser_page(dossier):
    page = dossier / "page.html"
    texte = page.read_text(encoding="utf-8")
    date = datetime.now().strftime("%d/%m/%Y")
    texte, nombre = re.subn(
        r"(version du )\d{2}/\d{2}/\d{4}", lambda m: m[1] + date, texte)
    if nombre != 1:
        raise ValueError("Date introuvable ou répétée dans page.html")

    for nom in ARCHIVES:
        taille = (dossier / nom).stat().st_size / 1_000_000
        motif = (r'(<a href="fichier\.php\?f=' + re.escape(nom)
                 + r'">.*? · )[\d.,]+ Mo(</span>)')
        texte, nombre = re.subn(
            motif, lambda m: f"{m[1]}{taille:.1f} Mo{m[2]}", texte)
        if nombre != 1:
            raise ValueError(f"Lien introuvable ou répété dans page.html : {nom}")

    # N'ecrire qu'apres verification de la date et des trois archives.
    page.write_text(texte, encoding="utf-8")


def main():
    exporteur = Path(__file__).with_name("exporter_demo.py")
    subprocess.run([sys.executable, str(exporteur)],
                   cwd=exporteur.parent.parent, check=True)
    actualiser_page(DESTINATION_ARCHIVES)
    print("\nConstruction terminée. Les quatre fichiers à verser sont dans :")
    print(DESTINATION_ARCHIVES)
    for nom in (*ARCHIVES, "page.html"):
        print("  " + nom)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as erreur:
        print("Construction interrompue ; page.html n'a pas été modifiée.", file=sys.stderr)
        sys.exit(erreur.returncode)
    except (OSError, ValueError) as erreur:
        sys.exit(str(erreur))
