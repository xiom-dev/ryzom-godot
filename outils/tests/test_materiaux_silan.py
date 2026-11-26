"""Regression : le bois opaque partage une texture alpha avec des decoupes."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'silan'))
from materiaux import appliquer_surface_nel


class SurfacesNeL(unittest.TestCase):
    def test_bois_et_decoupe_utilisent_la_meme_texture(self):
        # Cas reel de la tente Fyros : slots 1 (bois) et 2 (decoupe).
        for flags, mode in [(20, 'OPAQUE'), (532, 'MASK')]:
            with self.subTest(flags=flags):
                m = {'alphaMode': 'MASK', 'alphaCutoff': 0.5,
                     'doubleSided': True,
                     'pbrMetallicRoughness': {'baseColorTexture': {'index': 1}},
                     'extras': {'nel_materiau': {'_Flags': flags, '_AlphaTestThreshold': 0.37}}}
                appliquer_surface_nel(m)
                self.assertEqual(m['alphaMode'], mode)
                self.assertFalse(m['doubleSided'])
                self.assertEqual(m['pbrMetallicRoughness']['baseColorTexture'], {'index': 1})
                if mode == 'MASK':
                    self.assertEqual(m['alphaCutoff'], 0.37)
                else:
                    self.assertNotIn('alphaCutoff', m)

    def test_decoupe_double_face_ne_devient_pas_opaque(self):
        # Les autres tentes contiennent de vraies decoupes double face.
        m = {'extras': {'nel_materiau': {'_Flags': 788, '_AlphaTestThreshold': 0.5}}}
        appliquer_surface_nel(m)
        self.assertEqual(m['alphaMode'], 'MASK')
        self.assertTrue(m['doubleSided'])
        self.assertEqual(m['alphaCutoff'], 0.5)

    def test_karavan_alpha_speculaire_ne_decoupe_pas_la_tente(self):
        # Le flag alpha test est present, mais l'alpha de la texture 0 est
        # un poids de reflet dans le shader Specular NeL a deux passes.
        source = {'_Flags': 8724, '_ShaderType': 'Specular', '_AlphaTestThreshold': 0.5}
        m = {'alphaMode': 'MASK', 'alphaCutoff': 0.5,
             'extras': {'nel_materiau': source.copy()}}
        appliquer_surface_nel(m)
        self.assertEqual(m['alphaMode'], 'OPAQUE')
        self.assertNotIn('alphaCutoff', m)
        self.assertEqual(m['extras']['nel_materiau'], source)
        self.assertIn('reste_a_porter', m['extras']['nel_rendu'])


if __name__ == '__main__':
    unittest.main()
