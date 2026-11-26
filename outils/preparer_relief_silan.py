#!/usr/bin/env python3
"""Essai 1 du banc d'essai pour Winch Gate : relief des tuiles de roche du sol.

Fabrique une carte de hauteur (niveaux de gris) par tuile de roche de Silan,
a partir de la diffuse elle-meme : les fissures sombres deviennent des creux,
les aretes claires des bosses. Le jeu (sol_detail_silan.gd) assemble ces
hauteurs comme les diffuses, puis en tire la carte de relief du patch.

    python3 outils/preparer_relief_silan.py             # controle, sans ecriture
    python3 outils/preparer_relief_silan.py --convertir

Ecrit modeles/silan/sol_detail/relief_origine/, relief_personnalise/ et
donnees/silan/relief.json. Les diffuses ne sont pas modifiees.
"""
import hashlib
import json
import os
import sys

import numpy as np
from PIL import Image

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOL = os.path.join(ICI, "donnees", "silan", "sol_detail.json")
MANIFESTE = os.path.join(ICI, "donnees", "silan", "relief.json")
DOSSIERS = {"origine": "modeles/silan/sol_detail/relief_origine",
            "personnalisee": "modeles/silan/sol_detail/relief_personnalise"}
# Tuiles de roche de la jungle : les couches de roche des falaises.
FAMILLES = ["crevassejungle"]
# Les formes plus larges qu'un huitieme de tuile sont de l'ombrage peint,
# pas du relief : elles sont retirees (sinon toute la tuile penche).
FLOU_FOND = 1.0 / 8.0
# Leger lissage contre le bruit des pixels (en pixels).
FLOU_GRAIN = 0.8
# Part de la plage de gris utilisee par les hauteurs (centree sur 0,5).
AMPLITUDE = 0.8


def chemin_local(res):
    return os.path.join(ICI, res.replace("res://", ""))


def flou(image, sigma):
    # Gaussian blur through the FFT: wraps around, so the tile stays seamless.
    h, w = image.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    noyau = np.exp(-2.0 * (np.pi ** 2) * (sigma ** 2) * (fx ** 2 + fy ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(image) * noyau))


def hauteur(diffuse):
    rgb = np.asarray(diffuse.convert("RGB"), dtype=np.float64) / 255.0
    lum = rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114
    detail = lum - flou(lum, lum.shape[1] * FLOU_FOND)
    detail = flou(detail, FLOU_GRAIN)
    milieu = np.median(detail)
    ecart = max(abs(np.percentile(detail, 2) - milieu), abs(np.percentile(detail, 98) - milieu), 1e-6)
    h = 0.5 + (detail - milieu) / ecart * (AMPLITUDE / 2.0)
    return Image.fromarray(np.clip(np.round(h * 255.0), 0, 255).astype(np.uint8), "L")


def sha256(chemin):
    with open(chemin, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def main():
    convertir = "--convertir" in sys.argv[1:]
    with open(SOL, encoding="utf-8") as f:
        sol = json.load(f)
    if sol.get("version") != 4:
        sys.exit("sol_detail.json : version 4 attendue, refaire preparer_sol_detail_silan.py")
    entrees = []
    for texture in sol["textures"]:
        if not any(famille in texture["nom"] for famille in FAMILLES):
            continue
        entree = {"numero": texture["numero"], "nom": texture["nom"]}
        for profil, cle in (("origine", "image_origine"), ("personnalisee", "image_personnalisee")):
            source = chemin_local(texture[cle])
            if not os.path.isfile(source):
                sys.exit("Diffuse absente : " + source)
            destination = DOSSIERS[profil] + "/" + texture["nom"] + ".png"
            entree["hauteur_" + profil] = "res://" + destination
            entree["sha256_" + profil] = sha256(source)
            if convertir:
                os.makedirs(os.path.join(ICI, DOSSIERS[profil]), exist_ok=True)
                hauteur(Image.open(source)).save(os.path.join(ICI, destination))
        entrees.append(entree)
    print("%d tuiles de roche (%s)" % (len(entrees), ", ".join(FAMILLES)))
    if not entrees:
        sys.exit("Aucune tuile de roche trouvee")
    if not convertir:
        print("Controle seulement : --convertir pour ecrire")
        return
    document = {"version": 1, "familles": FAMILLES,
                "parametres": {"flou_fond": FLOU_FOND, "flou_grain": FLOU_GRAIN, "amplitude": AMPLITUDE},
                "tuiles": entrees}
    with open(MANIFESTE, "w", encoding="utf-8") as f:
        json.dump(document, f, ensure_ascii=False, indent=1)
    print("Ecrit : %s et %d cartes de hauteur" % (os.path.relpath(MANIFESTE, ICI), 2 * len(entrees)))


if __name__ == "__main__":
    main()
