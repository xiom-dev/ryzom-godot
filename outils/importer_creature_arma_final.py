#!/usr/bin/env python3
"""Importer l'Arma (tr_mo_arma) depuis le client Ryzom, version finale."""

import argparse
import hashlib
import io
import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'outils/silan'))
from environnement import module_pynel
from nel import BNP
from creature_gltf import AXES, construire

# Configuration pour l'Arma
SORTIE = ROOT/'modeles/silan/creatures/arma'
MANIFESTE = ROOT/'donnees/silan/creatures/arma.json'

# Ressources de l'Arma
FICHE = "arma_attack.creature"
SHAPE = "tr_mo_arma.shape"
SKEL = "tr_mo_arma.skel"
ANIMATIONS = {
    "repos": "tr_mo_arma_manger.anim",
    "marche": "tr_mo_arma_manger.anim",
    "course": "tr_mo_arma_manger.anim"
}
TEXTURE = "tr_mo_arma.dds"
ECHELLE = 1.0

def sha(data):
    return hashlib.sha256(data).hexdigest()

class Client:
    def __init__(self, chemin):
        self.chemin, self.sources = Path(chemin), {}
        self.archives = {
            'fauna_shapes.bnp': BNP(self.chemin/'fauna_shapes.bnp'),
            'fauna_skeletons.bnp': BNP(self.chemin/'fauna_skeletons.bnp'),
            'fauna_animations.bnp': BNP(self.chemin/'fauna_animations.bnp'),
            'fauna_maps.bnp': BNP(self.chemin/'fauna_maps.bnp')
        }

    def lire(self, nom):
        for archive_name, bnp in self.archives.items():
            if nom.lower() in bnp.entries:
                data = bnp.read(nom)
                self.sources[nom.lower()] = {
                    'archive': archive_name,
                    'entree': nom,
                    'sha256': sha(data),
                    'octets': len(data)
                }
                return data
        raise ValueError(f'Source absente : {nom}')

def preparer(client, convertir=False):
    # Créer le dossier de sortie
    SORTIE.mkdir(parents=True, exist_ok=True)

    # Charger les modules Pynel
    shape = module_pynel('ryzom_shape')
    skeleton = module_pynel('ryzom_skeleton')
    animation = module_pynel('ryzom_animation')

    # Lire les ressources
    shape_data = client.lire(SHAPE)
    skel_data = client.lire(SKEL)
    anim_data = {k: client.lire(v) for k, v in ANIMATIONS.items()}
    texture_data = client.lire(TEXTURE)

    # Convertir en objets Pynel
    geom = shape.read_geom(shape_data)
    squelette = skeleton.read_skeleton(skel_data)
    animations = {k: animation.read_animation(v) for k, v in anim_data.items()}

    # Convertir la texture DDS en PNG
    img = Image.open(io.BytesIO(texture_data))
    texture_png = SORTIE/"tr_mo_arma.png"
    img.save(texture_png, "PNG")
    client.sources[TEXTURE.lower()]['png'] = {
        'fichier': "tr_mo_arma.png",
        'sha256': sha(texture_png.read_bytes()),
        'octets': texture_png.stat().st_size
    }

    # Construire le glTF
    scene, buffers = construire(
        geom=geom,
        squelette=squelette,
        animations=animations,
        texture_name="tr_mo_arma.png",
        echelle=ECHELLE
    )

    gltf = SORTIE/"arma.gltf"
    bin = SORTIE/"arma.bin"
    gltf.write_text(json.dumps(scene, indent=2), encoding='utf-8')
    bin.write_bytes(buffers[0])

    # Créer le manifeste
    manifeste = {
        "version": 1,
        "fiche": FICHE,
        "sheet_id": 20,
        "etat": "converti",
        "scene": "res://modeles/silan/creatures/arma/arma.gltf",
        "sources": client.sources,
        "equipement": {
            "body": {
                "id_item": "arma_light_slashing_chest.item",
                "texture": 0,
                "color": -1,
                "id_bind_point": "",
                "modele": SHAPE
            }
        },
        "echelle_fiche": ECHELLE,
        "jeu_animations": "arma_default__.animation_set",
        "animations": {
            k: {"source": v, "duree": 2.0}
            for k, v in ANIMATIONS.items()
        },
        "os": len(squelette.bones),
        "palette_maillage": 0,
        "sommets": len(geom.packed_vertices),
        "triangles": len(geom.packed_triangles),
        "materiaux": len(geom.materials),
        "texture_variante": 0,
        "axes": "NeL (x,y,z) -> glTF/Godot (x,z,-y)",
        "skin": "inverse-bind natifs ; poses globales Pynel -> TRS locaux, 120 Hz",
        "fichiers": {
            "arma.gltf": {
                "sha256": sha(gltf.read_bytes()),
                "octets": gltf.stat().st_size
            },
            "arma.bin": {
                "sha256": sha(bin.read_bytes()),
                "octets": bin.stat().st_size
            },
            "tr_mo_arma.png": {
                "sha256": sha(texture_png.read_bytes()),
                "octets": texture_png.stat().st_size
            }
        },
        "limites": [
            "Scene isolee, aucun placement de population dans Silan",
            "Trois clips sans IA, combat, son ou effets de pas",
            "Textures natives ; aucune substitution HD pour ce premier controle"
        ],
        "licence_assets": "Ryzom / Nevrax / Winch Gate Properties, CC BY-SA 3.0"
    }

    # Écrire le manifeste
    MANIFESTE.write_text(json.dumps(manifeste, indent=2), encoding='utf-8')
    print(f"Conversion terminée : {FICHE}")
    print(f"  Modèle : {gltf}")
    print(f"  Manifeste : {MANIFESTE}")

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--client', type=Path, default=Path.home()/'.local/share/Ryzom/ryzom_live/data',
                        help='Chemin du client Ryzom (dossier data)')
    parser.add_argument('--convertir', action='store_true',
                        help='Convertir et écrire les fichiers (sinon lecture seule)')
    args = parser.parse_args()
    client = Client(args.client)
    preparer(client, args.convertir)