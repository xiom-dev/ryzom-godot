"""Les reflets gardent leurs sources et refusent les cubemaps non portees."""
import copy
import io
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from PIL import Image
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from preparer_reflets_camp_silan import description_reflet,preparer


def source():
    return {'_ShaderType':'Specular','_Flags':8724,'_TexCoordGenMode':0,
            '_TexUserMat':[None]*4,'_Textures':[None,{'NelType':'CTextureCube',
                '_Textures':[{'NelType':'CTextureFile','_FileName':'SPEC_TEST.tga'} for _ in range(6)]}]}


class Reflets(unittest.TestCase):
    def test_faces_et_alpha_source_ne_sont_pas_reinterpretes_en_opacite(self):
        s=source();avant=copy.deepcopy(s)
        self.assertEqual(description_reflet(s),['spec_test']*6)
        self.assertEqual(s,avant)
        self.assertIsNone(description_reflet({'_ShaderType':'Normal'}))
        self.assertIsNone(description_reflet({'_ShaderType':'Specular','_Textures':[{},None]}))

    def test_cubemap_incomplete_ou_faces_distinctes_refusees(self):
        s=source();s['_Textures'][1]['_Textures'].pop()
        with self.assertRaisesRegex(ValueError,'incomplete'):description_reflet(s)
        s=source();s['_Textures'][1]['_Textures'][0]['_FileName']='autre.tga'
        with self.assertRaisesRegex(ValueError,'faces distinctes'):description_reflet(s)

    def test_matrice_et_coordonnees_non_portees_refusees(self):
        s=source();s['_TexUserMat'][1]=[1]*16
        with self.assertRaisesRegex(ValueError,'Matrice'):description_reflet(s)
        s=source();s['_TexCoordGenMode']=1
        with self.assertRaisesRegex(ValueError,'coordonnees'):description_reflet(s)

    def test_pixels_provenance_et_idempotence_sans_modifier_le_modele(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)/'projet';client=Path(temp)/'client'
            (root/'donnees/silan').mkdir(parents=True);(root/'modeles/silan').mkdir(parents=True);client.mkdir()
            (client/'textures.bnp').touch()
            scene=root/'modeles/silan/tente.gltf'
            d={'materials':[{'name':'tente','extras':{'nel_materiau':source()},
                 'pbrMetallicRoughness':{'baseColorTexture':{'index':0}}}],
               'textures':[{'source':0}],'images':[{'uri':'textures/tente.png'}]}
            scene.write_text(json.dumps(d));avant=scene.read_bytes()
            (root/'donnees/silan/catalogue_camp.json').write_text(json.dumps({'modeles':{'tente.shape':
                {'etat':'converti','scene':'res://modeles/silan/tente.gltf'}}}))
            image=Image.new('RGBA',(4,4),(70,120,180,255));flux=io.BytesIO();image.save(flux,format='PNG')
            def archive(path):return SimpleNamespace(path=path,entries={'spec_test.dds':None},read=lambda n:flux.getvalue())
            with patch('preparer_reflets_camp_silan.BNP',side_effect=archive):
                r=preparer(root,client,False)
                self.assertFalse((root/'modeles/silan/reflets_camp').exists())
                r=preparer(root,client,True)
                cible=root/'modeles/silan/reflets_camp/spec_test.png'
                date=cible.stat().st_mtime_ns
                preparer(root,client,True)
                self.assertEqual(date,cible.stat().st_mtime_ns)
            with Image.open(cible) as im:
                self.assertEqual(im.size,(4,4));self.assertEqual(im.getpixel((2,2)),(70,120,180))
            self.assertEqual(scene.read_bytes(),avant)
            self.assertEqual(next(iter(r['textures'].values()))['archive'],'textures.bnp')
            m=r['modeles']['res://modeles/silan/tente.gltf']['materiaux']['tente']
            self.assertEqual(m['diffuse'],'res://modeles/silan/textures/tente.png')

    def test_lot_village_sans_catalogue_et_sans_ecraser_le_camp(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)/'projet';client=Path(temp)/'client'
            (root/'donnees/silan').mkdir(parents=True);(root/'modeles/silan').mkdir(parents=True);client.mkdir()
            camp=root/'donnees/silan/reflets_camp.json';camp.write_text('camp conserve')
            (client/'construction.bnp').touch()
            d={'materials':[{'name':nom,'extras':{'nel_materiau':source()},
                 'pbrMetallicRoughness':{'baseColorTexture':{'index':0}}} for nom in ['metal','grille']],
               'textures':[{'source':0}],'images':[{'uri':'textures/metal.png'}]}
            scene=root/'modeles/silan/village.gltf';scene.write_text(json.dumps(d));avant=scene.read_bytes()
            flux=io.BytesIO();Image.new('RGBA',(4,4),(10,20,30,255)).save(flux,format='PNG')
            def archive(path):return SimpleNamespace(path=path,entries={'spec_test.dds':None},read=lambda n:flux.getvalue())
            with patch('preparer_reflets_camp_silan.BNP',side_effect=archive):
                r=preparer(root,client,True,scenes=['res://modeles/silan/village.gltf'],lot='village')
            self.assertEqual(camp.read_text(),'camp conserve')
            self.assertEqual(scene.read_bytes(),avant)
            self.assertEqual(len(r['modeles']['res://modeles/silan/village.gltf']['materiaux']),2)
            self.assertEqual(list(r['textures']),['res://modeles/silan/reflets_village/spec_test.png'])
            self.assertTrue((root/'donnees/silan/reflets_village.json').is_file())


if __name__=='__main__':unittest.main()
