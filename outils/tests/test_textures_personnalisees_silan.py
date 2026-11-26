"""Conservation de l'alpha et refus de choisir arbitrairement entre variantes."""
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest

from PIL import Image
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from preparer_textures_personnalisees_silan import preparer


class TexturesPersonnalisees(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        p = Path(self.temp.name)
        self.root, self.user, self.paquets = p/'projet', p/'user', p/'paquets'
        self.native = self.root/'modeles/silan/textures/bois.png'
        self.native.parent.mkdir(parents=True)
        self.user.mkdir(); self.paquets.mkdir()
        Image.new('RGBA',(2,2),(120,80,40,0)).save(self.native)
        Image.new('RGBA',(4,4),(180,110,50,37)).save(self.user/'Bois.dds')
        self.index = {'version':'test', 'jeux': {'hd':[{'nom':'hd-001.tar.xz','noms':['bois.dds']}],
                      'event':[{'nom':'event-001.tar.xz','noms':['neige.dds']}]}}
        (self.paquets/'textures.json').write_text(json.dumps(self.index))

    def test_conversion_preserve_pixels_et_natif_et_reste_idempotente(self):
        avant = hashlib.sha256(self.native.read_bytes()).hexdigest()
        r = preparer(self.root,self.user,self.paquets,convertir=True)
        self.assertEqual(len(r['textures']),1)
        entree = r['textures']['res://modeles/silan/textures/bois.png']
        cible = self.root/entree['personnalisee'].removeprefix('res://')
        with Image.open(cible) as im:
            self.assertEqual(im.size,(4,4))
            self.assertEqual(im.getpixel((0,0)),(180,110,50,37))
        self.assertEqual(hashlib.sha256(self.native.read_bytes()).hexdigest(),avant)
        date = cible.stat().st_mtime_ns
        preparer(self.root,self.user,self.paquets,convertir=True)
        self.assertEqual(cible.stat().st_mtime_ns,date)

    def test_inventaire_seul_ne_cree_pas_de_profil_et_exclut_evenements(self):
        Image.new('RGB',(2,2),'white').save(self.native.parent/'neige.png')
        Image.new('RGB',(4,4),'white').save(self.user/'neige.dds')
        r = preparer(self.root,self.user,self.paquets)
        self.assertEqual(len(r['textures']),1)
        self.assertIn('neige.png',r['sans_remplacement'])
        self.assertFalse((self.root/'donnees').exists())
        self.assertFalse((self.root/'modeles/silan/textures_personnalisees').exists())

    def test_deux_fichiers_differents_conservent_la_texture_native(self):
        Image.new('RGBA',(4,4),'red').save(self.user/'bois.dds')
        r = preparer(self.root,self.user,self.paquets,convertir=True)
        self.assertEqual(r['textures'],{})
        self.assertEqual(r['ambigues'][0]['texture'],'bois.png')
        self.assertEqual(len(r['ambigues'][0]['candidats']),2)


if __name__ == '__main__':
    unittest.main()
