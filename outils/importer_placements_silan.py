#!/usr/bin/env python3
"""Importe les objets statiques de primitives World Editor (XML NeL).

Necessite le catalogue produit par preparer_camp_silan.py --convertir.
Aucun PNJ anime, modele absent ou effet .ps n'est remplace par un faux objet.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]


def proprietes(noeud):
    result = {}
    for p in noeud.findall('PROPERTY'):
        name = p.findtext('NAME', '').strip().lower()
        if not name:
            continue
        texte = p.findtext('STRING')
        result[name] = texte.strip() if texte is not None else [
            x.text or '' for x in p.findall('.//STRING')]
    return result


def nombre(value):
    n = float(value)
    if not math.isfinite(n):
        raise ValueError('Coordonnee non finie')
    return n


def modele_de(props, catalogue):
    for key in ('shape', 'model', 'sheet_client', 'sheetclient', 'sheet'):
        name = props.get(key)
        if not isinstance(name, str) or not name:
            continue
        name = name.lower()
        if name in catalogue['modeles']:
            return name, name
        sheet = name if name.endswith('.creature') else name + '.creature'
        if sheet in catalogue['alias']:
            return catalogue['alias'][sheet]['modele'], sheet
    return None, next((props[k] for k in ('sheet_client','sheetclient','shape','sheet') if props.get(k)), '')


def importer(paths, catalogue, altitudes='source'):
    placements, exclus = [], []
    for path in dict.fromkeys(Path(p).resolve() for p in paths):
        raw = path.read_bytes()
        if b'<!DOCTYPE' in raw.upper() or b'<!ENTITY' in raw.upper():
            raise ValueError('DTD/entites non prises en charge : ' + str(path))
        racine = ET.fromstring(raw)
        if racine.tag != 'PRIMITIVES':
            raise ValueError('Pas un document PRIMITIVES : ' + str(path))
        empreinte = hashlib.sha256(raw).hexdigest()

        def parcourir(node, inherited, chemin):
            propres = proprietes(node)
            props = {**inherited, **propres}
            if node.get('TYPE') == 'CPrimPoint':
                modele, sheet = modele_de(props, catalogue)
                pt = node.find('PT')
                if modele is not None:
                    desc = catalogue['modeles'].get(modele, {})
                    if not modele.endswith('.shape') or desc.get('etat') != 'converti':
                        exclus.append({'fichier': str(path), 'chemin': chemin, 'sheet': sheet,
                            'raison': 'effet ou modele non converti'})
                    elif pt is None:
                        raise ValueError('Objet sans PT : ' + chemin)
                    else:
                        position = [nombre(pt.get(a, '0')) for a in ('X','Y','Z')]
                        if pt.get('X') is None or pt.get('Y') is None:
                            raise ValueError('PT sans X/Y : ' + chemin)
                        angle = node.find('ANGLE')
                        rotation = nombre(angle.get('VALUE', '0')) if angle is not None else 0.0
                        scale = props.get('scale', '1')
                        valeurs = scale if isinstance(scale, list) else str(scale).replace(',', ' ').split()
                        if len(valeurs) not in (1,3):
                            raise ValueError('Echelle non prise en charge : ' + chemin)
                        echelle = [nombre(v) for v in valeurs]
                        if len(echelle) == 1:
                            echelle *= 3
                        fiche = catalogue.get('alias', {}).get(sheet, {})
                        facteur_sheet = nombre(fiche.get('echelle_sheet', 1.0))
                        echelle = [v * facteur_sheet for v in echelle]
                        if any(v <= 0 for v in echelle):
                            raise ValueError('Echelle nulle ou negative : ' + chemin)
                        ident = hashlib.sha256((str(path) + ':' + chemin).encode()).hexdigest()[:16]
                        placements.append({'id': ident, 'nom': propres.get('name', sheet),
                            'modele': modele, 'sheet': sheet, 'position_nel': position,
                            'rotation_z_nel': rotation, 'echelle_nel': echelle,
                            'collision_active': not fiche.get('traversable', False),
                            'poser_sur_sol': altitudes == 'si-zero' and abs(position[2]) < 1e-6,
                            'source': {'fichier': str(path), 'sha256': empreinte, 'chemin': chemin}})
                elif sheet or props.get('class') == 'npc_bot':
                    exclus.append({'fichier': str(path), 'chemin': chemin, 'sheet': sheet,
                        'raison': 'sheet non resolue dans le catalogue statique'})
            # Seules les proprietes de modele peuvent etre heritees des groupes.
            heritables = {k: props[k] for k in ('shape','model','sheet_client','sheetclient','sheet','scale') if k in props}
            for i, child in enumerate(node):
                if child.tag in ('CHILD', 'ROOT_PRIMITIVE'):
                    parcourir(child, heritables, chemin + '/' + child.tag + '[%d]' % i)

        parcourir(racine, {}, '/PRIMITIVES')
    return {'version': 1, 'axes': 'positions absolues NeL, Z vers le haut, angles en radians',
        'placements': placements, 'exclus': exclus, 'strategie_altitude': altitudes}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('primitives', nargs='+', type=Path)
    parser.add_argument('--catalogue', type=Path, default=ROOT/'donnees/silan/catalogue_camp.json')
    parser.add_argument('--sortie', type=Path, default=ROOT/'donnees/silan/placements_camp.json')
    parser.add_argument('--reference', help='URL de la version source a conserver dans la provenance')
    parser.add_argument('--altitudes', choices=('source','si-zero'), default='source',
        help='si-zero : demander a Godot de poser sur le relief les points dont Z vaut zero')
    args = parser.parse_args()
    c = json.loads(args.catalogue.read_text())
    resultat = importer(args.primitives, c, args.altitudes)
    if not resultat['placements']:
        raise SystemExit('Aucun objet statique resolu ; le fichier existant est conserve.')
    if args.reference:
        resultat['reference'] = args.reference
        for placement in resultat['placements']:
            placement['source']['reference'] = args.reference
    args.sortie.parent.mkdir(parents=True, exist_ok=True)
    temp = args.sortie.with_suffix('.json.tmp')
    temp.write_text(json.dumps(resultat, ensure_ascii=False, indent=2) + '\n')
    temp.replace(args.sortie)
    print('%d placements prepares, %d entrees exclues' % (len(resultat['placements']),len(resultat['exclus'])))
    print(args.sortie)


if __name__ == '__main__':
    main()
