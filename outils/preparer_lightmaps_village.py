#!/usr/bin/env python3
"""Prepare les materiaux LightMap du village, sans reconstruire ses maillages.

Valide le mapping Vibe contre le glTF et les PNG contre les TGA du client.
Ecrit un manifeste de rendu et trois textures de production. L'import Godot
et le controle visuel peuvent ensuite etre lances par Ludo.
"""
import hashlib
import io
import json
from pathlib import Path
import sys

from PIL import Image

sys.path.insert(0,str(Path(__file__).parent/'silan'))
from nel import BNP

ROOT=Path(__file__).resolve().parents[1]
CLIENT=Path.home()/'.local/share/Ryzom/ryzom_live/data'
SOURCE_NEL='https://github.com/ryzom/ryzomcore/blob/core4/nel/include/nel/3d/material.h'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def ecrire_si_change(path,data):
    if path.exists() and path.read_bytes()==data:
        return
    path.parent.mkdir(parents=True,exist_ok=True)
    temporaire=path.with_suffix(path.suffix+'.tmp')
    temporaire.write_bytes(data)
    temporaire.replace(path)


def preparer(root=ROOT,client=CLIENT):
    modele=root/'modeles/silan/ge_newbieland_starting_village.gltf'
    brut=modele.read_bytes();gltf=json.loads(brut)
    dossier=root/'collaboration/vibe-lightmaps'
    mapping=json.loads((dossier/'mapping.json').read_text())['ge_newbieland_starting_village']
    if mapping['sha256_gltf']!=sha(brut):
        raise ValueError('Mapping obsolete : le glTF a change. Refaire sa verification.')
    archive=BNP(client/'jungle_lightmaps.bnp')
    attendus={i for i,m in enumerate(gltf['materials']) if m['extras']['nel_materiau'].get('_LightMaps')}
    lignes=mapping['materials']
    if len(lignes)!=len(attendus) or {x['index'] for x in lignes}!=attendus:
        raise ValueError('Le mapping ne couvre pas exactement les materiaux LightMap')
    # Prouver l'existence des secondes coordonnees sur chaque primitive concernee.
    for mesh in gltf['meshes']:
        for prim in mesh['primitives']:
            if prim.get('material') in attendus and 'TEXCOORD_1' not in prim['attributes']:
                raise ValueError('Coordonnees UV1 absentes du glTF')
    materiaux={};textures={};images_a_ecrire={}
    for row in lignes:
        original=gltf['materials'][row['index']]
        meta=original['extras']['nel_materiau']
        if row['name']!=original['name'] or len(row['lightmaps'])!=len(meta['_LightMaps']):
            raise ValueError('Correspondance de materiau incorrecte')
        if len(row['lightmaps'])!=3:
            raise ValueError('Ce shader est prepare pour les trois couches du village')
        flags=int(meta['_Flags'])
        if flags&0x80 or flags&0x00100000:
            raise ValueError('Blend ou matrice UV diffuse non pris en charge pour '+row['name'])
        refs=[];facteurs=[];ambient=[];diffuse=[]
        for lm,native in zip(row['lightmaps'],meta['_LightMaps'],strict=True):
            reference=native['Texture']['_FileName']
            if lm['texture']!=reference:
                raise ValueError('Mauvaise texture pour '+row['name'])
            for k in ['Factor','LMCAmbient','LMCDiffuse']:
                if lm[k]!=native[k]:raise ValueError('Facteur different : '+k)
            if reference not in textures:
                png=dossier/(Path(reference).stem+'.png')
                raw=png.read_bytes();src=archive.read(reference)
                with Image.open(io.BytesIO(src)) as a,Image.open(io.BytesIO(raw)) as b:
                    if a.size!=b.size or a.convert('RGBA').tobytes()!=b.convert('RGBA').tobytes():
                        raise ValueError('PNG different du TGA standard : '+reference)
                    dimensions=list(b.size)
                dest=root/'modeles/silan/lightmaps'/png.name
                images_a_ecrire[dest]=raw
                textures[reference]={'texture':'res://'+dest.relative_to(root).as_posix(),
                    'archive':'jungle_lightmaps.bnp','entree':reference,
                    'dimensions':dimensions,'sha256_tga':sha(src),'sha256_png':sha(raw)}
            refs.append(textures[reference]['texture'])
            facteurs.append([x/255.0 for x in native['Factor'][:3]])
            ambient.append([x/255.0 for x in native['LMCAmbient'][:3]])
            diffuse.append([x/255.0 for x in native['LMCDiffuse'][:3]])
        if row['LightMapsMulx2']!=meta['_LightMapsMulx2']:
            raise ValueError('LightMapsMulx2 different de la source')
        if meta['_LightMapsMulx2']:
            raise ValueError('Mode LightMapsMulx2 non valide pour un autre modele')
        pbr=original['pbrMetallicRoughness']
        texture=gltf['textures'][pbr['baseColorTexture']['index']]
        image=gltf['images'][texture['source']]['uri']
        chemin=(modele.parent/image).resolve()
        if not chemin.is_file():raise ValueError('Diffuse absente : '+str(chemin))
        nom=original['name']
        if nom in materiaux:raise ValueError('Nom de materiau ambigu : '+nom)
        materiaux[nom]={'index_gltf':row['index'],'diffuse':'res://'+chemin.relative_to(root).as_posix(),
            'lightmaps':refs,'facteurs':facteurs,'lmc_ambient':ambient,'lmc_diffuse':diffuse,
            'gain':2.0 if meta['_LightMapsMulx2'] else 1.0,
            'double_face':bool(flags&0x100),'alpha_test':bool(flags&0x200),
            'seuil_alpha':meta['_AlphaTestThreshold'],
            'uv_diffuse':0,'uv_lightmap':1}
    visibilite={}
    for original in gltf['materials']:
        meta=original['extras']['nel_materiau']
        flags=int(meta['_Flags'])
        # Le convertisseur historique force MASK sur tout le village.
        # Les murs opaques et l'alpha de reflet Specular ne sont pas des trous.
        mode='MASK' if flags&0x200 and meta.get('_ShaderType')!='Specular' else 'OPAQUE'
        if flags&0x80:
            if (meta.get('_SrcBlend'),meta.get('_DstBlend'))!=('srcalpha','invsrcalpha'):
                raise ValueError('Blend non standard pour la visibilite de '+original['name'])
            mode='BLEND'
        if original['name'] in visibilite:
            raise ValueError('Nom de materiau ambigu : '+original['name'])
        visibilite[original['name']]={'mode_alpha':mode,'seuil_alpha':meta['_AlphaTestThreshold'],
            'shader_nel':meta.get('_ShaderType'),'culling':'conserver le materiau importe'}
    infos=gltf['scenes'][0]['extras']['nel_shape'].get('_LightInfos',[])
    groupes=[{'groupe':x['LightGroup'],'animation':x['AnimatedLight'],
        'etages':sorted({s['StageId'] for s in x['StageList']})} for x in infos]
    config={'version':1,'source_gltf':'res://'+modele.relative_to(root).as_posix(),
        'sha256_gltf':sha(brut),'source_regle_uv':SOURCE_NEL,
        'uv_diffuse':0,'uv_lightmap':1,'materiaux':materiaux,'textures':textures,
        'visibilite_materiaux':visibilite,
        'groupes_lumiere_source':groupes,
        'limite':'Facteurs serialises fixes ; animation des groupes de lumiere et cycle jour/nuit non portes.'}
    # Aucun resultat de production n'est ecrit avant validation du lot entier.
    for dest,raw in images_a_ecrire.items():ecrire_si_change(dest,raw)
    sortie=root/'donnees/silan/eclairage_village.json'
    ecrire_si_change(sortie,(json.dumps(config,ensure_ascii=False,indent=2)+'\n').encode())
    return config


if __name__=='__main__':
    try:
        resultat=preparer()
    except (ValueError,KeyError,OSError) as e:
        raise SystemExit('Preparation arretee : '+str(e))
    print('PREPARE : %d materiaux, %d lightmaps, UV0 diffuse / UV1 eclairage'%
        (len(resultat['materiaux']),len(resultat['textures'])))
    print('Importer dans Godot puis verifier visuellement ; F7 compare les materiaux.')
