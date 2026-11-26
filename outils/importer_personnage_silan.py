#!/usr/bin/env python3
"""Assemble un gabarit humanoide natif pour inspection ; --convertir pour ecrire.

Fiche de reference, sans identite ni placement de PNJ affirme dans Silan.
"""
import argparse
from dataclasses import asdict, replace
import io
import json
from pathlib import Path
from types import SimpleNamespace

import numpy as np
from PIL import Image

from importer_creature_silan import ROOT, Client, module_pynel, sha
from creature_gltf import AXES, adapter_mrm, construire, convertir_matrice, interpoler_poses, matrice_nel, composer, topologie, Binaire
from materiaux import appliquer_surface_nel
from nel import BNP
from preparer_reflets_camp_silan import description_reflet

FICHE = 'company_of_the_drill_loge_master_z_h_b1.creature'
DOSSIER = ROOT/'modeles/silan/personnages/gabarit_zorai'
MANIFESTE = ROOT/'donnees/silan/personnage_reference.json'
ORACLE = ROOT/'outils/tests/fixtures/personnage_reference_oracle.json'
SLOTS = ['body', 'legs', 'arms', 'hands', 'feet', 'head', 'face']
NAGES = ['nage_repos', 'nage_avant', 'nage_rapide', 'nage_arriere']


def decrire_materiau(materiau, variante):
    """Resoudre aussi les variantes de la cubemap, comme celles de la diffuse."""
    source = {'_Flags': materiau.flags,
        '_ShaderType': 'Specular' if materiau.shader_type == 4 else 'Normal',
        '_AlphaTestThreshold': materiau.alpha_test_threshold}
    if materiau.shader_type != 4:
        return source
    cube = materiau.textures[1]
    if cube is None:
        return source
    if cube.class_name != 'CTextureCube' or not cube.sub_textures or len(cube.sub_textures) != 6:
        raise ValueError('Cubemap du personnage absente ou incomplete')
    if materiau.tex_user_mat:
        raise ValueError('Matrice de texture du personnage non prise en charge')
    faces = []
    for face in cube.sub_textures:
        if face.class_name == 'CTextureMultiFile':
            if not face.file_names or not 0 <= variante < len(face.file_names):
                raise ValueError('Variante de reflet du personnage absente')
            nom = face.file_names[variante]
        elif face.class_name == 'CTextureFile':
            nom = face.file_name
        else:
            raise ValueError('Type de face de reflet du personnage non pris en charge')
        faces.append({'NelType': 'CTextureFile', '_FileName': nom})
    source.update({'_TexCoordGenMode': materiau.tex_coord_gen_mode,
        '_TexUserMat': [None]*4,
        '_Textures': [None, {'NelType': 'CTextureCube', '_Textures': faces}],
        'variante_fiche': variante})
    description_reflet(source)  # Refuser aussi les six faces distinctes non portees.
    return source


def preparer_reflets(client, doc, fichiers):
    """Garder les trois images de reflet avec le modele, sans nouveau dossier."""
    scene = 'res://modeles/silan/personnages/gabarit_zorai/gabarit_zorai.gltf'
    dossier = scene.rsplit('/', 1)[0]+'/'
    materiaux, textures = {}, {}
    for mat in doc['materials']:
        faces = description_reflet(mat['extras']['nel_materiau'])
        if faces is None:
            continue
        for nom in set(faces):
            chemin = dossier+nom+'.png'
            if chemin in textures:
                continue
            dds = nom+'.dds'
            data = client.lire(dds)
            with Image.open(io.BytesIO(data)) as image:
                if image.width != image.height:
                    raise ValueError('Face de reflet du personnage non carree : '+dds)
                rgb = image.convert('RGB')
            flux = io.BytesIO(); rgb.save(flux, format='PNG')
            fichiers[nom+'.png'] = flux.getvalue()
            textures[chemin] = {'archive': client.sources[dds]['archive'], 'entree': dds,
                'sha256_source': sha(data), 'taille': list(rgb.size)}
        i = mat['pbrMetallicRoughness']['baseColorTexture']['index']
        diffuse = doc['images'][doc['textures'][i]['source']]['uri']
        materiaux[mat['name']] = {'faces': [dossier+nom+'.png' for nom in faces],
            'diffuse': dossier+diffuse, 'double_face': mat['doubleSided'],
            'formule': 'diffuse_rgb_eclaire + diffuse_alpha * cube_rgb',
            'coordonnees': 'vecteur de reflexion en espace vue',
            'variante_fiche': mat['extras']['nel_materiau']['variante_fiche']}
    return {'version': 1, 'description': 'Reflets natifs du gabarit zorai ; alpha diffus = poids du reflet',
        'modeles': {scene: {'sha256_gltf': sha(fichiers['gabarit_zorai.gltf']), 'materiaux': materiaux}},
        'textures': textures}


