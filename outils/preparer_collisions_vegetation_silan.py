#!/usr/bin/env python3
"""Prepare les obstacles PACS des vegetaux effectivement places sur Silan.

Lecture seule par defaut ; --convertir ecrit uniquement le manifeste JSON.
Les cylindres et boites sont des obstacles lateraux, ouverts dessus/dessous selon
UMovePrimitive. Aucun volume n'est deduit du feuillage ou du maillage visuel.
"""
import argparse
from collections import Counter
import hashlib
import json
import math
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

sys.path.insert(0, str(Path(__file__).resolve().parent / 'silan'))
from nel import BNP

ROOT = Path(__file__).resolve().parents[1]
CLIENT = Path.home()/'.local/share/Ryzom/ryzom_live/data'
REFERENCE = 'https://github.com/ryzom/ryzomcore/blob/core4/nel/include/nel/pacs/u_move_primitive.h'


def lire_primitives(data):
    root = ET.fromstring(data)
    if root.tag != 'PRIMITIVE_BLOCK' or root.findtext('CHECK') != '1262637648' or root.findtext('VERSION') != '0':
        raise ValueError('Bloc PACS ou version non pris en charge')
    vector = root.find('PRIMITIVES/VECTOR')
    if vector is None or int(vector.attrib['size']) != len(vector.findall('ELM')):
        raise ValueError('Nombre de primitives PACS incoherent')
    resultat = []
    for i, element in enumerate(vector.findall('ELM')):
        if element.findtext('VERSION') != '1':
            raise ValueError('Version de primitive PACS non prise en charge')
        if element.findtext('OBSTACLE') != '1' or int(element.findtext('OCCLUSION_MASK', '0')) & 1 == 0:
            continue
        type_nel = element.findtext('TYPE')
        if type_nel not in ('0', '1') or element.findtext('TRIGGER') != '0':
            raise ValueError('Seuls les cylindres/boites obstacles sans trigger sont portes')
        length = [float(v) for v in element.findtext('LENGTH', '').split()]
        position = [float(v) for v in element.findtext('POSITION', '').split()]
        height = float(element.findtext('HEIGHT', 'nan'))
        orientation = float(element.findtext('ORIENTATION', 'nan'))
        values = length + position + [height, orientation]
        if (len(length) != 2 or len(position) != 3 or not all(math.isfinite(v) for v in values)
                or length[0] <= 0 or height <= 0
                or (length[1] != 0 if type_nel == '1' else length[1] <= 0)):
            raise ValueError('Dimensions de primitive PACS invalides')
        resultat.append({'indice_source': i, 'type': 'cylindre_ouvert' if type_nel == '1' else 'boite_ouverte',
                         'longueurs': length, 'hauteur': height,
                         'position_nel': position, 'orientation_nel': orientation,
                         'occlusion_mask_nel': int(element.findtext('OCCLUSION_MASK')),
                         'collision_mask_nel': int(element.findtext('COLLISION_MASK'))})
    return resultat


def preparer(root=ROOT, client=CLIENT, convertir=False):
    root, client = Path(root), Path(client)
    source = root/'donnees/silan/monde.json'
    monde = json.loads(source.read_text())
    poses = Counter()
    for groupe in monde['groupes']:
        for pose in groupe['instances']:
            nom = pose['Name'].lower()
            if '.' not in nom:
                nom += '.shape'
            if (pose.get('Visible', True) and nom.startswith(('fo_', 'ju_s', 'tr_s'))
                    and monde['modeles'].get(nom, {}).get('etat') == 'converti'):
                scale = pose.get('Scale', [1, 1, 1])
                rot = pose.get('Rot', [0, 0, 0, 1])
                if (len(scale) != 3 or len(rot) != 4
                        or not all(math.isfinite(v) for v in scale + rot)
                        or min(scale) <= 0 or max(scale)-min(scale) > 1e-5
                        or any(abs(v) > 1e-5 for v in rot[:2])):
                    raise ValueError('Pose vegetale non verticale ou echelle non uniforme : ' + nom)
                poses[nom] += 1
    archives = [BNP(p) for p in sorted(client.glob('*pacs_prim.bnp'))]
    resultat = {'version': 1, 'reference': REFERENCE,
                'source_monde': 'res://donnees/silan/monde.json',
                'sha256_monde': hashlib.sha256(source.read_bytes()).hexdigest(),
                'modeles': {}, 'modeles_absents': [], 'instances': 0}
    for nom, count in sorted(poses.items()):
        entree = Path(nom).stem + '.pacs_prim'
        candidats = [(b, b.read(entree)) for b in archives if entree in b.entries]
        if not candidats:
            resultat['modeles_absents'].append(nom)
            continue
        archive, data = candidats[0]
        if any(d != data for _, d in candidats[1:]):
            raise ValueError('Plusieurs collisions natives differentes : ' + nom)
        try:
            primitives = lire_primitives(data)
        except ValueError as error:
            raise ValueError(nom + ' : ' + str(error)) from error
        resultat['modeles'][nom] = {'instances': count, 'primitives': primitives,
            'source': {'archive': archive.path.name, 'entree': entree,
                       'sha256': hashlib.sha256(data).hexdigest()}}
        if primitives:
            resultat['instances'] += count
    if convertir:
        cible = root/'donnees/silan/collisions_vegetation.json'
        contenu = json.dumps(resultat, ensure_ascii=False, indent=2) + '\n'
        if not cible.exists() or cible.read_text() != contenu:
            cible.write_text(contenu)
    return resultat


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--convertir', action='store_true')
    args = parser.parse_args()
    r = preparer(convertir=args.convertir)
    print(len(r['modeles']), 'modeles,', r['instances'], 'instances avec obstacle,',
          len(r['modeles_absents']), 'modeles sans source PACS')
    print('Manifeste ecrit.' if args.convertir else 'Lecture seule ; ajouter --convertir pour ecrire.')


if __name__ == '__main__':
    main()
