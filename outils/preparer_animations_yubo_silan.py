#!/usr/bin/env python3
"""Convertit cinq clips natifs supplementaires, sans remplacer le Yubo valide.

Lecture/controle par defaut ; --convertir ecrit un glTF d'animations voisin
du modele, son manifeste et un oracle CPU. Aucun paquet de jeu n'est construit.
"""
import argparse
import json
from pathlib import Path

from importer_creature_silan import ROOT, Client, sha, module_pynel, verifier_skin
from creature_gltf import construire

DOSSIER = ROOT/'modeles/silan/creatures/chdfa1'
MANIFESTE = ROOT/'donnees/silan/animations_yubo.json'
ORACLE = ROOT/'outils/tests/fixtures/yubo_supplement_oracle.json'
CHOIX = [('repos_1', 0, 1, True), ('repos_2', 0, 2, True),
         ('aboyer', 0, 3, False), ('impact', 111, 0, False), ('mort', 140, 0, False)]


def configurer_import():
    p = DOSSIER/'animations_supplementaires.gltf.import'
    if not p.exists():
        return
    options = {'meshes/generate_lods': 'false', 'meshes/force_disable_compression': 'true',
        'animation/fps': '120', 'animation/remove_immutable_tracks': 'false',
        '_subresources': '{"nodes": {"PATH:AnimationPlayer": {"optimizer/enabled": false, "compression/enabled": false}}}'}
    lignes = p.read_text().splitlines()
    for cle, valeur in options.items():
        trouve = [i for i, ligne in enumerate(lignes) if ligne.startswith(cle+'=')]
        if len(trouve) != 1:
            raise ValueError('Reglage Godot absent ou ambigu : '+cle)
        lignes[trouve[0]] = cle+'='+valeur
    p.write_text('\n'.join(lignes)+'\n', encoding='utf-8')


def preparer(chemin):
    reference = ROOT/'donnees/silan/creatures/chdfa1.json'
    fiche = json.loads(reference.read_text())
    base = json.loads((DOSSIER/'chdfa1.gltf').read_text())
    for nom, source in fiche['fichiers'].items():
        if sha((DOSSIER/nom).read_bytes()) != source['sha256']:
            raise ValueError('Modele valide modifie : '+nom)
    client = Client(chemin)
    shape = module_pynel('ryzom_shape')
    anim = module_pynel('ryzom_animation')
    packed = module_pynel('ryzom_packed_sheets')
    objets = []
    for nom in ['tr_mo_dag.shape', 'tr_mo_dag.skel']:
        data = client.lire(nom)
        if sha(data) != fiche['sources'][nom]['sha256']:
            raise ValueError('Source differente du modele valide : '+nom)
        objets.append(shape.parse_shape(data).value)
    mesh, squelette = objets
    jeux = packed.parse_animation_set_list_packed_sheets(client.cache('animset_list.packed_sheets'))
    jeu = next(j for s in jeux.entries.values() for j in s.anim_set_list if j.name == fiche['jeu_animations'])
    clips, metadata = {}, {}
    for nom, etat, index, boucle in CHOIX:
        state = next(s for s in jeu.animation_states if s.state == etat)
        clip = state.animations[index]
        if clip.reverse or clip.virtual_rot:
            raise ValueError('Transformation virtuelle non prise en charge : '+clip.id_anim)
        clips[nom] = anim.parse_animation(client.lire(clip.id_anim))
        metadata[nom] = {'source': clip.id_anim, 'etat_nel': etat, 'etat_nom': state.state_name,
                         'duree': anim.animation_duration(clips[nom]), 'boucle': boucle}
    doc, binaire, utilises, echantillons = construire(mesh, squelette, clips,
        anim.evaluate_all_bone_world_matrices, anim.animation_duration,
        fiche['echelle_fiche'], base['materials'], [i['uri'] for i in base['images']])
    doc['buffers'][0]['uri'] = 'animations_supplementaires.bin'
    erreur, oracle = verifier_skin(mesh.geom, squelette, clips, utilises, echantillons, fiche['echelle_fiche'])
    fichiers = {'animations_supplementaires.gltf': (json.dumps(doc, ensure_ascii=False, indent=2)+'\n').encode(),
                 'animations_supplementaires.bin': binaire}
    manifeste = {'version': 1, 'scene': 'res://modeles/silan/creatures/chdfa1/animations_supplementaires.gltf',
        'modele_base': fiche['scene'], 'sha256_modele_base': fiche['fichiers']['chdfa1.gltf']['sha256'],
        'sources': client.sources, 'animations': metadata, 'fps': 120,
        'verification': {'poses': len(oracle['poses']), 'sommets': len(utilises), 'erreur_max_metres': erreur},
        'fichiers': {n: {'sha256': sha(v), 'octets': len(v)} for n, v in fichiers.items()},
        'limites': ['Animation de mort en inspection ; pas de combat ou de statistiques serveur',
                    'Aboiement anime sans son ; controle visuel encore necessaire'],
        'licence_assets': fiche['licence_assets']}
    return fichiers, manifeste, oracle


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--client', type=Path, default=Path.home()/'.local/share/Ryzom/ryzom_live/data')
    p.add_argument('--convertir', action='store_true')
    args = p.parse_args()
    fichiers, manifeste, oracle = preparer(args.client)
    for nom, m in manifeste['animations'].items():
        print(f"{nom} : {m['source']}, {m['duree']:.6f} s")
    print('Ecart du skin : %.4f mm' % (manifeste['verification']['erreur_max_metres']*1000))
    if args.convertir:
        for nom, data in fichiers.items():
            (DOSSIER/nom).write_bytes(data)
        for chemin, document in [(MANIFESTE, manifeste), (ORACLE, oracle)]:
            chemin.write_text(json.dumps(document, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
        configurer_import()
        print('Complement ecrit ; modele de base conserve.')
    else:
        print('Lecture seule ; ajouter --convertir pour ecrire le complement.')


if __name__ == '__main__':
    main()
