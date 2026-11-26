#!/usr/bin/env python3
"""Inventory of the building textures of Silan for a future relief test.

Reads the glTF JSON directly (no glTF library). For each material, records
the baseColorTexture image path and its pixel size, the number of primitives
using it and their triangle count (indices accessor count / 3).

Outputs (new files only, nothing existing is modified):
  banc_essai/1b_inventaire_batiments.json  one entry per distinct texture
  banc_essai/1b_planche_textures.png       128x128 thumbnails with labels
"""

import json
import math
from pathlib import Path
from urllib.parse import unquote

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent  # project root (script is in outils/)
SILAN = ROOT / "modeles" / "silan"
BANC = ROOT / "banc_essai"
JSON_OUT = BANC / "1b_inventaire_batiments.json"
PNG_OUT = BANC / "1b_planche_textures.png"

MODELES = [
    "ge_newbieland_starting_village.gltf",
    "newbieland_ma_agora.gltf",
    "newbieland_ma_agora_debris.gltf",
    "ruine_matis.gltf",
    "ruine_matis_1.gltf",
    "ruine_matis_2.gltf",
    "ge_mission_tourgarde.gltf",
]

THUMB = 128        # thumbnail size in px
PAD = 6            # padding around each thumbnail
LABEL_H = 16       # height reserved for the label under a thumbnail
COLS_MAX = 8       # max columns of the sheet
BG = (30, 30, 30)        # sheet background
TILE_BG = (52, 52, 52)   # tile background behind a texture
MISSING_BG = (120, 40, 40)


def inventorier():
    """Parse every model and aggregate usage per texture image URI."""
    textures = {}  # uri -> mutable record
    noms_materiaux = set()
    n_materiaux = 0
    for nom in MODELES:
        with open(SILAN / nom, encoding="utf-8") as f:
            g = json.load(f)
        accessors = g.get("accessors", [])
        images = g.get("images", [])
        textures_gltf = g.get("textures", [])
        materiaux = g.get("materials", [])
        n_materiaux += len(materiaux)
        for mesh in g.get("meshes", []):
            for prim in mesh.get("primitives", []):
                mat_idx = prim.get("material")
                if mat_idx is None:
                    continue
                mat = materiaux[mat_idx]
                bct = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture")
                if bct is None:
                    continue
                tex = textures_gltf[bct["index"]]
                uri = unquote(images[tex["source"]]["uri"])
                mode = prim.get("mode", 4)
                tri = 0
                if mode == 4 and "indices" in prim:
                    tri = accessors[prim["indices"]]["count"] // 3
                rec = textures.setdefault(uri, {
                    "fichier": uri,
                    "modeles": set(),
                    "materiaux": set(),
                    "primitives": 0,
                    "triangles": 0,
                })
                rec["modeles"].add(nom)
                rec["materiaux"].add(mat.get("name", "material_%d" % mat_idx))
                rec["primitives"] += 1
                rec["triangles"] += tri
        for mat in materiaux:
            noms_materiaux.add(mat.get("name", "?"))
    return textures, n_materiaux, noms_materiaux


def taille_image(uri):
    """Pixel size of a texture, (0, 0) if unreadable."""
    try:
        with Image.open(SILAN / uri) as im:
            return im.size
    except Exception:
        return (0, 0)


def planche(entries):
    """Contact sheet: one 128x128 vignette + name per texture."""
    n = len(entries)
    cols = min(COLS_MAX, max(1, math.ceil(math.sqrt(n))))
    rows = max(1, math.ceil(n / cols))
    cell_w = THUMB + 2 * PAD
    cell_h = THUMB + LABEL_H + 2 * PAD
    sheet = np.full((rows * cell_h, cols * cell_w, 3), BG, dtype=np.uint8)
    img = Image.fromarray(sheet, "RGB")
    draw = ImageDraw.Draw(img)
    try:
        font = ImageFont.load_default(12)
    except TypeError:
        font = ImageFont.load_default()
    for i, e in enumerate(entries):
        r, c = divmod(i, cols)
        x0 = c * cell_w + PAD
        y0 = r * cell_h + PAD
        try:
            with Image.open(SILAN / e["fichier"]) as im:
                tile = im.convert("RGBA").resize((THUMB, THUMB), Image.Resampling.LANCZOS)
            fond = Image.new("RGBA", (THUMB, THUMB), TILE_BG + (255,))
            fond.alpha_composite(tile)
            img.paste(fond.convert("RGB"), (x0, y0))
        except Exception:
            img.paste(Image.new("RGB", (THUMB, THUMB), MISSING_BG), (x0, y0))
        label = Path(e["fichier"]).name
        if len(label) > 20:
            label = label[:17] + "..."
        draw.text((x0, y0 + THUMB + 2), label, fill=(230, 230, 230), font=font)
    img.save(PNG_OUT)


def main():
    BANC.mkdir(exist_ok=True)
    textures, n_materiaux, noms_materiaux = inventorier()
    entries = []
    for uri, rec in textures.items():
        w, h = taille_image(uri)
        entries.append({
            "fichier": uri,
            "largeur": w,
            "hauteur": h,
            "modeles": sorted(rec["modeles"]),
            "materiaux": sorted(rec["materiaux"]),
            "primitives": rec["primitives"],
            "triangles": rec["triangles"],
        })
    entries.sort(key=lambda e: (-e["triangles"], e["fichier"]))
    rapport = {
        "modeles": MODELES,
        "nb_modeles": len(MODELES),
        "nb_materiaux": n_materiaux,
        "nb_materiaux_distincts": len(noms_materiaux),
        "nb_textures": len(entries),
        "textures": entries,
    }
    JSON_OUT.write_text(json.dumps(rapport, indent=2, ensure_ascii=False), encoding="utf-8")
    planche(entries)
    print("modeles: %d" % len(MODELES))
    print("materiaux: %d (%d noms distincts)" % (n_materiaux, len(noms_materiaux)))
    print("textures distinctes: %d" % len(entries))
    print("JSON: %s" % JSON_OUT)
    print("PNG: %s" % PNG_OUT)


if __name__ == "__main__":
    main()