def clip_racines_natives(clip, squelette):
    """En nage, l'instance animee remplace le repere de bind de l'aperçu Pynel.

    Expliciter les valeurs natives empeche le lecteur de reconstruire une
    racine depuis InvBindPos, operation reservee a son aperçu sans placement.
    Les pistes existantes et les fichiers source ne sont pas modifies.
    """
    anim = module_pynel('ryzom_animation')
    resultat = replace(clip, id_by_name=dict(clip.id_by_name), tracks=list(clip.tracks))
    for bone in squelette.bones:
        if bone.father_id >= 0:
            continue
        for suffixe, classe, valeur in [('pos', 'CTrackDefaultVector', bone.default_pos),
                                       ('rotquat', 'CTrackDefaultQuat', bone.default_rot_quat)]:
            nom = bone.name+'.'+suffixe
            if nom not in resultat.id_by_name or resultat.tracks[resultat.id_by_name[nom]] is None:
                resultat.id_by_name[nom] = len(resultat.tracks)
                resultat.tracks.append(anim.Track(classe, value=valeur))
    return resultat


def instance_nage(clip, temps):
    """Garder pos.Z et rotquat natifs ; la capsule fournit le trajet horizontal."""
    anim = module_pynel('ryzom_animation')
    pos = anim.evaluate_track(clip.tracks[clip.id_by_name['pos']], float(temps))
    rot = anim.evaluate_track(clip.tracks[clip.id_by_name['rotquat']], float(temps))
    return composer([0., 0., pos.z], [rot.x, rot.y, rot.z, rot.w], [1., 1., 1.])


def mouvement_vertical(clip, temps):
    """Conserve le rebond de l'instance NeL, sans sa progression horizontale."""
    lecteur = module_pynel('ryzom_animation')
    if 'pos' not in clip.id_by_name:
        raise ValueError('Piste de deplacement native absente')
    piste = clip.tracks[clip.id_by_name['pos']]
    origine = lecteur.evaluate_track(piste, 0.).z
    return np.array([lecteur.evaluate_track(piste, float(t)).z-origine for t in temps])


def minima_pieds(mesh, squelette, samples, echelle, verticales):
    """Bornes des semelles sur toutes les images exportees, sans deformer le skin."""
    utilises, _ = topologie(mesh.geom)
    sommets = [mesh.geom.packed_vertices[i] for i in utilises]
    positions = np.array([AXES@np.array([*v.decompact_pos(mesh.geom.decompact_scale), 1.]) for v in sommets])
    noms = {b.name: b for b in squelette.bones}
    resultat = {}
    for clip, (temps, poses) in samples.items():
        points = np.zeros((len(temps), len(sommets), 3))
        for indice, nom in enumerate(mesh.geom.bones_name):
            poids = np.array([sum(w/255. for j,w in zip(v.matrices,v.weights) if j == indice) for v in sommets])
            if not np.any(poids):
                continue
            ts, qs, ss = poses[nom]
            ibm = convertir_matrice(matrice_nel(noms[nom].inv_bind_pos))
            matrices = np.array([composer(t,q,s)@ibm for t,q,s in zip(ts,qs,ss)])
            points += np.einsum('tij,nj->tni', matrices, positions)[:,:,:3]*poids[None,:,None]
        resultat[clip] = float((points[:,:,1]+verticales[clip][:,None]).min()*echelle)
    return resultat


