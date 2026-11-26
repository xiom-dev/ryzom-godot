#!/usr/bin/env python3
"""Exporte le relief et les groupes statiques natifs de Silan vers Godot.

Usage : python3 outils/importer_silan.py [--sans-modeles] [--divisions 8]
Client lu uniquement. Dependances : numpy, Pillow ; convertisseur NeL existant.
"""
import argparse
import contextlib
import io
import json
from pathlib import Path
import subprocess
import sys
import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent / 'silan'))
from nel import BNP, read_zone, evaluate
from textures_terrain import TerrainTextures
from eaux import read_water
from materiaux import appliquer_surface_nel

ROOT = Path(__file__).resolve().parents[1]
CLIENT = Path.home() / '.local/share/Ryzom/ryzom_live/data'
ORIGIN = np.array([10276.9912109375, -11755.29296875, 0.0])


def godot(v):
    v = np.asarray(v)
    return np.stack([v[...,0],v[...,2],-v[...,1]],axis=-1)


class GLTF:
    def __init__(self):
        self.data = {'asset':{'version':'2.0','generator':'Silan NeL -> Godot'},
            'scene':0,'scenes':[{'nodes':[]}],'nodes':[],'meshes':[],
            'materials':[{'name':'Couleurs natives du terrain','doubleSided':False,
                'pbrMetallicRoughness':{'metallicFactor':0,'roughnessFactor':1}}],
            'bufferViews':[],'accessors':[],'buffers':[]}
        self.binary = bytearray()

    def add(self, arr, kind, comp, target):
        arr = np.ascontiguousarray(arr)
        while len(self.binary)%4:self.binary.append(0)
        view = len(self.data['bufferViews'])
        self.data['bufferViews'].append({'buffer':0,'byteOffset':len(self.binary),
            'byteLength':arr.nbytes,'target':target})
        self.binary.extend(arr.tobytes())
        acc={'bufferView':view,'componentType':comp,'count':len(arr),'type':kind}
        if kind=='VEC3':acc.update(min=arr.min(axis=0).tolist(),max=arr.max(axis=0).tolist())
        self.data['accessors'].append(acc)
        return len(self.data['accessors'])-1

    def save(self, path):
        self.data['buffers']=[{'uri':path.with_suffix('.bin').name,'byteLength':len(self.binary)}]
        path.with_suffix('.bin').write_bytes(self.binary)
        path.write_text(json.dumps(self.data))


