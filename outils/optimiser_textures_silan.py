#!/usr/bin/env python3
"""Regle les .import deja generes par Godot : compression VRAM + mipmaps.

A lancer apres le premier --import, puis relancer --import. Ne fabrique ni
chemin de cache ni UID ; Godot reste seul responsable de ces informations.
"""
from pathlib import Path
import argparse
import json
import re

projet=Path(__file__).resolve().parents[1]
root=projet/'modeles/silan'
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--camp',action='store_true',help='Limiter aux textures des modeles du catalogue du camp')
parser.add_argument('--personnalisees',action='store_true',help='Limiter au profil HD/creatif prepare')
parser.add_argument('--sol',action='store_true',help='Limiter aux diffuses et tables du sol detaille')
parser.add_argument('--reflets',action='store_true',help='Limiter aux cubemaps et diffuses speculaires, natives et personnalisees')
args=parser.parse_args()
if sum((args.camp,args.personnalisees,args.sol,args.reflets)) > 1:
    parser.error('Choisir --camp, --personnalisees, --sol ou --reflets')
imports=set(root.rglob('*.png.import'))
if args.sol:
    imports=set((root/'sol_detail').rglob('*.png.import'))
if args.personnalisees:
    imports=set((root/'textures_personnalisees').glob('*.png.import'))
if args.camp:
    catalogue=json.loads((projet/'donnees/silan/catalogue_camp.json').read_text())
    imports=set()
    for description in catalogue['modeles'].values():
        if description.get('etat')!='converti':continue
        gltf=projet/description['scene'].removeprefix('res://')
        for image in json.loads(gltf.read_text()).get('images',[]):
            imports.add(gltf.parent/(image['uri']+'.import'))
    imports.update((root/'reflets_camp').glob('*.png.import'))
diffuses_speculaires=set()
sources_speculaires=set()
images_reflets=set()
manifestes=[projet/('donnees/silan/reflets_'+lot+'.json') for lot in ('camp','village')]
manifestes.append(projet/'donnees/silan/personnage_reference.json')
for chemin in manifestes:
    if not chemin.exists():continue
    document=json.loads(chemin.read_text())
    reflets=document.get('reflets',{}) if chemin.name=='personnage_reference.json' else document
    images_reflets.update(projet/(p.removeprefix('res://')+'.import') for p in reflets.get('textures',{}))
    for modele in reflets.get('modeles',{}).values():
        for materiau in modele['materiaux'].values():
            if 'diffuse' in materiau:sources_speculaires.add(materiau['diffuse'])
profil=projet/'donnees/silan/textures_personnalisees.json'
if profil.exists():
    correspondances=json.loads(profil.read_text())['textures']
    sources_speculaires.update(correspondances[p]['personnalisee'] for p in list(sources_speculaires) if p in correspondances)
diffuses_speculaires={projet/(p.removeprefix('res://')+'.import') for p in sources_speculaires}
if args.reflets:
    imports=diffuses_speculaires | images_reflets
nombre=0
for p in sorted(imports):
    if not p.is_file():
        raise SystemExit('Import Godot absent : '+str(p)+' ; lancer --import avant cet outil.')
    s=p.read_text()
    if p in diffuses_speculaires or p in images_reflets:
        # L'alpha module un reflet, pas une transparence. Le traitement des
        # franges alpha modifierait les vraies couleurs opaques des surfaces.
        t=re.sub(r'^compress/mode=\d+$','compress/mode=0',s,flags=re.MULTILINE)
        t=t.replace('process/fix_alpha_border=true','process/fix_alpha_border=false')
        t=re.sub(r'^detect_3d/compress_to=\d+$','detect_3d/compress_to=0',t,flags=re.MULTILINE)
        t=t.replace('mipmaps/generate=false','mipmaps/generate=true')
    elif p.is_relative_to(root/'sol_detail') and p.parent.name != 'lointain_personnalise':
        # Les tables et les diffuses sont lues sur le CPU pour assembler les
        # patches : conserver leurs pixels. Seule la texture complete du
        # patch recoit mipmaps et compression VRAM au moment de sa creation.
        t=re.sub(r'^compress/mode=\d+$','compress/mode=0',s,flags=re.MULTILINE)
        t=t.replace('mipmaps/generate=true','mipmaps/generate=false')
        t=t.replace('process/fix_alpha_border=true','process/fix_alpha_border=false')
        t=re.sub(r'^detect_3d/compress_to=\d+$','detect_3d/compress_to=0',t,flags=re.MULTILINE)
    else:
        t=s.replace('compress/mode=0','compress/mode=2').replace('mipmaps/generate=false','mipmaps/generate=true')
    if t!=s:
        p.write_text(t)
        nombre+=1
print(nombre,'textures configurees pour la 3D')