def verifier_piece(mesh, natif, exporte, clips, samples, echelle):
    """Reference CPU Pynel sur les poids natifs, face floats comprise."""
    skin = module_pynel('ryzom_skin')
    anim = module_pynel('ryzom_animation')
    from creature_gltf import topologie
    utilises, _ = topologie(mesh.geom)
    choix = np.linspace(0, len(utilises)-1, min(32, len(utilises)), dtype=int)
    selection = [utilises[i] for i in choix]
    oracle = {'sommets': [{'position': (AXES[:3, :3]@mesh.geom.packed_vertices[i].decompact_pos(mesh.geom.decompact_scale)).tolist(),
        'uv': list(mesh.geom.packed_vertices[i].decompact_uv())} for i in selection], 'poses': []}
    ibms = [convertir_matrice(matrice_nel(b.inv_bind_pos)) for b in exporte.bones]
    palette = {n: i for i, n in enumerate(b.name for b in exporte.bones)}
    erreur = 0.
    for nom, clip in clips.items():
        clip_skin = clip_racines_natives(clip, natif) if nom in NAGES else clip
        for temps in [0., .137, anim.animation_duration(clip)*.667]:
            reference = skin.skin_mesh(mesh.geom, natif, anim.evaluate_all_bone_world_matrices(natif, clip_skin, temps))
            matrices = [m@ibm for m, ibm in zip(interpoler_poses(exporte, samples[nom], temps, globales=True), ibms)]
            positions = []
            for i in selection:
                v = mesh.geom.packed_vertices[i]
                p = AXES@np.array([*v.decompact_pos(mesh.geom.decompact_scale), 1.])
                calcule = sum((w/255.*(matrices[palette[mesh.geom.bones_name[j]]]@p)[:3]
                    for j, w in zip(v.matrices, v.weights) if w), np.zeros(3))*echelle
                vrai_nel = np.array([reference[i].pos.x, reference[i].pos.y, reference[i].pos.z, 1.])
                if nom in NAGES:
                    vrai_nel = instance_nage(clip, temps)@vrai_nel
                vrai = (AXES@vrai_nel)[:3]*echelle
                erreur = max(erreur, float(np.linalg.norm(calcule-vrai)))
                positions.append(vrai.tolist())
            oracle['poses'].append({'animation': nom, 'temps': temps, 'positions': positions})
    if erreur > .0001:
        raise ValueError(f'Skin humanoide imprecis : {erreur*1000:.4f} mm')
    return oracle, erreur


