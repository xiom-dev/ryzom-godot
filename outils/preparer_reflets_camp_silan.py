#!/usr/bin/env python3
"""Prepare les cubemaps Specular des objets du catalogue du camp.

Lit les materiaux NeL du glTF sans reconvertir le modele. Sans --convertir,
ne produit aucun fichier. Le canal alpha diffus reste le masque du reflet.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import sys

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
CLIENT = Path.home()/'.local/share/Ryzom/ryzom_live/data'
sys.path.insert(0,str(ROOT/'outils/silan'))
from nel import BNP


def description_reflet(source):
    if source.get('_ShaderType') != 'Specular':
        return None
    textures = source.get('_Textures',[])
    if len(textures)<2 or not textures[1]:
        return None # Pas de deuxieme texture, donc aucun reflet a ajouter.
    cube = textures[1]
    faces = cube.get('_Textures',[])
    if cube.get('NelType') != 'CTextureCube' or len(faces)!=6:
        raise ValueError('Texture de reflet non cubique ou incomplete')
    if source.get('_TexCoordGenMode',0)!=0 or not (int(source['_Flags']) & 0x2000):
        raise ValueError('Generation des coordonnees de reflet non prise en charge')
    if (source.get('_TexUserMat') or [None,None])[1] is not None:
        raise ValueError('Matrice de reflet personnalisee non prise en charge')
    noms=[]
    for face in faces:
        if face.get('NelType')!='CTextureFile' or not face.get('_FileName'):
            raise ValueError('Face de cubemap non prise en charge')
        noms.append(Path(face['_FileName'].replace('\\','/')).stem.lower())
    # Le cas du camp utilise la meme image sur les six faces. Une cubemap
    # heterogene demandera de confronter l'orientation de chaque face au pilote.
    if len(set(noms))!=1:
        raise ValueError('Orientation des six faces distinctes a porter avant conversion')
    return noms


def preparer(root=ROOT,client=CLIENT,convertir=False,*,scenes=None,lot='camp'):
    root,client=Path(root),Path(client)
    if scenes is None:
        catalogue=json.loads((root/'donnees/silan/catalogue_camp.json').read_text())
        modeles=list(catalogue['modeles'].values())
    else:
        modeles=[{'etat':'converti','scene':scene} for scene in scenes]
    resultat={'version':1,'description':'Reflets Specular du lot '+lot+' ; alpha diffus = poids du reflet',
              'reference':'https://github.com/ryzom/ryzomcore/blob/core4/nel/include/nel/3d/material.h',
              'modeles':{},'textures':{}}
    noms=set()
    for modele in modeles:
        if modele.get('etat')!='converti':continue
        chemin=root/modele['scene'].removeprefix('res://')
        d=json.loads(chemin.read_text())
        materiaux={}
        for m in d.get('materials',[]):
            source=m.get('extras',{}).get('nel_materiau',{})
            faces=description_reflet(source)
            if faces is None:continue
            diffuse=m.get('pbrMetallicRoughness',{}).get('baseColorTexture')
            if diffuse is None:raise ValueError('Texture diffuse Specular absente : '+m['name'])
            image=d['images'][d['textures'][diffuse['index']]['source']]['uri']
            chemin_diffuse='res://'+(chemin.parent/image).relative_to(root).as_posix()
            materiaux[m['name']]={'faces':['res://modeles/silan/reflets_'+lot+'/'+n+'.png' for n in faces],
                                   'diffuse':chemin_diffuse,
                                   'double_face':bool(int(source['_Flags'])&0x100),
                                   'formule':'diffuse_rgb_eclaire + diffuse_alpha * cube_rgb',
                                   'coordonnees':'vecteur de reflexion en espace vue'}
            noms.update(faces)
        if materiaux:
            resultat['modeles'][modele['scene']]={'sha256_gltf':hashlib.sha256(chemin.read_bytes()).hexdigest(),
                                                 'materiaux':materiaux}
    index={}
    for p in sorted(client.glob('*.bnp')):
        archive=BNP(p)
        for nom in noms:
            for ext in ('.dds','.tga','.png'):
                entree=nom+ext
                if entree in archive.entries:
                    index.setdefault(nom,[]).append((archive,entree))
    images=[]
    for nom in sorted(noms):
        candidats=index.get(nom,[])
        if not candidats:raise ValueError('Texture de reflet absente : '+nom)
        archive,entree=candidats[0]
        donnees=archive.read(entree)
        if any(a.read(e)!=donnees for a,e in candidats[1:]):
            raise ValueError('Plusieurs textures de reflet differentes : '+nom)
        with Image.open(io.BytesIO(donnees)) as im:
            if im.width!=im.height:raise ValueError('Face de cubemap non carree')
            image=im.convert('RGB')
        path='res://modeles/silan/reflets_'+lot+'/'+nom+'.png'
        resultat['textures'][path]={'archive':archive.path.name,'entree':entree,
                                    'sha256_source':hashlib.sha256(donnees).hexdigest(),'taille':list(image.size)}
        images.append((root/path.removeprefix('res://'),image))
    if convertir:
        for cible,im in images:
            cible.parent.mkdir(parents=True,exist_ok=True)
            identique=False
            if cible.exists():
                with Image.open(cible) as ancien:
                    identique=ancien.mode==im.mode and ancien.size==im.size and ancien.tobytes()==im.tobytes()
            if not identique:im.save(cible)
        cible=root/('donnees/silan/reflets_'+lot+'.json')
        contenu=json.dumps(resultat,ensure_ascii=False,indent=2)+'\n'
        if not cible.exists() or cible.read_text()!=contenu:cible.write_text(contenu)
    return resultat


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--convertir',action='store_true')
    args=p.parse_args();r=preparer(convertir=args.convertir)
    print(len(r['modeles']),'modeles,',sum(len(m['materiaux']) for m in r['modeles'].values()),'materiaux a reflets,',len(r['textures']),'images natives')
    print('Reflets prepares.' if args.convertir else 'Lecture seule ; ajouter --convertir pour ecrire.')


if __name__=='__main__':main()
