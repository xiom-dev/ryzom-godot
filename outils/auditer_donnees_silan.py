#!/usr/bin/env python3
"""Inventorie les sources locales/publics de Silan sans modifier le jeu.

N'effectue aucun acces reseau, checkout ou import Godot. Les sorties vont
uniquement dans collaboration/audit-donnees-silan/. L'arbre Git public peut
etre complet meme si les blobs d'une copie partielle ne sont pas recuperes.
"""
from collections import Counter, defaultdict
from dataclasses import asdict
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'outils/silan'))
from environnement import module_pynel
from nel import BNP

REPO = ROOT/'collaboration/ryzomcore_leveldesign'
CLIENT = Path.home()/'.local/share/Ryzom/ryzom_live/data'
SORTIE = ROOT/'collaboration/audit-donnees-silan'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git(*args):
    env = dict(os.environ, GIT_NO_LAZY_FETCH='1', GIT_TERMINAL_PROMPT='0')
    return subprocess.run(['git', *args], cwd=REPO, env=env, capture_output=True,
                          text=True, check=True).stdout


def inventaire_public():
    commit = git('rev-parse', 'HEAD').strip()
    objects = git('cat-file', '--batch-all-objects', '--batch-check=%(objectname) %(objecttype)')
    presents = {l.split()[0] for l in objects.splitlines() if l.split()[1] == 'blob'}
    fichiers = {}
    for line in git('ls-tree', '-r', 'HEAD').splitlines():
        meta, nom = line.split('\t', 1)
        mode, type_git, oid = meta.split()
        fichiers[nom] = {'git_oid': oid, 'type_git': type_git, 'contenu_local': oid in presents}
    resume = {'commit': commit, 'fichiers': len(fichiers),
              'contenus_locaux': sum(v['contenu_local'] for v in fichiers.values()),
              'par_racine': dict(Counter(p.split('/')[0] for p in fichiers)),
              'par_extension': dict(Counter(Path(p).suffix for p in fichiers)),
              'limite': 'Arbre de cette revision ; contenu non lu si le blob manque. Production non confirmee.'}
    return resume, fichiers


def props(element):
    return {p.findtext('NAME'): [s.text or '' for s in p.findall('STRING')]
            for p in element.findall('PROPERTY')}


def primitives_publiques():
    resultat, references = {}, set()
    for fichier in sorted((REPO/'primitives/newbieland').glob('*.primitive')):
        data = fichier.read_bytes()
        root = ET.fromstring(data)
        classes, records = Counter(), []
        for e in root.iter():
            p = props(e)
            classe = next(iter(p.get('class', [])), '')
            if not classe:
                continue
            classes[classe] += 1
            for cle in ['sheet_client', 'sheet_server', 'creature_code']:
                for nom in p.get(cle, []):
                    references.add(nom if '.' in nom else nom+'.creature')
            if classe in ['npc_bot', 'mission_tree', 'population', 'group_template_fauna',
                          'dyn_fauna_zone', 'spawn', 'rest', 'food', 'depositzone',
                          'ecotypezone', 'teleport_spawn_zone', 'safe_zone', 'start_point']:
                records.append({'classe': classe, 'proprietes': p,
                                'points_nel': [dict(v.attrib) for v in e.findall('PT')],
                                'angles_nel': [dict(v.attrib) for v in e.findall('ANGLE')]})
        resultat[fichier.name] = {'sha256': sha(data), 'classes': dict(classes), 'elements': records}
    cfg = (REPO/'primitives/primitives.cfg').read_text()
    bloc = cfg.split('"MAP newbieland_all"', 1)[1].split('"MAPEND"', 1)[0]
    fichiers = re.findall(r'"FILE ([^"]+)"', bloc)
    return {'statut': 'Reference publique ; pas un export de la production actuelle',
            'fichiers': resultat, 'newbieland_all': fichiers,
            'include_common_map': ['squad_templates.primitive']}, references


def inventaire_client():
    archives, index, totaux, secondaires, primitives = {}, defaultdict(list), Counter(), {}, []
    for chemin in sorted([*CLIENT.glob('*.bnp'), *CLIENT.glob('*.bnpe')]):
        archive = BNP(chemin)
        counts = Counter(Path(n).suffix for n in archive.entries)
        ligne = {'entrees': len(archive.entries), 'octets': chemin.stat().st_size,
                 'par_extension': dict(counts)}
        if chemin.suffix == '.bnpe':
            secondaires[chemin.name] = ligne
            continue  # leur activation dans le client n'est pas supposee
        archives[chemin.name] = ligne
        totaux.update(counts)
        for nom in archive.entries:
            index[nom].append(chemin.name)
            if not nom.endswith('.primitive'):
                continue
            data = archive.read(nom)
            try:
                xml = ET.fromstring(data)
                classes = Counter(v for e in xml.iter() for v in props(e).get('class', []))
                primitives.append({'archive': chemin.name, 'entree': nom,
                                   'sha256': sha(data), 'classes': dict(classes)})
            except ET.ParseError as erreur:
                primitives.append({'archive': chemin.name, 'entree': nom, 'erreur_xml': str(erreur)})
    packed = {p.name: {'octets': p.stat().st_size, 'sha256': sha(p.read_bytes())}
              for p in sorted(CLIENT.glob('*.packed_sheets'))}
    return {'racine': str(CLIENT), 'archives_bnp': archives, 'totaux_bnp': dict(totaux),
            'autres_archives_bnpe': secondaires, 'packed_sheets': packed,
            'primitives': primitives}, index


