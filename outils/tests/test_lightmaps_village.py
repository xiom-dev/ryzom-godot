"""Controle les refus et l'atomicite du prepareur, avec un petit lot NeL valide."""
import hashlib
import copy
import io
import json
from pathlib import Path
import struct
import sys
import tempfile
import unittest

from PIL import Image
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from preparer_lightmaps_village import preparer


class PreparationLightmaps(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)/'projet'
        self.client=Path(self.temp.name)/'client';self.client.mkdir()
        self.modele=self.root/'modeles/silan/ge_newbieland_starting_village.gltf'
        self.modele.parent.mkdir(parents=True)
        self.lot=self.root/'collaboration/vibe-lightmaps';self.lot.mkdir(parents=True)
        (self.modele.parent/'textures').mkdir()
        Image.new('RGBA',(2,2),(120,90,60,255)).save(self.modele.parent/'textures/base.png')
        entries=[];layers=[];mapping=[]
        for i in range(3):
            name='atlas_%d.tga'%i
            image=Image.new('RGBA',(4,4),(20+i*30,40,60,255))
            b=io.BytesIO();image.save(b,format='TGA');entries.append((name,b.getvalue()))
            image.save(self.lot/('atlas_%d.png'%i))
            lm={'Factor':[128,255,64,255],'LMCAmbient':[0,0,0,0],'LMCDiffuse':[255,255,255,255]}
            layers.append({**lm,'Texture':{'_FileName':name}})
            mapping.append({**lm,'texture':name})
        blob=bytearray();table=[]
        for name,data in entries:
            table.append((name,len(data),len(blob)));blob.extend(data)
        offset=len(blob);blob.extend(struct.pack('<I',len(table)))
        for name,size,pos in table:
            raw=name.encode();blob.extend(bytes([len(raw)])+raw+struct.pack('<II',size,pos))
        blob.extend(struct.pack('<I',offset))
        (self.client/'jungle_lightmaps.bnp').write_bytes(blob)
        self.gltf={'materials':[{'name':'bois','pbrMetallicRoughness':{'baseColorTexture':{'index':0}},
            'extras':{'nel_materiau':{'_LightMaps':layers,'_Flags':4,'_LightMapsMulx2':False,'_AlphaTestThreshold':0.5}}}],
            'meshes':[{'primitives':[{'material':0,'attributes':{'TEXCOORD_0':0,'TEXCOORD_1':1}}]}],
            'textures':[{'source':0}],'images':[{'uri':'textures/base.png'}],
            'scenes':[{'extras':{'nel_shape':{'_LightInfos':[]}}}]}
        self.modele.write_text(json.dumps(self.gltf))
        self.mapping={'ge_newbieland_starting_village':{'sha256_gltf':hashlib.sha256(self.modele.read_bytes()).hexdigest(),
            'materials':[{'index':0,'name':'bois','lightmaps':mapping,'LightMapsMulx2':False}]}}
        self.ecrire_mapping()

    def ecrire_mapping(self):
        (self.lot/'mapping.json').write_text(json.dumps(self.mapping))

    def test_validated_assets_and_factors(self):
        config=preparer(self.root,self.client)
        m=config['materiaux']['bois']
        self.assertEqual((m['uv_diffuse'],m['uv_lightmap']),(0,1))
        self.assertEqual(m['facteurs'][0],[128/255,1.0,64/255])
        self.assertEqual(len(set(m['lightmaps'])),3)
        self.assertTrue((self.root/'donnees/silan/eclairage_village.json').is_file())
        self.assertEqual(len(list((self.root/'modeles/silan/lightmaps').glob('*.png'))),3)
        avant=(self.root/'donnees/silan/eclairage_village.json').stat().st_mtime_ns
        preparer(self.root,self.client)
        self.assertEqual((self.root/'donnees/silan/eclairage_village.json').stat().st_mtime_ns,avant)

    def test_bad_png_does_not_replace_production(self):
        cible=self.root/'donnees/silan/eclairage_village.json'
        cible.parent.mkdir(parents=True);cible.write_text('conserver')
        Image.new('RGBA',(4,4),(255,0,0,255)).save(self.lot/'atlas_2.png')
        with self.assertRaisesRegex(ValueError,'PNG different'):preparer(self.root,self.client)
        self.assertEqual(cible.read_text(),'conserver')
        self.assertFalse((self.root/'modeles/silan/lightmaps').exists())

    def test_stale_mapping_rejected(self):
        self.mapping['ge_newbieland_starting_village']['sha256_gltf']='obsolete'
        self.ecrire_mapping()
        with self.assertRaisesRegex(ValueError,'obsolete'):preparer(self.root,self.client)
        self.assertFalse((self.root/'donnees').exists())

    def test_missing_uv1_rejected(self):
        del self.gltf['meshes'][0]['primitives'][0]['attributes']['TEXCOORD_1']
        self.modele.write_text(json.dumps(self.gltf))
        self.mapping['ge_newbieland_starting_village']['sha256_gltf']=hashlib.sha256(self.modele.read_bytes()).hexdigest()
        self.ecrire_mapping()
        with self.assertRaisesRegex(ValueError,'UV1 absentes'):preparer(self.root,self.client)

    def test_mur_opaque_meme_si_le_gltf_force_mask(self):
        mur=self.gltf['materials'][0]
        mur['name']='g_maisonbase2'
        mur['alphaMode']='MASK'
        mur['doubleSided']=True
        self.mapping['ge_newbieland_starting_village']['materials'][0]['name']=mur['name']
        for nom,shader,flags in [('feuillage','Normal',512),('reflet','Specular',512),('sol','Normal',128)]:
            m=copy.deepcopy(mur);m['name']=nom
            m['extras']['nel_materiau'].update(_LightMaps=[],_ShaderType=shader,_Flags=flags,
                _SrcBlend='srcalpha',_DstBlend='invsrcalpha')
            self.gltf['materials'].append(m)
        self.modele.write_text(json.dumps(self.gltf))
        self.mapping['ge_newbieland_starting_village']['sha256_gltf']=hashlib.sha256(self.modele.read_bytes()).hexdigest()
        self.ecrire_mapping()
        vis=preparer(self.root,self.client)['visibilite_materiaux']
        self.assertEqual(vis['g_maisonbase2']['mode_alpha'],'OPAQUE')
        self.assertEqual(vis['feuillage']['mode_alpha'],'MASK')
        self.assertEqual(vis['reflet']['mode_alpha'],'OPAQUE')
        self.assertEqual(vis['sol']['mode_alpha'],'BLEND')

if __name__=='__main__':unittest.main()
