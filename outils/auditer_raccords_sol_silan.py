#!/usr/bin/env python3
"""Mesure les ecarts des bords de patches voisins, sans modifier le terrain.

Compare les anciennes grilles natives (bords apparies un vers un dans un
rayon donne), puis verifie le glTF raccorde sur toutes ses liaisons 1:1/2/4.
Le rendu des textures reste a controler visuellement.
"""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'outils/silan'))
from nel import BNP, read_zone, evaluate


def auditer(client, origine, x=17.0, z=68.0, rayon=200.0):
    archive = BNP(Path(client)/'newbieland_zones.bnp')
    origine = np.asarray(origine)
    bords = defaultdict(list)
    nombre = 0
    for zone in archive.entries:
        for numero, patch in enumerate(read_zone(archive.read(zone))['patches']):
            milieu = np.mean(patch['controls'][:4], axis=0)-origine
            if np.hypot(milieu[0]-x, -milieu[1]-z) > rayon:
                continue
            grille = evaluate(patch['controls'], 8)-origine
            for bord, points in enumerate((grille[:,0], grille[-1,:], grille[::-1,-1], grille[0,::-1])):
                # Cle de rapprochement, pas une soudure ni une correction :
                # les zones compressent leurs points dans des reperes distincts.
                cle = tuple(sorted(tuple(np.round(p*10).astype(int)) for p in (points[0],points[-1])))
                bords[cle].append((zone,numero,bord,points))
            nombre += 1
    mesures = []
    for references in bords.values():
        if len(references) != 2:
            continue
        a,b = references
        q = b[3] if np.linalg.norm(a[3][0]-b[3][0]) < np.linalg.norm(a[3][0]-b[3][-1]) else b[3][::-1]
        ecart = float(np.max(np.linalg.norm(a[3]-q,axis=1)))
        mesures.append((ecart,a[:3],b[:3]))
    mesures.sort(reverse=True)
    return {'centre_godot_xz': [x,z], 'rayon_metres': rayon,
            'patches': nombre, 'raccords_1_vers_1': len(mesures),
            'ecart_max_metres': mesures[0][0] if mesures else None,
            'pires_raccords': mesures[:8],
            'limite': 'Bords apparies 1 vers 1 ; pas les jonctions 1 vers 2/4 ni une validation du rendu GPU.'}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--x',type=float,default=17.0)
    p.add_argument('--z',type=float,default=68.0)
    p.add_argument('--rayon',type=float,default=200.0)
    p.add_argument('--sortie',type=Path)
    args = p.parse_args()
    if args.rayon <= 0:
        p.error('Le rayon doit etre positif')
    monde = json.loads((ROOT/'donnees/silan/monde.json').read_text())
    r = auditer(Path.home()/'.local/share/Ryzom/ryzom_live/data', monde['origine_nel'],
                args.x,args.z,args.rayon)
    r = {'grilles_natives_avant_raccordement':r}
    gltf = ROOT/'modeles/silan/terrain.gltf'
    doc = json.loads(gltf.read_text())
    if doc.get('extras',{}).get('raccords_silan'):
        from raccords_terrain import lire_tableaux,verifier
        archive = BNP(Path.home()/'.local/share/Ryzom/ryzom_live/data/newbieland_zones.bnp')
        zones = [read_zone(archive.read(m['name'])) for m in doc['meshes']]
        tableaux = lire_tableaux(doc,(gltf.parent/doc['buffers'][0]['uri']).read_bytes())
        bords = [m['extras']['raccords_silan']['bords_subdivises'] for m in doc['meshes']]
        r['terrain_gltf_actuel_carte_entiere'] = verifier(zones,tableaux,bords,doc['extras']['raccords_silan']['divisions'])
    texte = json.dumps(r,ensure_ascii=False,indent=2)+'\n'
    if args.sortie:
        args.sortie.write_text(texte)
    print(texte,end='')


if __name__ == '__main__':
    main()
