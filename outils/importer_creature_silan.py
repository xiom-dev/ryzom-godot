#!/usr/bin/env python3
"""Prepare une creature native depuis le client Ryzom, en lecture seule par defaut.

--convertir ecrit le modele anime, sa provenance et l'oracle de verification
dans le projet. Aucune position de faune n'est creee dans la carte.
Dependances : numpy, Pillow et les lecteurs Python purs de Pynel/RyzTart.
"""
import argparse
from dataclasses import asdict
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

SORTIE = ROOT/'modeles/silan/creatures/chdfa1'
MANIFESTE = ROOT/'donnees/silan/creatures/chdfa1.json'
ORACLE = ROOT/'outils/tests/fixtures/chdfa1_oracle.json'
ACTEURS = {
    'yubo': ('chdfa1.creature', 'chdfa1', 'tr_mo_dag.shape'),
    'bodoc': ('chbfa1.creature', 'bodoc', 'tr_mo_bul.shape'),
    'capryni': ('chcfa1.creature', 'capryni', 'tr_mo_capryni.shape'),
    'gingo': ('ccafa1.creature', 'gingo', 'tr_mo_chorani.shape'),
    'ragus': ('ccefa1.creature', 'ragus', 'tr_mo_regus.shape'),
    'mektoub': ('chhfa3.creature', 'mektoub', 'tr_mo_mektoub.shape'),
    'izam': ('cbbda1.creature', 'izam', 'tr_mo_lightbird.shape'),
    'yelk': ('chlfa3.creature', 'yelk', 'tr_mo_vampignon.shape'),
    'javing': ('ccjja1.creature', 'javing', 'tr_mo_c01.shape'),
    'rendor': ('chpdc1.creature', 'rendor', 'tr_mo_h04.shape'),
    'ocyx': ('cclfx3.creature', 'ocyx', 'tr_mo_c03.shape'),
    'ocyx_dominant': ('cclfx7.creature', 'ocyx_dominant', 'tr_mo_c03_boss.shape'),
    'slaveni': ('cpdfx1.creature', 'slaveni', 'ju_mo_sapenslaver.shape'),
    'cratcha': ('cpefx3.creature', 'cratcha', 'fo_carnitree.shape'),
    'torbak': ('ccdfx3.creature', 'torbak', 'tr_mo_jungler.shape'),
    'kipesta': ('ckjfx4.creature', 'kipesta', 'tr_mo_kitikil.shape'),
    'cray_dominant': ('chefx7.creature', 'cray_dominant', 'tr_mo_estrasson_boss.shape'),
    'kirosta_dominant': ('ckffx7.creature', 'kirosta_dominant', 'tr_mo_kitinega_boss.shape'),
}

# Plantes : un seul clip natif (repos), ni marche ni course, pas de vitesses.
IMMOBILES = {'slaveni', 'cratcha'}
# Boss avec os en miroir et os decoratifs cisailles : poses globales a plat
# (comme les personnages), TRS approche pour ces os ; verifier_skin mesure
# l'effet reel sur tous les sommets du skin.
A_PLAT = {'cray_dominant', 'kirosta_dominant'}
# Cray dominant : 2,99 mm a 480 Hz sur une seule pose de la marche (echelle 2,1).
TOLERANCES = {'cray_dominant': .0035}


def configurer_imports(nom='chdfa1', dossier=SORTIE, images=('ju_mo_dag.png',), fps=120):
    # Godot doit avoir cree ces fichiers (UID et chemins du cache inclus).
    # Les reglages sont limites aux deux nouveaux assets.
    reglages = {
        nom+'.gltf.import': {'meshes/generate_lods': 'false',
            'meshes/force_disable_compression': 'true', 'animation/fps': str(fps),
            'animation/remove_immutable_tracks': 'false',
            '_subresources': '{"nodes": {"PATH:AnimationPlayer": {"optimizer/enabled": false, "compression/enabled": false}}}'},
    }
    for image in images:
        reglages[image+'.import'] = {'mipmaps/generate': 'true', 'process/fix_alpha_border': 'false'}
    for nom, options in reglages.items():
        chemin = dossier/nom
        if not chemin.exists():
            continue
        lignes = chemin.read_text().splitlines()
        for cle, valeur in options.items():
            indices = [i for i, ligne in enumerate(lignes) if ligne.startswith(cle+'=')]
            if len(indices) != 1:
                raise ValueError(f'Reglage Godot absent/ambigu : {nom}, {cle}')
            lignes[indices[0]] = cle+'='+valeur
        chemin.write_text('\n'.join(lignes)+'\n', encoding='utf-8')


