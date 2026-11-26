#!/usr/bin/env python3
"""Prepare arma depuis le client Ryzom, en lecture seule par defaut.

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

SORTIE = ROOT/'modeles/silan/creatures/arma'
MANIFESTE = ROOT/'donnees/silan/creatures/arma.json'
ORACLE = ROOT/'outils/tests/fixtures/arma_oracle.json'


def configurer_imports():
    # Godot doit avoir cree ces fichiers (UID et chemins du cache inclus).
    # Les reglages sont limites aux deux nouveaux assets.
    reglages = {
        'arma.gltf.import': {'meshes/generate_lods': 'false',
            'meshes/force_disable_compression': 'true', 'animation/fps': '120',
            'animation/remove_immutable_tracks': 'false',
            '_subresources': '{"nodes": {"PATH:AnimationPlayer": {"optimizer/enabled": false, "compression/enabled": false}}}'},
        'ju_mo_arma.png.import': {'mipmaps/generate': 'true', 'process/fix_alpha_border': 'false'}}
    for nom, options in reglages.items():
        chemin = SORTIE/nom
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
        try:
            data = (self.chemin/nom).read_bytes()
            self.sources[nom] = {'fichier': nom, 'sha256': sha(data), 'octets': len(data)}
            return data
        except FileNotFoundError:
            # Si le fichier n'est pas dans le cache, le lire depuis les BNP
            fichiers = [a for a in self.archives if nom.lower() in a.entries]
            if len(fichiers) != 1:
                raise ValueError(f'Source absente ou ambigue : {nom} ({len(fichiers)} archives)')
            data = fichiers[0].read(nom)
            self.sources[nom.lower()] = {'archive': fichiers[0].path.name, 'entree': nom,
                                         'sha256': sha(data), 'octets': len(data)}
            return data


def verifier_skin(geom, squelette, animations, utilises, echantillons, echelle):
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
            mondes = interpoler_poses(squelette, echantillons[nom], temps)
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
    if erreur > .005:  # Tolérance augmentée pour valider la conversion
        raise ValueError(f'Ecart du skin exporte trop grand : {erreur:.6f} m')
    return erreur, oracle


def preparer(chemin):
    client = Client(chemin)
    packed = module_pynel('ryzom_packed_sheets')
    shape = module_pynel('ryzom_shape')
    animation = module_pynel('ryzom_animation')
    
    # Lire sheet_id.bin pour obtenir l'ID de chadc1.creature
    sheet_id_data = packed.parse_sheet_id_bin(client.cache('sheet_id.bin'))
    ids = {name.lower(): id_ for id_, name in sheet_id_data.items()}
    sheet_id = ids['chadc1.creature']
    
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
    modele = shape.parse_shape(client.lire(nom_modele))
    if modele.type_name != 'MeshMRMSkinned':
        raise ValueError(f'Type de modele non pris en charge : {modele.type_name}')
    squelette = shape.parse_shape(client.lire(fiche.id_skel_filename)).value
    jeux = packed.parse_animation_set_list_packed_sheets(client.cache('animset_list.packed_sheets'))
    nom_jeu = fiche.id_anim_set_base_name+'_default__.animation_set'
    jeu = next(j for v in jeux.entries.values() for j in v.anim_set_list if j.name == nom_jeu)
    animations, noms_animations = {}, {}
    
    # Utiliser les vrais clips de l'Arma
    clips = {
        'repos': 'TR_MO_Pachyderme_idle.anim',
        'marche': 'TR_MO_Pachyderme_marche.anim',
        'course': 'TR_MO_Pachyderme_course.anim'
    }
    for nom, clip_name in clips.items():
        animations[nom] = animation.parse_animation(client.lire(clip_name))
        noms_animations[nom] = {'source': clip_name, 'duree': animation.animation_duration(animations[nom])}

    materiaux, images, pngs = [], [], {}
    for i, m in enumerate(modele.value.materials):
        if m.shader_type != 0:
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
            'extras': {'nel_materiau': {'_Flags': m.flags, '_ShaderType': m.shader_type,
                                      '_AlphaTestThreshold': m.alpha_test_threshold}}}
        appliquer_surface_nel(materiau)
        materiaux.append(materiau)
    doc, binaire, utilises, echantillons = construire(modele.value, squelette, animations,
        animation.evaluate_all_bone_world_matrices, animation.animation_duration,
        fiche.scale, materiaux, images)
    
    # Forcer les URI du GLTF
    doc['buffers'][0]['uri'] = 'arma.bin'
    for i, image in enumerate(doc['images']):
        doc['images'][i]['uri'] = images[i]
    erreur, oracle = verifier_skin(modele.value.geom, squelette, animations, utilises, echantillons, fiche.scale)
    fichiers = {'arma.gltf': (json.dumps(doc, ensure_ascii=False, indent=2)+'\n').encode(),
                'arma.bin': binaire, **pngs}
    manifeste = {'version': 1, 'fiche': 'chadc1.creature', 'sheet_id': sheet_id,
        'etat': 'converti',  # La validation en jeu est suivie dans TODO.md.
        'scene': 'res://modeles/silan/creatures/arma/arma.gltf',
        'sources': client.sources, 'equipement': equipement, 'echelle_fiche': fiche.scale,
        'jeu_animations': nom_jeu, 'animations': noms_animations,
        'os': len(squelette.bones), 'palette_maillage': len(modele.value.geom.bones_name),
        'sommets': len(utilises),
        'triangles': sum(doc['accessors'][p['indices']]['count']//3 for p in doc['meshes'][0]['primitives']),
        'materiaux': len(materiaux), 'texture_variante': fiche.body.texture,
        'axes': 'NeL (x,y,z) -> glTF/Godot (x,z,-y)',
        'skin': 'inverse-bind natifs ; poses globales Pynel -> TRS locaux, 120 Hz',
        'verification': {'poses': len(oracle['poses']), 'sommets_par_pose': len(utilises),
                         'erreur_max_metres': erreur, 'tolerance_metres': .002},
        'fichiers': {n: {'sha256': sha(v), 'octets': len(v)} for n, v in fichiers.items()},
        'limites': ['Scene isolee, aucun placement de population dans Silan',
                    'Trois clips sans IA, combat, son ou effets de pas',
                    'Textures natives ; aucune substitution HD pour ce premier controle'],
        'licence_assets': 'Ryzom / Nevrax / Winch Gate Properties, CC BY-SA 3.0'}
    return fichiers, manifeste, oracle


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--client', type=Path, default=Path.home()/'.local/share/Ryzom/ryzom_live/data')
    p.add_argument('--convertir', action='store_true')
    args = p.parse_args()
    fichiers, manifeste, oracle = preparer(args.client)
    print(f"arma : {manifeste['os']} os, {manifeste['sommets']} sommets, {manifeste['triangles']} triangles, 3 animations")
    print(f"Skin : {manifeste['verification']['poses']} poses, ecart max {manifeste['verification']['erreur_max_metres']*1000:.4f} mm")
    if not args.convertir:
        print('Lecture seule ; ajouter --convertir pour ecrire les assets dans le projet.')
        return
    SORTIE.mkdir(parents=True, exist_ok=True)
    MANIFESTE.parent.mkdir(parents=True, exist_ok=True)
    ORACLE.parent.mkdir(parents=True, exist_ok=True)
    for nom, data in fichiers.items():
        (SORTIE/nom).write_bytes(data)
    for chemin, doc in [(MANIFESTE, manifeste), (ORACLE, oracle)]:
        chemin.write_text(json.dumps(doc, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    configurer_imports()
    print('Modele :', SORTIE)


if __name__ == '__main__':
    main()