def preparer(chemin):
    client = Client(chemin)
    client.archives = [BNP(chemin/n) for n in ['leveldesign.bnp', 'characters_shapes.bnp',
        'characters_skeletons.bnp', 'characters_animations.bnp', 'characters_maps_hr.bnp',
        'characters_maps_tr_hom_civil01_hr.bnp', 'characters_maps_tr_hom_underwear_hr.bnp',
        'characters_maps_zo_hom_visage_hr.bnp', 'characters_maps_zo_hom_cheveux_hr.bnp']]
    packed, shape, anim = (module_pynel(n) for n in ['ryzom_packed_sheets', 'ryzom_shape', 'ryzom_animation'])
    ids = {n.lower(): i for i, n in packed.parse_sheet_id_bin(client.lire('sheet_id.bin')).items()}
    fiche = packed.parse_creature_packed_sheets(client.cache('creature.packed_sheets')).entries[ids[FICHE]]
    items = packed.parse_item_packed_sheets(client.cache('item.packed_sheets')).entries
    natif = shape.parse_shape(client.lire(fiche.id_skel_filename)).value
    jeux = packed.parse_animation_set_list_packed_sheets(client.cache('animset_list.packed_sheets'))
    nom_jeu = fiche.id_anim_set_base_name+'_default__.animation_set'
    jeu = next(j for s in jeux.entries.values() for j in s.anim_set_list if j.name == nom_jeu)
    clips, clips_info = {}, {}
    for etat, nom in [(0, 'repos'), (2, 'marche'), (1, 'course'),
                      (129, 'pas_gauche'), (130, 'pas_droite'), (146, 'marche_arriere')]:
        state = next(s for s in jeu.animation_states if s.state == etat)
        c = state.animations[0]
        if c.reverse or c.virtual_rot:
            raise ValueError('Clip inverse ou rotation virtuelle non pris en charge')
        clips[nom] = anim.parse_animation(client.lire(c.id_anim))
        clips_info[nom] = {'source': c.id_anim, 'duree': anim.animation_duration(clips[nom]),
            'boucle': True, 'etat_nel': etat, 'etat_nom': state.state_name}
    nom_jeu_nage = fiche.id_anim_set_base_name+'_swim__.animation_set'
    jeu_nage = next(j for s in jeux.entries.values() for j in s.anim_set_list if j.name == nom_jeu_nage)
    for etat, nom in [(0, 'nage_repos'), (2, 'nage_avant'), (1, 'nage_rapide'), (146, 'nage_arriere')]:
        state = next(s for s in jeu_nage.animation_states if s.state == etat)
        if len(state.animations) != 1:
            raise ValueError('Animation de nage absente ou ambigue : '+nom)
        c = state.animations[0]
        if c.reverse or c.virtual_rot:
            raise ValueError('Nage inversee ou rotation virtuelle non prise en charge')
        clips[nom] = anim.parse_animation(client.lire(c.id_anim))
        if not all(p in clips[nom].id_by_name for p in ['pos', 'rotquat']):
            raise ValueError('Pistes d instance de nage absentes : '+nom)
        clips_info[nom] = {'source': c.id_anim, 'duree': anim.animation_duration(clips[nom]),
            'boucle': True, 'etat_nel': etat, 'etat_nom': state.state_name,
            'jeu_nel': nom_jeu_nage, 'instance': 'pos.Z et rotquat natifs inclus dans les poses ; racines natives explicites ; trajet horizontal fourni par la capsule'}
    # Aucun saut terrestre dans le jeu de la fiche. Les poses natives de
    # l'entree dans l'eau sont adaptees au saut physique du prototype.
    clips['saut'] = anim.parse_animation(client.lire('fy_hom_jumpinwater.anim'))
    clips_info['saut'] = {'source': 'fy_hom_jumpinwater.anim',
        'duree': anim.animation_duration(clips['saut']), 'boucle': False,
        'origine': 'Poses natives entree dans l eau ; adaptation de demonstration au saut terrestre',
        'lecture': 'Aller-retour sinusoidal selon la vitesse verticale normalisee ; tangente nulle au sommet',
        'trajectoire': 'Capsule du joueur ; translation native pos supprimee sur les trois axes'}
    frequences = {nom: (960 if nom in ['pas_gauche', 'pas_droite', 'marche_arriere'] else 480) for nom in clips}
    for nom in clips_info:
        clips_info[nom]['fps'] = frequences[nom]
    pieces, equipement, images, pngs, materiaux = {}, {}, [], {}, []
    index = {n for a in client.archives for n in a.entries}
    textures = []
    for slot in SLOTS:
        eq = getattr(fiche, slot)
        equipement[slot] = asdict(eq)
        if slot == 'head' and not eq.id_item:
            # Le client complete Face avec une entree HairItemList. Variante
            # rasee choisie pour l'inspection ; aucune coiffure serveur supposee.
            eq = next(e for e in fiche.hair_item_list if e.id_item.lower() == 'zo_cheveux_shave01.item')
            equipement[slot] = {**asdict(eq), 'slot_fiche': equipement[slot],
                'origine': 'HairItemList : variante rasee choisie pour inspection'}
        if not eq.id_item:
            continue
        nom_shape = items[ids[eq.id_item.lower()]].id_shape
        equipement[slot]['shape'] = nom_shape
        modele = shape.parse_shape(client.lire(nom_shape))
        if modele.type_name not in ['MeshMRMSkinned', 'MeshMRM']:
            raise ValueError('Type humanoide inconnu : '+modele.type_name)
        mesh = adapter_mrm(modele.value) if modele.type_name == 'MeshMRM' else modele.value
        debut = len(materiaux)
        for m in modele.value.materials:
            if m.shader_type not in [0, 4]:
                raise ValueError('Shader non pris en charge')
            t = m.textures[0]
            nom = t.file_names[eq.texture] if t.class_name == 'CTextureMultiFile' else t.file_name
            base = Path(nom).stem.lower()
            candidats = []
            for entree in index:
                stem = Path(entree).stem
                if not entree.endswith('.dds') or not (stem == base or stem.startswith(base+'_')):
                    continue
                tokens = stem[len(base):].strip('_').split('_') if stem != base else []
                demandes = {'zo', f'u{eq.color+1}', f'h{fiche.hair_color+1}', f'e{fiche.eyes_color+1}'}
                if all(token in demandes for token in tokens):
                    candidats.append(entree)
            if len(candidats) != 1:
                raise ValueError(f'Texture absente ou ambigue : {nom}, {candidats}')
            dds = candidats[0]
            png = Path(dds).with_suffix('.png').name
            if png not in pngs:
                rgba = Image.open(io.BytesIO(client.lire(dds))).convert('RGBA')
                flux = io.BytesIO(); rgba.save(flux, format='PNG')
                pngs[png] = flux.getvalue(); images.append(png)
            mat = {'name': f'{slot}_{len(materiaux)-debut}', 'pbrMetallicRoughness': {
                'baseColorTexture': {'index': images.index(png)}, 'metallicFactor': 0., 'roughnessFactor': 1.},
                'extras': {'nel_materiau': decrire_materiau(m, eq.texture)}}
            appliquer_surface_nel(mat); materiaux.append(mat)
            textures.append({'slot': slot, 'base': nom, 'dds': dds, 'variante': eq.texture,
                'couleur_fiche': eq.color, 'convention': 'suffixes panoply, indices couleur +1 ; a confirmer en client'})
        pieces[slot] = (mesh, debut)
    requis = {n for mesh, _ in pieces.values() for n in mesh.geom.bones_name}
    exporte = SimpleNamespace(bones=[b for b in natif.bones if b.name in requis])
    if len(exporte.bones) != len(requis):
        raise ValueError('Palette absente du squelette natif')
    nages = {id(clips[nom]): clip_racines_natives(clips[nom], natif) for nom in NAGES}
    def evaluer(_sk, clip=None, temps=0.):
        mondes = anim.evaluate_all_bone_world_matrices(natif, nages.get(id(clip), clip), temps)
        if id(clip) in nages:
            instance = instance_nage(clip, temps)
            mondes = {nom: instance@np.asarray(m) for nom, m in mondes.items()}
        return mondes
    doc, data, samples = None, bytearray(), None
    oracles, erreur_max = {}, 0.
    for slot, (mesh, debut) in pieces.items():
        d, b, _, e = construire(mesh, exporte, clips if doc is None else {}, evaluer,
            anim.animation_duration, fiche.scale, materiaux, images, fps=frequences, globales=True)
        d['meshes'][0]['name'] = slot
        for prim in d['meshes'][0]['primitives']:
            prim['material'] += debut
        if doc is None:
            doc, samples = d, e
            doc['nodes'][0]['name'] = 'GabaritZorai'
            doc['nodes'][1]['name'] = slot
            data.extend(b)
        else:
            data.extend(b'\0'*(-len(data)%4)); offset = len(data)
            ac, views = len(doc['accessors']), len(doc['bufferViews'])
            for view in d['bufferViews']:
                view['byteOffset'] += offset
            for accessor in d['accessors']:
                accessor['bufferView'] += views
            for prim in d['meshes'][0]['primitives']:
                prim['indices'] += ac
                prim['attributes'] = {k: v+ac for k, v in prim['attributes'].items()}
            doc['nodes'][0]['children'].append(len(doc['nodes']))
            doc['nodes'].append({'name': slot, 'mesh': len(doc['meshes']), 'skin': 0})
            doc['meshes'].append(d['meshes'][0]); doc['accessors'].extend(d['accessors'])
            doc['bufferViews'].extend(d['bufferViews']); data.extend(b)
        try:
            oracles[slot], erreur = verifier_piece(mesh, natif, exporte, clips, samples, fiche.scale)
        except ValueError as erreur:
            raise ValueError(f'{slot}: {erreur}') from erreur
        erreur_max = max(erreur_max, erreur)
    # La piste pos de l'instance contient aussi le rebond. L'animer sur un
    # parent du rig conserve les poses osseuses et les poids controles plus haut.
    verticales = {nom: (np.zeros(len(samples[nom][0])) if nom == 'saut' or nom in NAGES
        else mouvement_vertical(clips[nom], samples[nom][0])) for nom in clips}
    binaire = Binaire(doc)
    binaire.data = data
    for animation in doc['animations']:
        nom = animation['name']
        piste = clips[nom].tracks[clips[nom].id_by_name['pos']]
        debut = anim.evaluate_track(piste, 0.)
        fin = anim.evaluate_track(piste, clips_info[nom]['duree'])
        deplacement = np.array([fin.x-debut.x, fin.y-debut.y])*fiche.scale
        clips_info[nom]['deplacement_horizontal_nel'] = deplacement.tolist()
        clips_info[nom]['vitesse_m_s'] = float(np.linalg.norm(deplacement)/clips_info[nom]['duree'])
        positions = np.zeros((len(samples[nom][0]), 3))
        positions[:,1] = verticales[nom]*fiche.scale
        animation['channels'].append({'sampler': len(animation['samplers']), 'target': {'node': 0, 'path': 'translation'}})
        animation['samplers'].append({'input': animation['samplers'][0]['input'],
            'output': binaire.ajouter(positions, 'VEC3'), 'interpolation': 'LINEAR'})
        clips_info[nom]['verticale_instance'] = {'piste': 'pos',
            'reference': ('incluse dans les poses avec rotquat' if nom in NAGES else
                ('supprimee : saut deplace par la physique' if nom == 'saut' else 'delta depuis t=0 ; axe NeL Z -> Godot Y')),
            'min_metres': float(positions[:,1].min()), 'max_metres': float(positions[:,1].max()),
            'amplitude_metres': float(np.ptp(positions[:,1]))}
        for piece in oracles.values():
            for pose in piece['poses']:
                if pose['animation'] == nom:
                    dz = 0. if nom == 'saut' or nom in NAGES else float(mouvement_vertical(clips[nom], [pose['temps']])[0])*fiche.scale
                    pose['translation_instance'] = [0., dz, 0.]
    doc['buffers'] = [{'uri': 'gabarit_zorai.bin', 'byteLength': len(data)}]
    minima = minima_pieds(pieces['feet'][0], exporte, samples, fiche.scale, verticales)
    fichiers = {'gabarit_zorai.gltf': (json.dumps(doc, ensure_ascii=False, indent=2)+'\n').encode(),
        'gabarit_zorai.bin': bytes(data), **pngs}
    reflets = preparer_reflets(client, doc, fichiers)
    manifeste = {'version': 1, 'fiche': FICHE, 'scene': 'res://modeles/silan/personnages/gabarit_zorai/gabarit_zorai.gltf',
        'sources': client.sources, 'equipement': equipement, 'textures': textures, 'reflets': reflets,
        'animations': clips_info, 'os_natifs': len(natif.bones), 'os_exportes': len(exporte.bones),
        'parents_natifs': {b.name: b.father_id for b in natif.bones}, 'pieces': list(pieces),
        'inspection': {'minima_pieds': minima, 'rehaussement': max(0., -minima['repos'])+.002,
            'rehaussements': {nom: max(0., -valeur)+.002 for nom, valeur in minima.items()},
            'origine': 'Minimum des semelles sur toutes les images exportees, marge 2 mm ; presentation uniquement'},
        'skin': 'poses globales natives a 480 Hz, pas chasses/recul a 960 Hz ; hierarchie a plat pour UnheritScale ; os hors palettes exclus',
        'erreur_max_metres': erreur_max, 'fichiers': {n: {'sha256': sha(v), 'octets': len(v)} for n,v in fichiers.items()},
        'limites': ['Gabarit de reference, pas une identite de PNJ ou apparence serveur confirmee',
            'Teintes panoply interpretees : validation client necessaire', 'Reflets natifs : comparaison au client a confirmer ; maquillage et morphs du visage non portes',
            'Nage de surface native adaptee a la physique et aux plongees 3D du prototype ; pas de comportement serveur affirme',
            'Aucun placement dans la carte ni remplacement de l avatar'],
        'licence_assets': 'Ryzom / Nevrax / Winch Gate Properties, CC BY-SA 3.0'}
    return fichiers, manifeste, {'pieces': oracles}