def terrain(divisions):
    archive = BNP(CLIENT/'newbieland_zones.bnp')
    out=GLTF();n=divisions;zones=[]
    textures=TerrainTextures(CLIENT)
    out.data['materials']=[];out.data['images']=[];out.data['textures']=[]
    # Triangles glTF CCW, apres rotation NeL Z-up -> Godot Y-up.
    a=np.arange(n)[:,None]*(n+1)+np.arange(n)[None,:]
    faces=np.stack([a,a+n+1,a+1,a+1,a+n+1,a+n+2],axis=-1).reshape(-1).astype('<u4')
    for nom in archive.entries:
        zone=read_zone(archive.read(nom));pos=[];norm=[];couleurs=[];indices=[];uvs=[]
        coordonnees=textures.zone(zone['patches'],Path(nom).stem,ROOT/'modeles/silan/sol')
        material=len(out.data['materials'])
        out.data['images'].append({'uri':'sol/'+Path(nom).stem+'.png'})
        out.data['textures'].append({'source':material})
        out.data['materials'].append({'name':nom,'pbrMetallicRoughness':{'metallicFactor':0,'roughnessFactor':1,
            'baseColorTexture':{'index':material}}})
        for k,p in enumerate(zone['patches']):
            grid=evaluate(p['controls'],n)
            x,y,w,h,size=coordonnees[k]
            us,vs=np.meshgrid(np.linspace(x,x+w,n+1)/size,np.linspace(y,y+h,n+1)/size)
            uvs.append(np.stack([us,vs],axis=-1).reshape(-1,2).astype('<f4'))
            ds,dt=np.gradient(grid,axis=(1,0))
            normals=np.cross(dt,ds)
            normals/=np.maximum(np.linalg.norm(normals,axis=-1,keepdims=True),1e-9)
            pos.append(godot(grid.reshape(-1,3)-ORIGIN).astype('<f4'))
            norm.append(godot(normals.reshape(-1,3)).astype('<f4'))
            c=p['colors'].reshape(p['t']+1,p['s']+1)
            # Les couleurs des tuiles sont les couleurs RGB565 natives, non inventees.
            rgb=np.stack([((c>>11)&31)/31,((c>>5)&63)/63,(c&31)/31],axis=-1)
            s=np.linspace(0,p['s'],n+1);t=np.linspace(0,p['t'],n+1)
            si=np.minimum(s.astype(int),p['s']-1);ti=np.minimum(t.astype(int),p['t']-1)
            fs=(s-si)[None,:,None];ft=(t-ti)[:,None,None]
            color=(rgb[ti[:,None],si[None,:]]*(1-fs)*(1-ft)
                +rgb[ti[:,None],si[None,:]+1]*fs*(1-ft)
                +rgb[ti[:,None]+1,si[None,:]]*(1-fs)*ft
                +rgb[ti[:,None]+1,si[None,:]+1]*fs*ft)
            couleurs.append(color.reshape(-1,3).astype('<f4'))
            indices.append(faces+k*(n+1)**2)
        positions=np.concatenate(pos)
        prim={'attributes':{'POSITION':out.add(positions,'VEC3',5126,34962),
            'NORMAL':out.add(np.concatenate(norm),'VEC3',5126,34962),
            'COLOR_0':out.add(np.concatenate(couleurs),'VEC3',5126,34962),
            'TEXCOORD_0':out.add(np.concatenate(uvs),'VEC2',5126,34962)},
            'indices':out.add(np.concatenate(indices),'SCALAR',5125,34963),'material':material}
        mesh_id=len(out.data['meshes']);out.data['meshes'].append({'name':nom,'primitives':[prim]})
        out.data['nodes'].append({'name':nom.split('.')[0],'mesh':mesh_id})
        out.data['scenes'][0]['nodes'].append(mesh_id)
        zones.append({'nom':nom,'patches':len(zone['patches']),
            'min':positions.min(axis=0).tolist(),'max':positions.max(axis=0).tolist()})
    out.save(ROOT/'modeles/silan/terrain.gltf')
    from raccords_terrain import corriger
    raccords=corriger(ROOT,archive,ORIGIN,convertir=True)
    print('Raccords natifs :',raccords['liaisons_multiples'],'bords subdivises,',raccords['sommets_ajoutes'],'sommets ajoutes',flush=True)
    print('Textures de sol introuvables :',sorted(textures.missing),flush=True)
    print('TERRAIN :',len(zones),'zones,',sum(z['patches'] for z in zones),'patches',flush=True)
    return zones


def groupes():
    sys.path.insert(0,str(Path.home()/'jeu'/'ryzom'/'ryzom-decors'))
    from shape_nel import nel
    archive=BNP(CLIENT/'newbieland_ig.bnp');groups=[]
    for nom in archive.entries:
        if not nom.endswith('.ig'):continue
        f=io.BytesIO(archive.read(nom));assert f.read(4)==b'GRPT'
        with contextlib.redirect_stdout(io.StringIO()):g=nel.parse_CInstanceGroup(f)
        if f.tell()!=len(f.getvalue()):raise ValueError('IG incomplet : '+nom)
        groups.append({'nom':nom,'origine':g['_GlobalPos'],'instances':g['_InstancesInfos']})
    return groups


