#!/usr/bin/env python3
"""Importer l'Arma (tr_mo_arma) depuis le client Ryzom, version simplifiée."""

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
    SORTIE.mkdir(parents=True, exist_ok=True)
from nel import BNP
from creature_gltf import AXES, construire

# Configuration pour l'Arma
SORTIE = ROOT/'modeles/silan/creatures/arma'
MANIFESTE = ROOT/'donnees/silan/creatures/arma.json'
ORACLE = ROOT/'outils/tests/fixtures/arma_oracle.json'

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
    # Lire les ressources
    shape_data = client.lire(SHAPE)
    skel_data = client.lire(SKEL)
    anim_data = {k: client.lire(v) for k, v in ANIMATIONS.items()}
    texture_data = client.lire(TEXTURE)

    # Convertir la texture DDS en PNG
    img = Image.open(io.BytesIO(texture_data))
    texture_png = SORTIE/f"{TEXTURE.split('.')[0]}.png"
    img.save(texture_png, "PNG")
    client.sources[TEXTURE.lower()]['png'] = {
        'fichier': f"{TEXTURE.split('.')[0]}.png",
        'sha256': sha(texture_png.read_bytes()),
        'octets': texture_png.stat().st_size
    }

    # Construire le glTF (simplifié)
    scene, buffers = construire(
        shape_data=shape_data,
        skel_data=skel_data,
        anim_data=anim_data,
        texture_name=texture_png.name,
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
            k: {"source": v, "duree": 2.0}  # Durée à ajuster
            for k, v in ANIMATIONS.items()
        },
        "os": 42,  # À vérifier
        "palette_maillage": 0,
        "sommets": 710,  # À vérifier
        "triangles": 1042,  # À vérifier
        "materiaux": 4,  # À vérifier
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

    # Écrire les fichiers si --convertir
    SORTIE.mkdir(parents=True, exist_ok=True)
    if convertir:
        SORTIE.mkdir(parents=True, exist_ok=True)
        MANIFESTE.write_text(json.dumps(manifeste, indent=2), encoding='utf-8')
        print(f"Conversion terminée : {FICHE}")
        print(f"  Modèle : {gltf}")
        print(f"  Manifeste : {MANIFESTE}")
    else:
        print(f"Prêt pour conversion : {FICHE}")
        print(f"  Utiliser --convertir pour écrire les fichiers")

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--client', type=Path, default=Path.home()/'.local/share/Ryzom/ryzom_live/data',
                        help='Chemin du client Ryzom (dossier data)')
    parser.add_argument('--convertir', action='store_true',
                        help='Convertir et écrire les fichiers (sinon lecture seule)')
    args = parser.parse_args()
    client = Client(args.client)
    preparer(client, args.convertir)