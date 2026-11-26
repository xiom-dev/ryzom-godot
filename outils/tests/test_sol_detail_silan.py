"""Les sources HD gardent leurs pixels et le terrain conserve son plan UV."""
import io
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from preparer_sol_detail_silan import CASE, preparer, source_personnalisee, table_zone, verifier_uv
from textures_terrain import TerrainTextures, tourner


class SolDetail(unittest.TestCase):
    def test_quarts_retrouvent_les_pixels_du_terrain_natif(self):
        image = Image.new('RGB', (256, 256))
        couleurs = [(200, 20, 10), (10, 180, 30), (20, 40, 220), (200, 180, 20)]
        origines = ((0, 0), (0, 1), (1, 1), (1, 0))
        for q, (x, y) in enumerate(origines):
            image.paste(couleurs[q], (x*128, y*128, (x+1)*128, (y+1)*128))
        flux = io.BytesIO(); image.save(flux, format='PNG')
        class Archive:
            entries = {'test-256-a_sp.dds': True}
            def read(self, nom):
                return flux.getvalue()
        bank = [{'diffuse': 'test-256-a.tga'}]
        ancien = TerrainTextures(source=Archive(), bank=bank)
        donnees = {'s': 2, 't': 2, 'tiles': np.array([[q*64, 0, 65535, 65535] for q in range(4)])}
        table = table_zone([donnees], bank, {'test-256-a': 0})
        for q in range(4):
            self.assertEqual(table.getpixel((q % 2+1, q // 2+1)), (1, q, 17, 0))
            x, y = origines[q]
            self.assertEqual(image.getpixel((x*128+64, y*128+64)), ancien.tile(0, q*64).getpixel((64,64)))
        self.assertEqual(table.getpixel((0, 0)), table.getpixel((1, 1)))
        self.assertEqual(table.getpixel((CASE-1, CASE-1)), table.getpixel((2, 2)))

    def test_evenement_exclu_et_conflit_de_casse_refuse(self):
        with tempfile.TemporaryDirectory() as d:
            a, b = Path(d)/'SOL.dds', Path(d)/'sol.dds'
            a.write_bytes(b'rouge'); b.write_bytes(b'bleu')
            candidats = {'sol': [a, b]}
            self.assertEqual(source_personnalisee('sol.dds', candidats, {}), (None, []))
            choix, conflits = source_personnalisee('sol.dds', candidats, {'sol': ['hd']})
            self.assertIsNone(choix)
            self.assertEqual(len(conflits), 2)
            b.write_bytes(a.read_bytes())
            choix, conflits = source_personnalisee('sol.dds', candidats, {'sol': ['hd']})
            self.assertIsNotNone(choix)
            self.assertEqual(conflits, [])

    def test_uv_modifies_refuses_avant_application(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d); dossier = root/'modeles/silan'; dossier.mkdir(parents=True)
            donnees = {'s': 2, 't': 2}
            uv = np.array([[1, 1], [17, 1], [1, 17], [17, 17]], dtype='<f4')/256
            (dossier/'terrain.bin').write_bytes(uv.tobytes())
            gltf = self.gltf_test()
            verifier_uv(root, gltf, [('test.zonel', [donnees])])
            uv[0] = 0
            (dossier/'terrain.bin').write_bytes(uv.tobytes())
            with self.assertRaisesRegex(ValueError, 'UV atlas incompatibles'):
                verifier_uv(root, gltf, [('test.zonel', [donnees])])

    def test_uv_des_sommets_ajoutes_aux_raccords_sont_verifies(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);dossier=root/'modeles/silan';dossier.mkdir(parents=True)
            x,y=np.meshgrid(np.array([1,9,17])/256,np.array([1,9,17])/256)
            uv=np.concatenate([np.stack([x,y],axis=-1).reshape(-1,2),np.array([[1,5],[1,13]])/256]).astype('<f4')
            gltf=self.gltf_test();gltf['accessors'][0]['count']=11
            gltf['meshes'][0]['extras']={'raccords_silan':{'divisions':2,'sommets_grille':9,
                'bords_subdivises':[[0,0,[0,9,3,10,6]]]}}
            (dossier/'terrain.bin').write_bytes(uv.tobytes())
            verifier_uv(root,gltf,[('test.zonel',[{'s':2,'t':2}])])
            uv[9]=[0,0]
            (dossier/'terrain.bin').write_bytes(uv.tobytes())
            with self.assertRaisesRegex(ValueError,'bord subdivise incompatibles'):
                verifier_uv(root,gltf,[('test.zonel',[{'s':2,'t':2}])])

    @staticmethod
    def gltf_test():
        return {'buffers': [{'uri': 'terrain.bin'}], 'bufferViews': [{}],
                'accessors': [{'count': 4, 'bufferView': 0, 'componentType': 5126, 'type': 'VEC2'}],
                'meshes': [{'name': 'test.zonel', 'primitives': [{'attributes': {'TEXCOORD_0': 0}}]}]}

    def preparer_fixture(self, root, convertir):
        projet, user, lots = root/'projet', root/'user', root/'lots'
        dossier = projet/'modeles/silan'
        if not dossier.exists():
            (dossier/'sol').mkdir(parents=True); user.mkdir(); lots.mkdir()
            (dossier/'terrain.gltf').write_text(json.dumps(self.gltf_test()))
            uv = np.array([[1, 1], [17, 1], [1, 17], [17, 17]], dtype='<f4')/256
            (dossier/'terrain.bin').write_bytes(uv.tobytes())
            Image.new('RGB', (256, 256), (60, 90, 30)).save(dossier/'sol/test.png')
            Image.new('RGB', (128, 128), (30, 220, 40)).save(user/'test-128-a_sp.dds')
            (lots/'textures.json').write_text(json.dumps({'jeux': {'hd': [{'nom': 'sol.tar.xz', 'noms': ['test-128-a_sp.dds']}]}}))
        flux = io.BytesIO(); Image.new('RGB', (128, 128), (120, 90, 60)).save(flux, format='PNG')
        donnees = {'s': 2, 't': 2, 'tiles': np.array([[0, 0, 65535, 65535]]*4)}
        def archive(path):
            if path.name == 'newbieland_zones.bnp':
                return SimpleNamespace(entries={'test.zonel': None}, read=lambda nom: b'zone')
            if path.name == 'jungle_bank.bnp':
                return SimpleNamespace(read=lambda nom: b'bank')
            return SimpleNamespace(entries={'test-128-a_sp.dds': None}, read=lambda nom: flux.getvalue())
        with patch('preparer_sol_detail_silan.BNP', side_effect=archive), \
             patch('preparer_sol_detail_silan.read_bank', return_value=([], [{'diffuse': 'test-128-a.tga'}])), \
             patch('preparer_sol_detail_silan.read_zone', return_value={'patches': [donnees]}):
            return preparer(projet, root/'client', user, lots, convertir)

    def test_diffuses_hd_non_reduites_et_anciens_uv_preserves(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            r = self.preparer_fixture(root, True)
            self.assertEqual(r['version'], 4)
            entree = r['textures'][0]
            for champ, couleur in (('image_origine', (120,90,60)), ('image_personnalisee', (30,220,40))):
                p = root/'projet'/entree[champ].removeprefix('res://')
                with Image.open(p) as im:
                    self.assertEqual(im.size, (128,128))
                    self.assertEqual(im.getpixel((64,64)), couleur)
            p = root/'projet'/entree['image_personnalisee'].removeprefix('res://')
            date = p.stat().st_mtime_ns
            self.preparer_fixture(root, True)
            self.assertEqual(p.stat().st_mtime_ns, date)
            with Image.open(root/'projet/modeles/silan/sol/test.png') as im:
                self.assertEqual(im.getpixel((0,0)), (120,90,60))
            self.assertFalse((root/'projet/modeles/silan/sol_detail/atlas_origine.png').exists())
            lointain=root/'projet'/r['zones']['res://modeles/silan/sol/test.png']['lointain_personnalise'].removeprefix('res://')
            with Image.open(lointain) as im:
                self.assertEqual(im.size,(128,128))
                # UV normalise du centre du patch : meme couleur que la source HD.
                self.assertEqual(im.getpixel((4,4)),(30,220,40))
                # Les cases des petits patches sont remplies jusque dans les
                # marges, au lieu de filtrer du noir dans les mipmaps.
                self.assertEqual(im.getpixel((60,60)),(30,220,40))

    def test_deux_transitions_utilisent_alpha_et_rotations_independantes(self):
        fichiers = {}
        def ajouter(nom, im):
            flux=io.BytesIO(); im.save(flux,format='PNG'); fichiers[nom]=flux.getvalue()
        ajouter('base-128-a_sp.dds',Image.new('RGB',(128,128),(200,0,0)))
        ajouter('herbe-128-a_sp.dds',Image.new('RGB',(128,128),(0,200,0)))
        ajouter('roche-128-a_sp.dds',Image.new('RGB',(128,128),(0,0,200)))
        alpha=Image.new('RGBA',(64,64),(255,255,255,0))
        alpha.paste((255,255,255,255),(0,0,32,64))
        ajouter('gauche_sp.dds',alpha)
        ajouter('demi_sp.dds',Image.new('RGBA',(64,64),(255,255,255,128)))
        bank=[{'diffuse':'base-128-a.tga'},
              {'diffuse':'herbe-128-a.tga','alpha':'gauche.tga','flags':1},
              {'diffuse':'roche-128-a.tga','alpha':'demi.tga','flags':0}]
        archive=SimpleNamespace(entries=fichiers,read=lambda n:fichiers[n])
        natif=TerrainTextures(source=archive,bank=bank)
        # Layer 1 : diffuse rot=1, alpha rot=2 ; layer 2 : demi opacite.
        row=[1<<2,0,1,2]
        im=natif.image_tuile(row)
        self.assertEqual(im.getpixel((10,10)),(100,0,100))
        self.assertEqual(im.getpixel((118,10)),(0,100,100))
        patch={'s':2,'t':2,'tiles':np.array([row]*4)}
        numeros={'base-128-a':0,'herbe-128-a':1,'roche-128-a':2}
        masques={'gauche':0,'demi':1}
        self.assertEqual(table_zone([patch],bank,numeros,1,masques).getpixel((1,1)),(2,1,1,2))
        self.assertEqual(table_zone([patch],bank,numeros,2,masques).getpixel((1,1)),(3,2,0,0))

    def test_quarts_et_rotations_reconstituent_une_image_256_continue(self):
        pixels=np.arange(256*256,dtype=np.uint32).reshape(256,256)
        im=Image.fromarray(np.stack([pixels%251,pixels//256,pixels%256],axis=-1).astype('uint8'))
        f=io.BytesIO(); im.save(f,format='PNG')
        natif=TerrainTextures(source=SimpleNamespace(entries={'test-256-a_sp.dds':True},read=lambda n:f.getvalue()),
                             bank=[{'diffuse':'test-256-a.tga'}])
        quarts=np.array([[0,3],[1,2]])
        for rot in range(4):
            resultat=Image.new('RGB',(256,256))
            for y in range(2):
                for x in range(2):
                    q=int(np.rot90(quarts,rot)[y,x])
                    resultat.paste(natif.tile(0,(q<<6)|rot),(x*128,y*128))
            self.assertEqual(resultat.tobytes(),tourner(im,rot).tobytes())

    def test_inventaire_ne_produit_aucun_fichier_hd(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            r = self.preparer_fixture(root, False)
            self.assertEqual(len(r['textures']), 1)
            self.assertFalse((root/'projet/modeles/silan/sol_detail').exists())
            self.assertFalse((root/'projet/donnees').exists())


if __name__ == '__main__':
    unittest.main()
