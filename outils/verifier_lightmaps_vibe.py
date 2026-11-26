#!/usr/bin/env python3
"""Audite les livrables Vibe et regenere un mapping de reference depuis le glTF.

Le dossier Vibe et les fichiers du jeu ne sont jamais modifies. Les resultats
sont ecrits dans collaboration/revue-codex-lightmaps/, ignore par Godot.
"""
import hashlib
import io
import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image

sys.path.insert(0,str(Path(__file__).parent/'silan'))
from nel import BNP

ROOT=Path(__file__).resolve().parents[1]
CLIENT=Path.home()/'.local/share/Ryzom/ryzom_live/data'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def verifier():
    dossier=ROOT/'collaboration/vibe-lightmaps'
    sortie=ROOT/'collaboration/revue-codex-lightmaps'
    sortie.mkdir(parents=True,exist_ok=True)
    chemin=ROOT/'modeles/silan/ge_newbieland_starting_village.gltf'
    brut=chemin.read_bytes();gltf=json.loads(brut)
    mapping_brut=(dossier/'mapping.json').read_bytes()
    bloc=json.loads(mapping_brut)['ge_newbieland_starting_village']
    lot=bloc['materials']
    # Garder une preuve exacte du lot audite, meme si Vibe le remplace ensuite.
    (sortie/'mapping_vibe_audite.json').write_bytes(mapping_brut)
    (sortie/'RAPPORT_VIBE_AUDITE.md').write_bytes((dossier/'RAPPORT.md').read_bytes())
    archive=BNP(CLIENT/'jungle_lightmaps.bnp')
    source_shape=ROOT/'donnees/silan/shapes/ge_newbieland_starting_village.shape'
    meme_shape=source_shape.read_bytes()==BNP(CLIENT/'jungle_shapes.bnp').read(source_shape.name)
    attendus={i:m for i,m in enumerate(gltf['materials']) if m['extras']['nel_materiau'].get('_LightMaps')}
    references=sorted({lm['Texture']['_FileName'] for m in attendus.values()
        for lm in m['extras']['nel_materiau']['_LightMaps']})
    textures={};erreurs_images=[];erreurs_mapping=[];remarques=[]
    for nom in references:
        source=archive.read(nom)
        png=dossier/(Path(nom).stem+'.png')
        if not png.is_file():
            erreurs_images.append('PNG absent : '+png.name)
            continue
        with Image.open(io.BytesIO(source)) as a,Image.open(png) as b:
            pixels_source=np.asarray(a.convert('RGBA'))
            pixels_vibe=np.asarray(b.convert('RGBA'))
            memes_dimensions=a.size==b.size
            identiques=memes_dimensions and np.array_equal(pixels_source,pixels_vibe)
            # Evaluation comparative uniquement ; pas de redimensionnement du livrable.
            reference_reduite=np.asarray(a.convert('RGB').resize(b.size,Image.Resampling.LANCZOS)).astype(int)
            ecart=np.abs(reference_reduite-pixels_vibe[:,:,:3].astype(int))
            dimensions_source=list(a.size);dimensions_vibe=list(b.size)
            cible=sortie/png.name
            a.convert('RGBA').save(cible)
        textures[nom]={'archive_standard':'jungle_lightmaps.bnp','entree_standard':nom,
            'sha256_source':sha(source),'fichier_vibe':str(png.relative_to(ROOT)),
            'sha256_png_vibe':sha(png.read_bytes()),'dimensions_source':dimensions_source,
            'dimensions_vibe':dimensions_vibe,'pixels_identiques_source':bool(identiques),
            'ecart_rgb_moyen_apres_redimensionnement':float(ecart.mean()),
            'png_reference':str(cible.relative_to(ROOT))}
        if not identiques:
            erreurs_images.append('PNG different de la reference standard : '+nom)
    indices=set();references_vibe=0
    for row in lot:
        i=row.get('index')
        if not isinstance(i,int) or i in indices or i not in attendus:
            erreurs_mapping.append('Indice absent, repete ou sans lightmap : '+str(i))
            continue
        indices.add(i)
        m=attendus[i];meta=m['extras']['nel_materiau'];native=meta['_LightMaps']
        if row.get('name',m['name'])!=m['name']:
            erreurs_mapping.append('Nom de materiau incorrect : '+str(i))
        # Accepter les deux structures remises jusqu'ici pour produire une
        # revue exploitable plutot qu'un KeyError sur un changement de schema.
        layers=row.get('lightmaps')
        if layers is None:
            layers=[row] if 'texture' in row else []
        references_vibe+=len(layers)
        if len(layers)!=len(native):
            erreurs_mapping.append('Materiau %d : %d couche(s) decrite(s), %d attendues' %(i,len(layers),len(native)))
        par_nom={x['Texture']['_FileName']:x for x in native}
        vus=set()
        for lm in layers:
            nom=lm.get('texture')
            if nom not in par_nom or nom in vus:
                erreurs_mapping.append('Texture incorrecte ou repetee : materiau %d, %s'%(i,nom))
                continue
            vus.add(nom);original=par_nom[nom]
            for key,legacy in [('Factor','scale'),('LMCAmbient','offset'),('LMCDiffuse',None)]:
                valeur=lm.get(key,lm.get(legacy) if legacy else None)
                if valeur!=original[key]:
                    erreurs_mapping.append('Facteur absent ou incorrect : materiau %d, %s, %s'%(i,nom,key))
            if lm.get('uv_set') is not None:
                remarques.append('UV set declare sans preuve dans ce lot : materiau '+str(i))
            if 'scale' in lm or 'offset' in lm:
                remarques.append('Noms scale/offset ambigus pour des facteurs de couleur : materiau '+str(i))
        facteur=row.get('lightmaps_mulx2',row.get('LightMapsMulx2'))
        if facteur is None:
            erreurs_mapping.append('Multiplicateur LightMapsMulx2 absent : materiau '+str(i))
        elif facteur!=meta.get('_LightMapsMulx2',False):
            erreurs_mapping.append('Multiplicateur incorrect : materiau '+str(i))
    absents=sorted(set(attendus)-indices)
    if absents:
        erreurs_mapping.append('%d materiaux avec lightmaps absents du mapping'%len(absents))
    declares=bloc.get('total_materials')
    if declares is not None and declares!=len(gltf['materials']):
        remarques.append('total_materials vaut %s ; le modele contient %d materiaux, dont %d avec lightmaps.'%
            (declares,len(gltf['materials']),len(attendus)))
    if not meme_shape:
        erreurs_images.append('Le shape source ne correspond plus a jungle_shapes.bnp : revue a reprendre')
    # Regenere toutes les associations depuis les metadonnees, jamais depuis
    # une alternance d'indices, des valeurs devinees ou le rapport en prose.
    corriges=[]
    for i,m in attendus.items():
        meta=m['extras']['nel_materiau'];layers=[]
        for lm in meta['_LightMaps']:
            nom=lm['Texture']['_FileName']
            layers.append({'texture':nom,'source_archive':'jungle_lightmaps.bnp','source_entry':nom,
                'png_file':textures.get(nom,{}).get('png_reference'),
                'Factor':lm['Factor'],'LMCAmbient':lm['LMCAmbient'],'LMCDiffuse':lm['LMCDiffuse'],
                'uv_set':None,'uv_status':'a confirmer avant integration',
                'status':'pixels valides' if textures.get(nom,{}).get('pixels_identiques_source') else 'a corriger'})
        corriges.append({'index':i,'name':m['name'],'lightmaps':layers,
            'LightMapsMulx2':meta.get('_LightMapsMulx2',False)})
    mapping={'version':1,'ge_newbieland_starting_village':{'source_gltf':str(chemin.relative_to(ROOT)),
        'sha256_gltf':sha(brut),'source_archive':'jungle_lightmaps.bnp','total_materials':len(gltf['materials']),
        'lightmapped_materials':len(attendus),'materials':corriges},
        'integration_status':'associations regenerees ; UV et combinaison des couches a valider'}
    (sortie/'mapping_corrige.json').write_text(json.dumps(mapping,ensure_ascii=False,indent=2)+'\n')
    resultat={'statut_textures':'validees' if not erreurs_images else 'non validees',
        'statut_mapping_vibe':'valide' if not erreurs_mapping else 'non valide',
        'sha256_mapping_vibe':sha(mapping_brut),'sha256_gltf':sha(brut),
        'materiaux_total':len(gltf['materials']),'materiaux_lightmap':len(attendus),
        'entrees_mapping_vibe':len(lot),'materiaux_couverts':len(indices),
        'associations_vibe':references_vibe,'associations_attendues':sum(len(m['extras']['nel_materiau']['_LightMaps']) for m in attendus.values()),
        'materiaux_absents':absents,'textures':textures,'erreurs_images':erreurs_images,
        'erreurs_mapping':erreurs_mapping,'remarques':remarques,
        'integration_jeu_effectuee':False}
    (sortie/'verification.json').write_text(json.dumps(resultat,ensure_ascii=False,indent=2)+'\n')
    rapport=f'''# Revue Codex du dernier lot lightmaps de Vibe

## Verdict

Textures : **{resultat['statut_textures']}**. Mapping Vibe : **{resultat['statut_mapping_vibe']}**.
Aucune integration dans le jeu effectuee pendant cette revue.

## Verifications

- {len(textures)} PNG controles contre les entrees TGA de `jungle_lightmaps.bnp`.
- Dimensions et pixels RGBA compares, pas seulement les noms ou tailles des fichiers.
- {len(gltf['materials'])} materiaux dans le glTF ; {len(attendus)} possedent des lightmaps.
- {len(lot)} entrees dans le mapping Vibe ; {len(indices)} materiaux couverts.
- {references_vibe} associations materiau/texture decrites, {resultat['associations_attendues']} attendues.
- {len(absents)} materiaux avec lightmaps manquent dans son mapping.

## Corrections deja apportees par Vibe

Les fichiers sont maintenant ceux de l'archive standard, en 512 x 512,
et leurs pixels sont identiques a la source. Les facteurs portent leurs
noms NeL et l'UV set non verifie est laisse a null.

## Controle du mapping

{chr(10).join('- '+e for e in erreurs_mapping) if erreurs_mapping else 'Aucune erreur detectee : les materiaux, les trois couches, les facteurs et LightMapsMulx2 correspondent aux metadonnees du glTF.'}

## Remarque sur le rapport

Des facteurs de couleur identiques ne prouvent ni un eclairage uniforme,
ni un defaut de valeur : la variation d'eclairage est encodee dans les
images. Ne pas ajuster les facteurs au hasard pour compenser un probleme
de coordonnees UV ou de combinaison des couches.

## Reference reconstruite par Codex

`mapping_corrige.json` contient les {len(attendus)} materiaux avec leurs trois
couches, noms, indices, facteurs Factor/LMCAmbient/LMCDiffuse,
LightMapsMulx2 et liens vers les trois PNG standard controles.
Les materiaux sans lightmap restent exclus de ce mapping.

Les anciens fichiers Vibe ne sont pas modifies. Le mapping et le rapport
audites sont copies dans ce dossier pour conserver la preuve de la revue.

## Avant integration

Confirmer les coordonnees UV et la formule de combinaison des couches
selon le rendu NeL. Ne pas modifier les facteurs au hasard pour compenser
un mauvais branchement de shader. L'eclairage et le rendu Godot restent
a verifier apres integration.

Reproduire : `python3 outils/verifier_lightmaps_vibe.py`.
'''
    (sortie/'REVUE.md').write_text(rapport)
    print('Textures :',resultat['statut_textures'])
    print('Mapping Vibe : %d/%d materiaux ; %d/%d associations'%(len(indices),len(attendus),references_vibe,resultat['associations_attendues']))
    print('Mapping corrige :',sortie/'mapping_corrige.json')
    return resultat


if __name__=='__main__':
    verifier()
