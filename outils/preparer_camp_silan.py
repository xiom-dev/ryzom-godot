#!/usr/bin/env python3
"""Prepare les objets de camp distincts des .ig, sans inventer de placements.

Sans argument : inventaire et verification des alias de sheets (lecture seule).
--convertir : convertir uniquement les modeles ainsi identifies et ecrire
donnees/silan/catalogue_camp.json, sans modifier monde.json ni les scenes.
"""
import argparse
import json
import math
from pathlib import Path
import sys

from importer_silan import CLIENT, ROOT, exporter_modeles
from nel import BNP
from environnement import module_pynel


def appliquer_echelle_modele(chemin):
    """Les BotObjects utilisent setRelativeScale, relatif a l'echelle artiste.

    Le client remplace position/rotation par celles de l'entite. L'echelle
    de fiche/placement reste appliquee par le parent dans le chargeur Godot.
    Source : ryzom/client/src/entity_cl.cpp, SInstanceCL::setScale.
    """
    document = json.loads(chemin.read_text())
    echelle = document['scenes'][0]['extras']['nel_shape']['_DefaultScale']
    if len(echelle) != 3 or not all(math.isfinite(v) and v > 0 for v in echelle):
        raise ValueError('Echelle native invalide : ' + str(chemin))
    attendue = [echelle[0], echelle[2], echelle[1]]
    changement = False
    for node in document['nodes']:
        if 'mesh' in node and node.get('scale', [1, 1, 1]) != attendue:
            node['scale'] = attendue
            changement = True
    if changement:
        chemin.write_text(json.dumps(document))
    return changement


def catalogue(fiches=None):
    archive = BNP(CLIENT / 'leveldesign.bnp')
    ps = module_pynel('ryzom_packed_sheets')
    noms = ps.parse_sheet_id_bin(archive.read('sheet_id.bin'))
    sheets = {nom: identifiant for identifiant, nom in noms.items()}
    packed = ps.parse_creature_packed_sheets((CLIENT / 'creature.packed_sheets').read_bytes())
    alias = {}
    candidats = [nom for nom in sheets if nom.startswith('object_') and (
        'tent' in nom or nom in ('object_campfire.creature', 'object_campfire_out.creature',
            'object_watch_tower.creature', 'object_karavan_device_neutrl_sel.creature'))]
    # Ajout (18/11/2026) : les fiches reliees a une forme 3D par
    # un fichier local fiches_formes.json (categorie shape).
    if fiches is not None:
        for fiche in json.loads(Path(fiches).read_text()):
            if fiche.get('categorie') == 'shape' and fiche['fiche'] in sheets and fiche['fiche'] not in candidats:
                candidats.append(fiche['fiche'])
    for nom in candidats:
        sid = sheets[nom]
        sheet = packed.entries.get(sid)
        if sheet is None:
            raise ValueError('Sheet absente du packed_sheets : ' + nom)
        modele = sheet.body.id_item.lower()
        if not modele.endswith(('.shape', '.ps')):
            raise ValueError('Reference de modele non prise en charge : ' + nom)
        alias[nom] = {'modele': modele, 'sheet_id': sid,
            'echelle_sheet': sheet.scale, 'traversable': sheet.traversable,
            'collision_sheet': {'rayon': sheet.col_radius, 'hauteur': sheet.col_height,
                'longueur': sheet.col_length, 'largeur': sheet.col_width},
            'preuve': {'archive': archive.path.name, 'entree': 'sheet_id.bin',
                'packed_sheets': 'creature.packed_sheets', 'lecteur': 'pynel.ryzom_packed_sheets'},
            'placement': 'non fourni par cette sheet ; consulter les primitives de placement'}
    return {'version': 1, 'description': 'Objets de camp candidats, pas une liste de placements de Silan',
        'lecteur_pynel': str(ps.__file__), 'alias': alias, 'modeles': {}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--convertir', action='store_true')
    parser.add_argument('--fiches', type=Path, help='fiches_formes.json : fiches de plus (categorie shape)')
    args = parser.parse_args()
    resultat = catalogue(args.fiches)
    noms = sorted({a['modele'] for a in resultat['alias'].values() if a['modele'].endswith('.shape')})
    print('%d sheets -> %d modeles distincts' % (len(resultat['alias']), len(noms)))
    for nom in noms:
        print(' ', nom)
    if args.convertir:
        resultat['modeles'] = exporter_modeles([], selection=noms)
        for description in resultat['modeles'].values():
            if description['etat'] == 'converti':
                appliquer_echelle_modele(ROOT / description['scene'].removeprefix('res://'))
        erreurs = {n: v for n,v in resultat['modeles'].items() if v['etat'] != 'converti'}
        chemin = ROOT / 'donnees/silan/catalogue_camp.json'
        chemin.write_text(json.dumps(resultat, ensure_ascii=False, indent=2) + '\n')
        print('Catalogue ecrit :', chemin)
        if erreurs:
            print('Modeles non disponibles, conserves dans le rapport :', file=sys.stderr)
            print(json.dumps(erreurs, ensure_ascii=False, indent=2), file=sys.stderr)
        if any(v['etat'] == 'conversion a implementer' for v in erreurs.values()):
            raise SystemExit(1)


if __name__ == '__main__':
    main()