def decoder_client(index, references):
    ps = module_pynel('ryzom_packed_sheets')
    names = ps.parse_sheet_id_bin(BNP(CLIENT/'leveldesign.bnp').read('sheet_id.bin'))
    inverse = {v.lower(): k for k, v in names.items()}
    creatures = ps.parse_creature_packed_sheets((CLIENT/'creature.packed_sheets').read_bytes())
    items = ps.parse_item_packed_sheets((CLIENT/'item.packed_sheets').read_bytes())
    sitems = ps.parse_item_packed_sheets((CLIENT/'sitem.packed_sheets').read_bytes())
    continents = ps.parse_continent_packed_sheets((CLIENT/'continent.packed_sheets').read_bytes())
    world = ps.parse_world_packed_sheets((CLIENT/'world.packed_sheets').read_bytes())
    animations = ps.parse_animation_set_list_packed_sheets((CLIENT/'animset_list.packed_sheets').read_bytes())

    def asset(nom):
        return {'nom': nom, 'archives': index.get(nom.lower(), [])}

    exemples = {}
    for nom in sorted(references):
        ident = inverse.get(nom.lower())
        sheet = creatures.entries.get(ident)
        if sheet is None:
            exemples[nom] = {'id': ident, 'decode': False}
            continue
        d = asdict(sheet)
        parts = {}
        for slot in ['body', 'legs', 'arms', 'hands', 'feet', 'head', 'face',
                     'object_in_right_hand', 'object_in_left_hand']:
            equipment = d[slot]
            ref = equipment['id_item']
            if not ref:
                continue
            part = dict(equipment)
            if ref.lower().endswith(('.shape', '.ps')):
                part['assets'] = [asset(ref)]
            else:
                ident_item = inverse.get(ref.lower())
                item = items.entries.get(ident_item) or sitems.entries.get(ident_item)
                part['fiche_item_decodee'] = item is not None
                if item is not None:
                    part['assets'] = [asset(n) for k, n in asdict(item).items()
                                      if k.startswith('id_shape') and n]
            parts[slot] = part
        exemples[nom] = {'id': ident, 'decode': True, 'echelle': sheet.scale,
                         'squelette': asset(sheet.id_skel_filename),
                         'base_animations': sheet.id_anim_set_base_name,
                         'rayon_collision': sheet.col_radius, 'hauteur_collision': sheet.col_height,
                         'equipement': parts}
    anim_names = [a.name for sheet in animations.entries.values() for a in sheet.anim_set_list]
    newbieland = [asdict(s) for s in continents.entries.values() if s.continent.name == 'newbieland']
    monde_silan = [asdict(c) for s in world.entries.values() for c in s.cont_locs if c.continent_name == 'newbieland']
    return {'parseurs': str(Path(ps.__file__)), 'sheet_id_entrees': len(names),
            'creature_entrees': len(creatures.entries), 'item_entrees': len(items.entries),
            'sitem_entrees': len(sitems.entries), 'continent_entrees': len(continents.entries),
            'world_entrees': len(world.entries), 'animation_sets': len(anim_names),
            'exemples_references_publiques': exemples,
            'animations_exemples': [n for n in anim_names if n.lower().startswith(('dag_', 'fy_hom_'))][:12],
            'newbieland_continent': newbieland, 'newbieland_emprise': monde_silan,
            'limite': 'Caches clients : ne prouvent ni les valeurs serveur completes ni les populations actives.'}


def main():
    public, fichiers = inventaire_public()
    primitives, references = primitives_publiques()
    client, index = inventaire_client()
    decode = decoder_client(index, references)
    SORTIE.mkdir(parents=True, exist_ok=True)
    sorties = {'arbre_public.json': {'commit': public['commit'], 'fichiers': fichiers},
               'primitives_reference.json': primitives,
               'inventaire.json': {'version': 1, 'public': public, 'client': client, 'decode': decode}}
    for nom, resultat in sorties.items():
        (SORTIE/nom).write_text(json.dumps(resultat, ensure_ascii=False, indent=2)+'\n')
    print('Public :', public['fichiers'], 'chemins,', public['contenus_locaux'], 'contenus locaux')
    print('Client :', len(client['archives_bnp']), 'BNP,', len(client['autres_archives_bnpe']), 'BNPE,',
          len(client['packed_sheets']), 'caches compiles')
    print('Decodage :', decode['creature_entrees'], 'fiches creatures,', decode['item_entrees'], 'items,',
          decode['sitem_entrees'], 'sitems,', decode['animation_sets'], 'jeux animations')
    print('Sorties :', SORTIE)


if __name__ == '__main__':
    main()
