"""Un bord courbe 1:2 doit recevoir les sommets manquants, sans trous physiques."""
from pathlib import Path
import json
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import numpy as np

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'silan'))
from raccords_terrain import MaillageConforme, indices_bord, verifier, encoder, corriger, lire_tableaux
from nel import evaluate


def fixture():
    n=2
    arrays=[]
    patches=[]
    for xmin,xmax,zmin,zmax in [(0,1,0,2),(1,2,0,1),(1,2,1,2)]:
        dz=zmax-zmin
        h=[0.2*zmin*zmin,0.2*zmin*zmin+0.4*zmin*dz/3,
           0.2*zmax*zmax-0.4*zmax*dz/3,0.2*zmax*zmax]
        g=np.array([[[x,-z,y] for z,y in zip(np.linspace(zmin,zmax,4),h)] for x in np.linspace(xmin,xmax,4)])
        controles=np.array([g[0,0],g[0,3],g[3,3],g[3,0],g[0,1],g[0,2],g[1,3],g[2,3],
                            g[3,2],g[3,1],g[2,0],g[1,0],g[1,1],g[1,2],g[2,2],g[2,1]])
        patches.append({'controls':controles})
        # Le bord commun est courbe en hauteur, comme un relief bicubique.
        p=evaluate(controles,2).reshape(-1,3)
        pos=np.stack([p[:,0],p[:,2],-p[:,1]],axis=1).astype('<f4')
        a=np.arange(n)[:,None]*3+np.arange(n)[None,:]
        indices=np.stack([a,a+3,a+1,a+1,a+3,a+4],axis=-1).reshape(-1).astype('<u4')
        arrays.append({'POSITION':pos,'NORMAL':np.tile([0,1,0],(9,1)).astype('<f4'),
                       'COLOR_0':np.ones((9,3),dtype='<f4'),
                       'TEXCOORD_0':np.stack(np.meshgrid(np.linspace(0,1,3),np.linspace(0,1,3)),axis=-1).reshape(-1,2).astype('<f4'),
                       'indices':indices})
    # Une zone par patch, afin de tester aussi les references entre zones.
    zones=[]
    for i in range(3):
        edges=[dict(n=0,zone=i,next=[0]*4,edge=[0]*4) for _ in range(4)]
        zones.append({'id':i,'patches':[patches[i]],'border_vertices':[],
                      'connects':[{'base_vertices':[0,1,2,3],'edges':edges}]})
    zones[0]['connects'][0]['edges'][2]=dict(n=2,zone=1,next=[0,1],edge=[0,0])
    # Les deux petits patches sont dans la meme zone, comme dans le format NeL.
    zones[1]['patches']=patches[1:]
    zones[1]['connects'].append(zones[2]['connects'][0])
    zones[1]['connects'][1]['base_vertices']=[1,4,5,2]
    merged={a:np.concatenate([arrays[1][a],arrays[2][a]]) for a in ('POSITION','NORMAL','COLOR_0','TEXCOORD_0')}
    merged['indices']=np.concatenate([arrays[1]['indices'],arrays[2]['indices']+9])
    zones=zones[:2];arrays=[arrays[0],merged]
    # Bord 2 va de z=2 a z=0 : Next[] suit cette direction.
    zones[0]['connects'][0]['edges'][2]['next']=[1,0]
    # Bord 0 va de z=0 a z=1 : l'inversion retrouve l'orientation du grand.
    for pi in (0,1):
        zones[1]['connects'][pi]['edges'][0]=dict(n=5,zone=0,next=[0],edge=[2])
    zones[1]['connects'][0]['base_vertices']=[0,1,2,3]
    zones[1]['connects'][1]['base_vertices']=[1,4,5,2]
    return zones,arrays


class Raccords(unittest.TestCase):
    def test_bord_courbe_partage_tous_les_segments_et_conserve_les_interieurs(self):
        zones,arrays=fixture()
        avant=[{k:v.copy() for k,v in a.items()} for a in arrays]
        m=MaillageConforme(zones,arrays,2)
        r=m.appliquer()
        self.assertEqual(r['liaisons_multiples'],1)
        self.assertGreater(r['fente_max_avant_metres'],0.04)
        self.assertEqual(r['fente_max_apres_metres'],0)
        self.assertEqual(len(m.bords_subdivises[0][0][2]),5)
        self.assertEqual(len(arrays[0]['POSITION']),13)
        self.assertTrue(np.array_equal(arrays[0]['POSITION'][4],avant[0]['POSITION'][4]))
        for a,b in zip(arrays,avant):
            self.assertTrue(np.array_equal(a['TEXCOORD_0'][:len(b['POSITION'])],b['TEXCOORD_0']))
            self.assertTrue(np.array_equal(a['COLOR_0'][:len(b['POSITION'])],b['COLOR_0']))
        # Le sens des triangles doit rester identique apres subdivision.
        for a in arrays:
            p=a['POSITION'][a['indices'].reshape(-1,3)]
            normales=np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0])
            self.assertTrue(np.all(normales[:,1]>0))

    def test_une_liaison_mal_orientee_est_refusee(self):
        zones,arrays=fixture()
        zones[0]['connects'][0]['edges'][2]['next']=[0,1]
        with self.assertRaisesRegex(ValueError,'mal orientee'):
            MaillageConforme(zones,arrays,2).appliquer()

    def test_une_jontion_en_t_residuelle_est_refusee(self):
        zones,arrays=fixture()
        original=arrays[0]['indices'].copy()
        m=MaillageConforme(zones,arrays,2);m.appliquer()
        arrays[0]['indices']=original
        with self.assertRaisesRegex(ValueError,'jonction en T'):
            verifier(zones,arrays,m.bords_subdivises,2)

    def test_ecriture_gltf_et_binaire_distincts_et_conversion_idempotente(self):
        zones,arrays=fixture()
        base={'buffers':[{'uri':'terrain.bin'}],
              'meshes':[{'name':str(i),'primitives':[{}]} for i in range(2)]}
        doc,data=encoder(base,arrays,zones,MaillageConforme(zones,arrays,2))
        doc.pop('extras')
        for m in doc['meshes']:
            m.pop('extras')
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);cible=root/'modeles/silan';cible.mkdir(parents=True)
            gltf=cible/'terrain.gltf';binaire=cible/'terrain.bin'
            gltf.write_text(json.dumps(doc));binaire.write_bytes(data)
            archive=SimpleNamespace(read=lambda name:int(name))
            with patch('nel.read_zone',side_effect=lambda i:zones[i]):
                r=corriger(root,archive,np.zeros(3),True)
            doc=json.loads(gltf.read_text())
            self.assertEqual(r['fente_max_apres_metres'],0)
            self.assertEqual(doc['buffers'][0]['byteLength'],binaire.stat().st_size)
            self.assertEqual(len(lire_tableaux(doc,binaire.read_bytes())[0]['POSITION']),13)
            avant=(gltf.read_bytes(),binaire.read_bytes())
            self.assertEqual(corriger(root,archive,np.zeros(3),True),r)
            self.assertEqual(avant,(gltf.read_bytes(),binaire.read_bytes()))


if __name__=='__main__':
    unittest.main()