def exporter_modeles(groups, selection=None):
    noms=set()
    for g in groups:
        for p in g['instances']:
            nom=p['Name'].lower()
            if nom and not nom.endswith('.ps'):
                noms.add(nom if '.' in nom else nom+'.shape')
    if selection is not None:
        noms = {nom.lower() for nom in selection}
    archives=[BNP(p) for p in sorted(CLIENT.glob('*.bnp'))]
    index={nom:(a,entry) for a in archives for nom,entry in a.entries.items()}
    dossier=ROOT/'modeles/silan';sources=ROOT/'donnees/silan/shapes';sources.mkdir(exist_ok=True);(sources/'.gdignore').touch()
    textures=dossier/'textures';textures.mkdir(exist_ok=True)
    rapport={}
    for nom in sorted(noms):
        cible=dossier/(Path(nom).stem+'.gltf')
        if nom not in index:
            rapport[nom]={'etat':'source absente'};continue
        a,_=index[nom];source=sources/nom;source.write_bytes(a.read(nom))
        if nom in ['ju_water_jungle2_coude.shape','water_lac_tryker_newbieland.shape']:
            rapport[nom]={'etat':'eau','polygone_nel':read_water(source.read_bytes())}
            continue
        # Le convertisseur existant sait lire CMesh et CMeshMultiLod.
        resultat=subprocess.run([sys.executable,str(ROOT/'outils/silan/convertir_modele.py'),
            str(source),str(cible)],capture_output=True,text=True)
        if resultat.returncode:
            rapport[nom]={'etat':'conversion a implementer','detail':(resultat.stdout+resultat.stderr)[-300:]}
            continue
        d=json.loads(cible.read_text());d['images']=[];d['textures']=[];manquantes=[]
        images={}
        for m in d['materials']:
            # Le convertisseur historique force MASK pour ses arbres.
            # Les armatures utilisent aussi des textures avec alpha nul :
            # c'est le flag du materiau NeL qui decide s'il faut decouper.
            appliquer_surface_nel(m)
            meta=m['extras']['nel_materiau'];filename=None
            for tex in meta.get('_Textures') or []:
                if tex:
                    values=tex.get('_FileNames') or [tex.get('_FileName')]
                    if values and values[0]:filename=Path(values[0]).stem.lower();break
            pbr=m['pbrMetallicRoughness'];pbr.pop('baseColorTexture',None)
            if not filename:continue
            dest=textures/(filename+'.png')
            if not dest.exists():
                found=next((filename+ext for ext in ['.dds','.tga','.png'] if filename+ext in index),None)
                if not found:
                    manquantes.append(filename);continue
                arch,_=index[found]
                with Image.open(io.BytesIO(arch.read(found))) as image:image.convert('RGBA').save(dest)
            if filename not in images:
                images[filename]=len(d['images']);d['images'].append({'uri':'textures/'+dest.name})
                d['textures'].append({'source':images[filename],'sampler':0})
            pbr['baseColorTexture']={'index':images[filename]}
        # Les slots NeL sont des niveaux de detail alternatifs, pas des objets superposes.
        d['scenes'][0]['nodes']=[0]
        cible.write_text(json.dumps(d))
        rapport[nom]={'etat':'converti','scene':'res://modeles/silan/'+cible.name,'textures_absentes':sorted(set(manquantes))}
        print('MODELE :',nom,flush=True)
    return rapport


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sans-modeles',action='store_true')
    parser.add_argument('--modeles-seulement',action='store_true')
    parser.add_argument('--divisions',type=int,choices=[4,8,16],default=8)
    args=parser.parse_args()
    (ROOT/'modeles/silan').mkdir(parents=True,exist_ok=True)
    (ROOT/'donnees/silan').mkdir(parents=True,exist_ok=True)
    zones=json.loads((ROOT/'donnees/silan/monde.json').read_text())['zones'] if args.modeles_seulement else terrain(args.divisions)
    groups=groupes()
    modeles={} if args.sans_modeles else exporter_modeles(groups)
    manifest={'origine_nel':ORIGIN.tolist(),'axes':'(x,y,z) NeL -> (x,z,-y) Godot',
        'zones':zones,'groupes':groups,'modeles':modeles,'divisions':args.divisions}
    (ROOT/'donnees/silan/monde.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=1))
    print('EXPORT termine : donnees/silan/monde.json',flush=True)


if __name__=='__main__':main()
