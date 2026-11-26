# Tenues des villageois (scripts/habitants.gd) : la texture de la tenue du
# personnage (Quaternius, CC0), dont seul le tissu vert change de couleur ;
# le cuir, le metal et les coutures restent tels quels.
#
# Pourquoi pas une simple teinte dans Godot ? La couleur d'un materiau
# multiplie l'image : un tissu vert multiplie par du violet devient presque
# noir. Ici on tourne la "roue des couleurs" des seuls pixels verts, comme
# un filtre hue-rotate en CSS limite a une plage de couleurs.
#
# Lance par essai.sh dans Blender (qui fournit numpy) ; ecrit
# modeles/personnage/T_Ranger_<nom>.png et son .import (memes reglages que
# la texture d'origine, Godot complete le reste a l'import).

import os
import bpy
import numpy as np

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOSSIER = os.path.join(ICI, "modeles", "personnage")
SOURCE = "T_Ranger_BaseColor.png"
COTE = 2048                      # Godot la limite deja a 2048 a l'import

# nom -> (teinte visee en degres, facteur de saturation, facteur de clarte)
TENUES = {
    "Ilnor": (322.0, 0.8, 1.05),     # prune, le marchand
    "Oran": (212.0, 0.95, 1.0),      # bleu profond, le chef
}

# Le vert du tissu : teintes autour de 115 degres (mesure sur la texture :
# cuir vers 20-40, tissu vers 80-140).
VERT = 115.0
LARGEUR = 40.0                   # pleine correction a +-40 degres
FONDU = 15.0                     # puis fondu sur 15 degres


def vers_tsv(rgb):
    # RVB -> teinte (0-360), saturation, valeur ; tableaux numpy.
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = rgb.max(axis=-1)
    mn = rgb.min(axis=-1)
    d = mx - mn
    dd = np.where(d > 0, d, 1.0)
    h = np.where(mx == r, ((g - b) / dd) % 6.0,
                 np.where(mx == g, (b - r) / dd + 2.0, (r - g) / dd + 4.0))
    h = np.where(d > 0, h * 60.0, 0.0)
    s = np.where(mx > 0, d / np.where(mx > 0, mx, 1.0), 0.0)
    return h, s, mx


def vers_rvb(h, s, v):
    c = v * s
    hp = (h % 360.0) / 60.0
    x = c * (1.0 - np.abs(hp % 2.0 - 1.0))
    z = np.zeros_like(c)
    i = np.floor(hp).astype(int) % 6
    r = np.choose(i, [c, x, z, z, x, c])
    g = np.choose(i, [x, c, c, x, z, z])
    b = np.choose(i, [z, z, x, c, c, x])
    m = v - c
    return np.stack([r + m, g + m, b + m], axis=-1)


def import_godot(nom_png):
    # Copie des reglages de la texture d'origine (compression VRAM,
    # mipmaps) : sans eux, Godot la croirait faite pour l'interface.
    cible = os.path.join(DOSSIER, nom_png + ".import")
    if os.path.exists(cible):
        return
    with open(os.path.join(DOSSIER, SOURCE + ".import")) as f:
        texte = f.read()
    params = texte[texte.index("[params]"):]
    with open(cible, "w") as f:
        f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n')
        f.write('[deps]\n\nsource_file="res://modeles/personnage/%s"\n\n' % nom_png)
        f.write(params)


image = bpy.data.images.load(os.path.join(DOSSIER, SOURCE))
image.scale(COTE, COTE)
px = np.empty(COTE * COTE * 4, dtype=np.float32)
image.pixels.foreach_get(px)
px = px.reshape(-1, 4)
rgb = px[:, :3].astype(np.float64)
h, s, v = vers_tsv(rgb)

# Poids du tissu : 1 dans le vert franc, 0 hors du vert et dans les gris.
ecart = np.abs((h - VERT + 180.0) % 360.0 - 180.0)
poids = np.clip((LARGEUR + FONDU - ecart) / FONDU, 0.0, 1.0)
poids *= np.clip((s - 0.08) / 0.10, 0.0, 1.0)
print("HABITANTS tissu : %.0f %% des pixels" % (100.0 * (poids > 0.5).mean()))

for nom, (teinte, fs, fv) in TENUES.items():
    # La teinte garde la moitie de ses variations autour du vert.
    neuf = vers_rvb(teinte + (h - VERT) * 0.5, np.clip(s * fs, 0, 1), np.clip(v * fv, 0, 1))
    melange = rgb * (1.0 - poids[:, None]) + neuf * poids[:, None]
    sortie = px.copy()
    sortie[:, :3] = np.clip(melange, 0.0, 1.0)
    nom_png = "T_Ranger_%s.png" % nom
    copie = bpy.data.images.new(nom_png, COTE, COTE, alpha=True)
    copie.pixels.foreach_set(sortie.ravel())
    copie.filepath_raw = os.path.join(DOSSIER, nom_png)
    copie.file_format = "PNG"
    copie.save()
    import_godot(nom_png)
    print("HABITANTS %s : %s" % (nom, copie.filepath_raw))
