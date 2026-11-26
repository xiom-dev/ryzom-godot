#!/usr/bin/env python3
"""Examine les primitives de reference sans modifier les placements du jeu.

Les propositions restent dans collaboration/recherche-placements/. Un depot
de reference ne prouve pas a lui seul qu'il reproduit le Silan du client actuel.
"""
import argparse
from collections import Counter
import json
from pathlib import Path
from xml.etree.ElementTree import ParseError

from importer_placements_silan import ROOT, importer


def analyser(dossier, catalogue, monde):
    dossier = Path(dossier)
    if not dossier.is_dir():
        raise ValueError('Dossier des primitives absent : ' + str(dossier))
    fichiers = sorted(dossier.rglob('*.primitive'))
    if not fichiers:
        raise ValueError('Aucun fichier .primitive dans ' + str(dossier))
    origine = monde['origine_nel']
    xmin = min(z['min'][0] for z in monde['zones'])
    xmax = max(z['max'][0] for z in monde['zones'])
    zmin = min(z['min'][2] for z in monde['zones'])
    zmax = max(z['max'][2] for z in monde['zones'])
    propositions, exclus, erreurs, bilans = [], [], [], []
    for fichier in fichiers:
        try:
            contenu = importer([fichier], catalogue)
        except (ValueError, OSError, ParseError) as erreur:
            erreurs.append({'fichier': str(fichier), 'erreur': str(erreur)})
            continue
        for placement in contenu['placements']:
            position = placement['position_nel']
            x = position[0] - origine[0]
            z = -(position[1] - origine[1])
            # L'emprise rectangulaire est un premier filtre ; elle ne
            # remplace pas une requete sur les collisions du terrain.
            placement['controle_emprise'] = {
                'position_godot': [x, position[2] - origine[2], z],
                'dans_rectangle_carte': xmin <= x <= xmax and zmin <= z <= zmax,
                'distance_origine_camp_metres': (x*x + z*z)**0.5,
            }
        propositions.extend(contenu['placements'])
        exclus.extend(contenu['exclus'])
        bilans.append({'fichier': str(fichier), 'objets_resolus': len(contenu['placements']),
                       'entrees_exclues': len(contenu['exclus'])})
    inconnus = Counter(str(e.get('sheet', '')) for e in exclus)
    return {
        'version': 1,
        'statut': 'propositions a examiner, non activees dans le jeu',
        'dossier_source': str(dossier.resolve()),
        'fichiers_examines': len(fichiers),
        'objets_resolus': len(propositions),
        'objets_dans_rectangle_carte': sum(p['controle_emprise']['dans_rectangle_carte'] for p in propositions),
        'par_modele': dict(Counter(p['modele'] for p in propositions)),
        'sheets_exclues': dict(inconnus.most_common()),
        'fichiers': bilans,
        'erreurs': erreurs,
        'placements': propositions,
        'exclus': exclus,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dossier', nargs='?', type=Path,
                        default=ROOT/'collaboration/ryzomcore_leveldesign/primitives/newbieland')
    parser.add_argument('--sortie', type=Path,
                        default=ROOT/'collaboration/recherche-placements/rapport.json')
    args = parser.parse_args()
    catalogue = json.loads((ROOT/'donnees/silan/catalogue_camp.json').read_text())
    monde = json.loads((ROOT/'donnees/silan/monde.json').read_text())
    try:
        rapport = analyser(args.dossier, catalogue, monde)
    except ValueError as erreur:
        raise SystemExit(str(erreur))
    args.sortie.parent.mkdir(parents=True, exist_ok=True)
    args.sortie.write_text(json.dumps(rapport, ensure_ascii=False, indent=2) + '\n')
    print('%d primitives examinees ; %d objets statiques resolus ; %d dans le rectangle de la carte' % (
        rapport['fichiers_examines'], rapport['objets_resolus'], rapport['objets_dans_rectangle_carte']))
    for modele, nombre in rapport['par_modele'].items():
        print(' ', modele, ':', nombre)
    if rapport['erreurs']:
        print('%d fichiers non analyses : consulter le rapport.' % len(rapport['erreurs']))
    print('Rapport :', args.sortie)
    print('Aucun placement du jeu cree ou modifie.')


if __name__ == '__main__':
    main()
