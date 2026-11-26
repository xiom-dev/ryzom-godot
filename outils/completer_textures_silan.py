#!/usr/bin/env python3
"""Complete les textures absentes du village depuis construction.bnp.

Usage : python3 outils/completer_textures_silan.py /chemin/construction.bnp
Dependance : Pillow. Le client Ryzom est uniquement lu, jamais modifie.
Les textures deja exportees sont conservees.
"""
import argparse
import io
import json
from pathlib import Path
import struct

from PIL import Image


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    args = parser.parse_args()
    modele = Path(__file__).resolve().parents[1] / "modeles/ge_newbieland_starting_village.gltf"
    gltf = json.loads(modele.read_text())
    manquants = {}
    for materiau in gltf["materials"]:
        if "baseColorTexture" in materiau.get("pbrMetallicRoughness", {}):
            continue
        texture = materiau["extras"]["nel_materiau"]["_Textures"][0]
        nom = Path(texture["_FileName"]).stem.lower()
        manquants.setdefault(nom, []).append(materiau)

    index = {}
    with args.archive.open("rb") as archive:
        archive.seek(-4, 2)
        position = struct.unpack("<I", archive.read(4))[0]
        archive.seek(position)
        nombre = struct.unpack("<I", archive.read(4))[0]
        for _ in range(nombre):
            longueur = archive.read(1)[0]
            nom = archive.read(longueur).decode("latin-1")
            taille, position = struct.unpack("<II", archive.read(8))
            if Path(nom).suffix.lower() in (".dds", ".png", ".tga"):
                index[Path(nom).stem.lower()] = (taille, position)
        for nom, materiaux in manquants.items():
            if nom not in index:
                print("ABSENTE de l'archive :", nom)
                continue
            dossier = modele.parent / (modele.stem + "_textures")
            dossier.mkdir(exist_ok=True)
            destination = dossier / (nom + ".png")
            if not destination.exists():
                taille, position = index[nom]
                archive.seek(position)
                with Image.open(io.BytesIO(archive.read(taille))) as image:
                    image.convert("RGBA").save(destination)
            image_id = len(gltf["images"])
            gltf["images"].append({"uri": destination.relative_to(modele.parent).as_posix()})
            texture_id = len(gltf["textures"])
            gltf["textures"].append({"source": image_id})
            for materiau in materiaux:
                materiau["pbrMetallicRoughness"]["baseColorTexture"] = {"index": texture_id}
            print("AJOUT :", nom, "(%d surfaces)" % len(materiaux))
    temporaire = modele.with_suffix(".gltf.tmp")
    temporaire.write_text(json.dumps(gltf, ensure_ascii=False, indent=2) + "\n")
    temporaire.replace(modele)


if __name__ == "__main__":
    main()
