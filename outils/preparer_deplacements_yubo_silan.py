#!/usr/bin/env python3
"""Lit les pistes de deplacement natives du Yubo ; --convertir ecrit le JSON.

Les clips du glTF sont joues sur place. La piste d'instance « pos » du
fichier NeL, distincte des pistes des os, fournit leur vitesse de reference.
Cette extraction ne definit ni IA serveur, ni population, ni placement.
"""
import argparse
import hashlib
import json
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'outils/silan'))
from environnement import module_pynel
from nel import BNP

MANIFESTE = ROOT/'donnees/silan/creatures/chdfa1.json'
SORTIE = ROOT/'donnees/silan/deplacements_yubo.json'


def extraire(client, manifeste=MANIFESTE):
    fiche = json.loads(manifeste.read_text())
    lecteur = module_pynel('ryzom_animation')
    archive = BNP(client/'fauna_animations.bnp')
    resultat = {'version': 1, 'fiche': fiche['fiche'], 'scene': fiche['scene'],
                'echelle_graphique': fiche['echelle_fiche'],
                'avant_modele_godot': [0, 0, 1], 'animations': {},
                'limite': 'Vitesses des clips, sans comportement ni placement serveur'}
    for nom in ['marche', 'course']:
        reference = fiche['animations'][nom]['source']
        data = archive.read(reference)
        sha = hashlib.sha256(data).hexdigest()
        if sha != fiche['sources'][reference.lower()]['sha256']:
            raise ValueError(f'Animation differente de celle du modele valide : {reference}')
        animation = lecteur.parse_animation(data)
        duree = lecteur.animation_duration(animation)
        piste = animation.tracks[animation.id_by_name['pos']]
        debut, fin = (lecteur.evaluate_track(piste, t) for t in [0, duree])
        deplacement = np.array([fin.x-debut.x, fin.y-debut.y, fin.z-debut.z])
        if duree <= 0 or deplacement[1] >= 0:
            raise ValueError('Duree ou axe avant natif inattendu')
        vitesse = float(np.linalg.norm(deplacement[:2])/duree*fiche['echelle_fiche'])
        resultat['animations'][nom] = {'archive': archive.path.name, 'entree': reference,
            'sha256': sha, 'piste': 'pos', 'duree': duree,
            'deplacement_cycle_nel': deplacement.tolist(), 'vitesse_m_s': vitesse}
    return resultat


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--client', type=Path, default=Path.home()/'.local/share/Ryzom/ryzom_live/data')
    p.add_argument('--convertir', action='store_true')
    p.add_argument('--fiche', type=Path, default=MANIFESTE)
    p.add_argument('--sortie', type=Path, default=SORTIE)
    args = p.parse_args()
    resultat = extraire(args.client, args.fiche)
    for nom, clip in resultat['animations'].items():
        print(f"{resultat['fiche']} {nom} : {clip['vitesse_m_s']:.6f} m/s")
    if args.convertir:
        args.sortie.write_text(json.dumps(resultat, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
        print('Vitesses ecrites :', args.sortie)
    else:
        print('Lecture seule ; ajouter --convertir pour ecrire le JSON.')


if __name__ == '__main__':
    main()