def sha(data):
    return hashlib.sha256(data).hexdigest()


class Client:
    def __init__(self, chemin):
        self.chemin, self.sources = chemin, {}
        # Archives requises pour ce premier import ; pas de copie du client.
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

    def cache(self, nom):
        data = (self.chemin/nom).read_bytes()
        self.sources[nom] = {'fichier': nom, 'sha256': sha(data), 'octets': len(data)}
        return data


def verifier_skin(geom, squelette, animations, utilises, echantillons, echelle, tolerance=.002, globales=False):
    """Oracle independant : formule du skin CPU de Pynel vs TRS glTF exportes.

    Tous les sommets utilises sont compares, aussi entre deux images de la
    conversion a 120 Hz. Un sous-ensemble est conserve pour verifier Godot.
    """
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
            natif = skin.skin_mesh(geom, squelette,
                animation.evaluate_all_bone_world_matrices(squelette, anim, temps))
            reference = np.array([[natif[i].pos.x, natif[i].pos.y, natif[i].pos.z] for i in utilises]) @ AXES[:3, :3].T * echelle
            mondes = interpoler_poses(squelette, echantillons[nom], temps, globales=globales)
            matrices = [m @ ibm for m, ibm in zip(mondes, ibms)]
            exporte = []
            for i in utilises:
                v = geom.packed_vertices[i]
                p = AXES @ np.array([*v.decompact_pos(geom.decompact_scale), 1.])
                exporte.append(sum((w/255. * (matrices[palette[j]] @ p)[:3]
                                   for j, w in zip(v.matrices, v.weights) if w), np.zeros(3))*echelle)
            erreur_pose = float(np.max(np.linalg.norm(np.array(exporte)-reference, axis=1)))
            erreur = max(erreur, erreur_pose)
            oracle['poses'].append({'animation': nom, 'temps': temps,
                                     'erreur_gltf_metres': erreur_pose,
                                     'positions': reference[selection].tolist()})
    if erreur > tolerance:
        raise ValueError(f'Ecart du skin exporte trop grand : {erreur:.6f} m')
    return erreur, oracle