def configurer_import():
    for p in DOSSIER.glob('*.import'):
        reglages = {'meshes/generate_lods': 'false', 'meshes/force_disable_compression': 'true',
            'animation/fps': '960', 'animation/remove_immutable_tracks': 'false',
            '_subresources': '{"nodes": {"PATH:AnimationPlayer": {"optimizer/enabled": false, "compression/enabled": false}}}'} if p.name.endswith('.gltf.import') else {
                'mipmaps/generate': 'true', 'compress/mode': '0',
                'detect_3d/compress_to': '0', 'process/fix_alpha_border': 'false'}
        lignes = p.read_text().splitlines()
        for cle, valeur in reglages.items():
            indices = [i for i,l in enumerate(lignes) if l.startswith(cle+'=')]
            if len(indices) == 1: lignes[indices[0]] = cle+'='+valeur
        p.write_text('\n'.join(lignes)+'\n')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--client', type=Path, default=Path.home()/'.local/share/Ryzom/ryzom_live/data')
    p.add_argument('--convertir', action='store_true')
    args = p.parse_args()
    fichiers, manifeste, oracle = preparer(args.client)
    print('Humanoide : %d pieces, %d os exportes/%d natifs, %d clips ; ecart %.4f mm' %
        (len(manifeste['pieces']), manifeste['os_exportes'], manifeste['os_natifs'], len(manifeste['animations']), manifeste['erreur_max_metres']*1000))
    if args.convertir:
        DOSSIER.mkdir(parents=True, exist_ok=True)
        for nom,data in fichiers.items(): (DOSSIER/nom).write_bytes(data)
        for chemin,objet in [(MANIFESTE,manifeste),(ORACLE,oracle)]:
            chemin.write_text(json.dumps(objet, ensure_ascii=False, indent=2)+'\n')
        configurer_import()
    else:
        print('Lecture seule ; --convertir pour ecrire les assets source.')


if __name__ == '__main__':
    main()
