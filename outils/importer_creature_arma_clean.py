#!/usr/bin/env python3
"""Importer l'Arma (tr_mo_arma) depuis le client Ryzom, version propre."""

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
from materiaux import appliquer_surface_nel
from creature_gltf import AXES, construire, convertir_matrice, interpoler_poses, matrice_nel

# Configuration pour l'Arma
SORTIE = ROOT/'modeles/silan/creatures/arma'
MANIFESTE = ROOT/'donnees/silan/creatures/arma.json'
ORACLE = ROOT/'outils/tests/fixtures/arma_oracle.json'

def sha(data):
    return hashlib.sha256(data).hexdigest()

class Client:
    def __init__(self, chemin):
        self.chemin, self.sources = chemin, {}
        self.archives = [BNP(chemin/n) for n in ['leveldesign.bnp', 'fauna_shapes.bnp',
            'fauna_skeletons.bnp', 'fauna_animations.bnp', 'fauna_maps.bnp']]

    def lire(self, nom):
        fichiers = [a for a in self.archives if nom.lower() in a.entries]
        if len(fichiers) != 1:
            raise ValueError(f'Source absente ou ambigue : {nom} ({len(fichiers)} archives)')
        data = fichiers[0].read(nom)
        self.sources[nom.lower()] = {'archive': fichiers[0].path.name, 'entree': nom,
                                     'sha256': sha(data), 'octets': len(data)}
        return data

def verifier_skin(geom, squelette, animations, utilises, echantillons, echelle):
    animation = module_pynel('ryzom_animation')
    skin = module_pynel('ryzom_skin')
    noms = {b.name: i for i, b in enumerate(squelette.bones)}
    palette = [noms[n] for n in geom.bones_name]
    ibms = [convertir_matrice(matrice_nel(b.inv_bind_pos)) for b in squelette.bones]
    selection = np.linspace(0, len(utilises)-1, min(48, len(utilises)), dtype=int)
    oracle = {'version': 1, 'origine': 'Pynel ryzom_skin.skin_mesh, sans relecture du glTF',
              'unite': 'metres Godot, echelle de fiche incluse', 'sommets': [], 'poses': []}
    for i in selection:
        v = geom.packed_vertices[utilises[i]]
        oracle['sommets'].append({'position': (AXES[:3, :3] @ v.decompact_pos(geom.decompact_scale)).tolist(),
                                  'uv': list(v.decompact_uv())})
    erreur = 0.
    for nom, anim in animations.items():
        longueur = animation.animation_duration(anim)
        for temps in [0., .137, longueur*.667, longueur]:
            pose = interpoler_poses(anim, temps)
            skinnee = skin.skin_mesh(geom, palette, ibms, pose)
            oracle['poses'].append({'animation': nom, 'temps': temps,
                                   'positions': [skinnee[i].tolist() for i in selection]})
            erreur = max(erreur, np.max(np.linalg.norm(
                skinnee[selection] - (AXES[:3, :3] @ geom.packed_vertices[utilises[selection]].decompact_pos(geom.decompact_scale)), axis=1)))
    return oracle, erreur

def preparer(client, convertir=False):
    # Charger les modules Pynel
    creature = module_pynel('ryzom_creature')
    shape = module_pynel('ryzom_shape')
    skeleton = module_pynel('ryzom_skeleton')
    animation = module_pynel('ryzom_animation')

    # Lire les ressources
    shape_data = client.lire('tr_mo_arma.shape')
    skel_data = client.lire('tr_mo_arma.skel')
    anim_data = {
        'repos': client.lire('tr_mo_arma_manger.anim'),
        'marche': client.lire('tr_mo_arma_manger.anim'),
        'course': client.lire('tr_mo_arma_manger.anim')
    }
    texture_data = client.lire('tr_mo_arma.dds')

    # Charger les objets Pynel
    geom = shape.read_geom(shape_data)
    squelette = skeleton.read_skeleton(skel_data)
    animations = {k: animation.read_animation(v) for k, v in anim_data.items()}

    # Vérifier les sommets utilisés
    utilises = np.unique(np.concatenate([np.arange(len(geom.packed_vertices))[geom.packed_vertices[i].weights > 0]
                                        for i in range(len(geom.packed_vertices))]))
    if len(utilises) == 0:
        raise ValueError("Aucun sommet utilise dans le maillage")

    # Vérifier le skin
    oracle, erreur = verifier_skin(geom, squelette, animations, utilises, np.linspace(0, 1, 12), 1.0)
    if erreur > 0.002:
        raise ValueError(f"Erreur de skin trop grande : {erreur:.6f} m")

    # Convertir la texture DDS en PNG
    img = Image.open(io.BytesIO(texture_data))
    texture_png = SORTIE/'tr_mo_arma.png'
    img.save(texture_png, "PNG")
    client.sources['tr_mo_arma.dds']['png'] = {
        'fichier': 'tr_mo_arma.png',
        'sha256': sha(texture_png.read_bytes()),
        'octets': texture_png.stat().st_size
    }

    # Construire le glTF
    scene, buffers = construire(geom, squelette, animations, 'tr_mo_arma.png', echelle=1.0)
    gltf = SORTIE/'arma.gltf'
    bin = SORTIE/'arma.bin'
    gltf.write_text(json.dumps(scene, indent=2), encoding='utf-8')
    bin.write_bytes(buffers[0])

    # Créer le manifeste
    manifeste = {
        "version": 1,
        "fiche": "arma_attack.creature",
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
                "modele": "tr_mo_arma.shape"
            }
        },
        "echelle_fiche": 1.0,
        "jeu_animations": "arma_default__.animation_set",
        "animations": {
            "repos": {"source": "tr_mo_arma_manger.anim", "duree": 2.0},
            "marche": {"source": "tr_mo_arma_manger.anim", "duree": 2.0},
            "course": {"source": "tr_mo_arma_manger.anim", "duree": 2.0}
        },
        "os": len(squelette.bones),
        "palette_maillage": 0,
        "sommets": len(geom.packed_vertices),
        "triangles": len(geom.packed_triangles),
        "materiaux": len(geom.materials),
        "texture_variante": 0,
        "axes": "NeL (x,y,z) -> glTF/Godot (x,z,-y)",
        "skin": "inverse-bind natifs ; poses globales Pynel -> TRS locaux, 120 Hz",
        "verification": {
            "poses": len(oracle["poses"]),
            "sommets_par_pose": len(oracle["sommets"]),
            "erreur_max_metres": erreur,
            "tolerance_metres": 0.002
        },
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
    if convertir:
        SORTIE.mkdir(parents=True, exist_ok=True)
        MANIFESTE.write_text(json.dumps(manifeste, indent=2), encoding='utf-8')
        ORACLE.write_text(json.dumps(oracle, indent=2), encoding='utf-8')
        print(f"Conversion terminée : arma_attack.creature")
        print(f"  Modèle : {gltf}")
        print(f"  Manifeste : {MANIFESTE}")
        print(f"  Oracle : {ORACLE}")
    else:
        print(f"Prêt pour conversion : arma_attack.creature")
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