def preparer(chemin, fiche_nom='chdfa1.creature', nom='chdfa1', modele_attendu=None, fps=120, immobile=False, a_plat=False, tolerance=.002):
    client = Client(chemin)
    packed = module_pynel('ryzom_packed_sheets')
    shape = module_pynel('ryzom_shape')
    animation = module_pynel('ryzom_animation')
    noms = packed.parse_sheet_id_bin(client.lire('sheet_id.bin'))
    ids = {n.lower(): i for i, n in noms.items()}
    sheet_id = ids[fiche_nom]
    fiche = packed.parse_creature_packed_sheets(client.cache('creature.packed_sheets')).entries[sheet_id]
    items = packed.parse_item_packed_sheets(client.cache('item.packed_sheets')).entries
    equipement = {}
    for slot in ['body', 'legs', 'arms', 'hands', 'feet', 'head', 'face',
                 'object_in_right_hand', 'object_in_left_hand']:
        eq = getattr(fiche, slot)
        if not eq.id_item:
            continue
        item = items[ids[eq.id_item.lower()]]
        equipement[slot] = dict(asdict(eq), modele=item.id_shape)
        if slot != 'body' and item.id_shape.lower() not in ('', 'none.shape'):
            raise ValueError(f'Element supplementaire non pris en charge : {slot}, {item.id_shape}')
    if fiche.body.color != -1:
        raise ValueError('Colorisation native non prise en charge')
    nom_modele = equipement['body']['modele']
    if modele_attendu is not None and nom_modele.lower() != modele_attendu:
        raise ValueError(f'Mauvaise identite : {fiche_nom} utilise {nom_modele}, attendu {modele_attendu}')
    modele = shape.parse_shape(client.lire(nom_modele))
    if modele.type_name != 'MeshMRMSkinned':
        raise ValueError(f'Type de modele non pris en charge : {modele.type_name}')
    squelette = shape.parse_shape(client.lire(fiche.id_skel_filename)).value
    jeux = packed.parse_animation_set_list_packed_sheets(client.cache('animset_list.packed_sheets'))
    nom_jeu = fiche.id_anim_set_base_name+'_default__.animation_set'
    jeu = next(j for v in jeux.entries.values() for j in v.anim_set_list if j.name == nom_jeu)
    animations, noms_animations = {}, {}
    for etat, action in [(0, 'repos')] if immobile else [(0, 'repos'), (2, 'marche'), (1, 'course')]:
        clip = next(s for s in jeu.animation_states if s.state == etat).animations[0]
        if clip.reverse or clip.virtual_rot:
            raise ValueError('Inversion/rotation virtuelle non prise en charge')
        animations[action] = animation.parse_animation(client.lire(clip.id_anim))
        noms_animations[action] = {'source': clip.id_anim, 'duree': animation.animation_duration(animations[action])}

    materiaux, images, pngs = [], [], {}
    for i, m in enumerate(modele.value.materials):
        # 0 = Normal ; 4 = Specular (NeL : diffuse + reflet module par l'alpha,
        # traite par materiaux.appliquer_surface_nel en diffuse opaque).
        if m.shader_type not in (0, 4):
            raise ValueError(f'Shader NeL non pris en charge : {m.shader_type}')
        tex = m.textures[0]
        if tex.class_name == 'CTextureMultiFile':
            texture = tex.file_names[fiche.body.texture]
        elif tex.class_name == 'CTextureFile':
            texture = tex.file_name
        else:
            raise ValueError(f'Texture non prise en charge : {tex.class_name}')
        dds = Path(texture).with_suffix('.dds').name.lower()
        png = Path(dds).with_suffix('.png').name
        if png not in pngs:
            rgba = Image.open(io.BytesIO(client.lire(dds))).convert('RGBA')
            flux = io.BytesIO()
            rgba.save(flux, format='PNG')
            pngs[png] = flux.getvalue()
            images.append(png)
        materiau = {'name': f'dag_{i}', 'pbrMetallicRoughness': {
            'baseColorTexture': {'index': images.index(png)},
            'metallicFactor': 0., 'roughnessFactor': 1.},
            'emissiveFactor': [m.emissive.r/255., m.emissive.g/255., m.emissive.b/255.],
            'extras': {'nel_materiau': {'_Flags': m.flags, '_ShaderType': 'Specular' if m.shader_type == 4 else m.shader_type,
                                      '_AlphaTestThreshold': m.alpha_test_threshold}}}
        appliquer_surface_nel(materiau)
        materiaux.append(materiau)
    doc, binaire, utilises, echantillons = construire(modele.value, squelette, animations,
        animation.evaluate_all_bone_world_matrices, animation.animation_duration,
        fiche.scale, materiaux, images, fps=fps, globales=a_plat, approcher=a_plat)
    doc['buffers'][0]['uri'] = nom+'.bin'
    doc['nodes'][0]['name'] = nom
    erreur, oracle = verifier_skin(modele.value.geom, squelette, animations, utilises, echantillons, fiche.scale, tolerance, a_plat)
    fichiers = {nom+'.gltf': (json.dumps(doc, ensure_ascii=False, indent=2)+'\n').encode(),
                nom+'.bin': binaire, **pngs}
    manifeste = {'version': 1, 'fiche': fiche_nom, 'sheet_id': sheet_id,
        'etat': 'converti',  # La validation en jeu est suivie dans TODO.md.
        'scene': f'res://modeles/silan/creatures/{nom}/{nom}.gltf',
        'sources': client.sources, 'equipement': equipement, 'echelle_fiche': fiche.scale,
        'jeu_animations': nom_jeu, 'animations': noms_animations,
        'os': len(squelette.bones), 'palette_maillage': len(modele.value.geom.bones_name),
        'sommets': len(utilises),
        'triangles': sum(doc['accessors'][p['indices']]['count']//3 for p in doc['meshes'][0]['primitives']),
        'materiaux': len(materiaux), 'texture_variante': fiche.body.texture,
        'axes': 'NeL (x,y,z) -> glTF/Godot (x,z,-y)',
        'skin': f'inverse-bind natifs ; poses globales Pynel -> TRS locaux, {fps} Hz',
        'verification': {'poses': len(oracle['poses']), 'sommets_par_pose': len(utilises),
                         'erreur_max_metres': erreur, 'tolerance_metres': tolerance},
        'fichiers': {n: {'sha256': sha(v), 'octets': len(v)} for n, v in fichiers.items()},
        'limites': ['Scene isolee, aucun placement de population dans Silan',
                    'Trois clips sans IA, combat, son ou effets de pas',
                    'Textures natives ; aucune substitution HD pour ce premier controle'],
        'licence_assets': 'Ryzom / Nevrax / Winch Gate Properties, CC BY-SA 3.0'}
    return fichiers, manifeste, oracle


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--client', type=Path, default=Path.home()/'.local/share/Ryzom/ryzom_live/data')
    p.add_argument('--convertir', action='store_true')
    p.add_argument('--animal', choices=ACTEURS, default='yubo')
    p.add_argument('--fps', type=int, default=120)
    args = p.parse_args(argv)
    fiche, nom, modele_attendu = ACTEURS[args.animal]
    sortie = ROOT/'modeles/silan/creatures'/nom
    chemin_manifeste = ROOT/f'donnees/silan/creatures/{nom}.json'
    chemin_oracle = ROOT/f'outils/tests/fixtures/{nom}_oracle.json'
    fichiers, manifeste, oracle = preparer(args.client, fiche, nom, modele_attendu, args.fps, args.animal in IMMOBILES, args.animal in A_PLAT, TOLERANCES.get(args.animal, .002))
    print(f"{args.animal} : {manifeste['os']} os, {manifeste['sommets']} sommets, {manifeste['triangles']} triangles, {len(manifeste['animations'])} animations")
    print(f"Skin : {manifeste['verification']['poses']} poses, ecart max {manifeste['verification']['erreur_max_metres']*1000:.4f} mm")
    if not args.convertir:
        print('Lecture seule ; ajouter --convertir pour ecrire les assets dans le projet.')
        return
    sortie.mkdir(parents=True, exist_ok=True)
    chemin_manifeste.parent.mkdir(parents=True, exist_ok=True)
    chemin_oracle.parent.mkdir(parents=True, exist_ok=True)
    for nom, data in fichiers.items():
        (sortie/nom).write_bytes(data)
    for chemin, doc in [(chemin_manifeste, manifeste), (chemin_oracle, oracle)]:
        chemin.write_text(json.dumps(doc, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    configurer_imports(ACTEURS[args.animal][1], sortie,
                      [n for n in fichiers if n.endswith('.png')], args.fps)
    if args.animal in IMMOBILES:
        print('Modele :', sortie)
        return
    from preparer_deplacements_yubo_silan import extraire
    deplacements = extraire(args.client, chemin_manifeste)
    (ROOT/f'donnees/silan/deplacements_{args.animal}.json').write_text(
        json.dumps(deplacements, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    print('Modele :', sortie)


if __name__ == '__main__':
    main()
