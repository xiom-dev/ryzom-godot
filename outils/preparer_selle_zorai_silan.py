#!/usr/bin/env python3
"""Animation native de cavalier, sans reconstruire le modele ni ses textures.

Lecture seule par defaut ; --convertir ecrit l'Animation Godot dans le dossier
du Zorai existant. Les mouvements du dragon fournissent le trajet et l'assiette.
"""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np

from importer_creature_silan import ROOT, module_pynel
from creature_gltf import convertir_matrice, decomposer
from nel import BNP

DOSSIER = ROOT/'modeles/silan/personnages/gabarit_zorai'
SORTIE = DOSSIER/'selle_zorai.tres'
SOURCE = 'fy_hom_idle_in0_monture.anim'


def preparer(client):
    fiche = json.loads((ROOT/'donnees/silan/personnage_reference.json').read_text())
    doc = json.loads((DOSSIER/'gabarit_zorai.gltf').read_text())
    sources = {
        'zo_hom_skel.skel': BNP(client/'characters_skeletons.bnp').read('zo_hom_skel.skel'),
        SOURCE: BNP(client/'characters_animations.bnp').read(SOURCE)}
    if hashlib.sha256(sources['zo_hom_skel.skel']).hexdigest() != fiche['sources']['zo_hom_skel.skel']['sha256']:
        raise ValueError('Squelette different du modele valide')
    shape, anim = (module_pynel(n) for n in ['ryzom_shape', 'ryzom_animation'])
    squelette = shape.parse_shape(sources['zo_hom_skel.skel']).value
    clip = anim.parse_animation(sources[SOURCE])
    duree = anim.animation_duration(clip)
    temps = np.linspace(0., duree, round(duree*120)+1)
    noms = [doc['nodes'][i]['name'] for i in doc['skins'][0]['joints']]
    frames = []
    for t in temps:
        mondes = anim.evaluate_all_bone_world_matrices(squelette, clip, float(t))
        frames.append([decomposer(convertir_matrice(np.asarray(mondes[n]))) for n in noms])
    lignes = ['[gd_resource type="Animation" format=3]',
        '; Ryzom / Nevrax / Winch Gate Properties, CC BY-SA 3.0.',
        '; Poses natives de monture ; trajet fourni par le dragon. Echantillonnage 120 Hz.']
    for n, data in sources.items():
        lignes.append('; Source '+n+' SHA-256 '+hashlib.sha256(data).hexdigest())
    lignes += ['', '[resource]', 'resource_name = "selle"', f'length = {duree}', 'loop_mode = 1']
    for i, nom in enumerate(noms):
        for j, genre in enumerate(['position_3d', 'rotation_3d', 'scale_3d']):
            valeurs = np.array([f[i][j] for f in frames])
            if j == 1:
                for k in range(1, len(valeurs)):
                    if valeurs[k-1]@valeurs[k] < 0.: valeurs[k] *= -1
            if not np.isfinite(valeurs).all():
                raise ValueError('Pose native non finie')
            keys = np.c_[temps, np.ones(len(temps)), valeurs].astype(np.float32).ravel()
            index = i*3+j
            p = f'tracks/{index}/'
            lignes += [p+'type = "'+genre+'"', p+'imported = false', p+'enabled = true',
                p+'path = NodePath("GabaritZorai/Skeleton3D:'+nom+'")',
                p+'interp = 1', p+'loop_wrap = true',
                p+'keys = PackedFloat32Array('+', '.join(format(float(v), '.9g') for v in keys)+')']
    # Effacer les translations d'instance de la nage/course precedente.
    p = f'tracks/{len(noms)*3}/'
    lignes += [p+'type = "position_3d"', p+'path = NodePath("GabaritZorai")',
        p+'keys = PackedFloat32Array(0, 1, 0, 0, 0)']
    return '\n'.join(lignes)+'\n', len(noms), duree


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--client', type=Path, default=Path.home()/'.local/share/Ryzom/ryzom_live/data')
    parser.add_argument('--convertir', action='store_true')
    args = parser.parse_args()
    texte, os, duree = preparer(args.client)
    if args.convertir:
        SORTIE.write_text(texte)
    print(f'SELLE ZORAI : {os} os, {duree:.3f} s ; '+('ecrite' if args.convertir else 'lecture seule'))


if __name__ == '__main__':
    main()
