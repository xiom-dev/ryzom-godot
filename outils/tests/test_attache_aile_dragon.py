"""Retouche locale du dragon : cote droit et deformations animes preserves."""
import hashlib
import json
from pathlib import Path
import shutil
import sys
import tempfile
import unittest

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from corriger_attache_aile_dragon import (MODELE, MARQUE, acces, attributs_corps,
    corriger, donnees_preservees, positions_animees)


class AttacheAileDragon(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.doc = json.loads(MODELE.read_text())
        cls.data = (MODELE.parent/cls.doc['buffers'][0]['uri']).read_bytes()
        cls.rapport = cls.doc['extras'][MARQUE]
        cls.attr = attributs_corps(cls.doc)['attributes']

    def test_donnees_hors_retouche_et_normales(self):
        self.assertEqual(hashlib.sha256(self.data).hexdigest(), self.rapport['sha256_apres'])
        self.assertEqual(donnees_preservees(self.doc, self.data), self.rapport['sha256_donnees_preservees'])
        p = acces(self.doc, self.data, self.attr['POSITION'])
        n = acces(self.doc, self.data, self.attr['NORMAL'])
        droite = positions_animees(self.doc, self.data)[:, 0] >= 0.
        self.assertEqual(hashlib.sha256(p[droite].tobytes()+n[droite].tobytes()).hexdigest(), self.rapport['sha256_cote_droit'])
        np.testing.assert_allclose(np.linalg.norm(n, axis=1), 1., atol=1e-5)

    def test_localisation_et_stabilite_sur_les_trois_animations(self):
        reference = bytearray(self.data)
        p = acces(self.doc, reference, self.attr['POSITION'])
        indices = np.array([ligne[0] for ligne in self.rapport['positions_avant']], dtype=int)
        p[indices] = np.array([ligne[1:] for ligne in self.rapport['positions_avant']])
        self.assertEqual(len(indices), self.rapport['sommets'])
        self.assertLess(len(indices), len(p)*.05)
        idle = positions_animees(self.doc, reference)[indices]
        self.assertTrue(np.all(idle[:, 0] < 0.) and np.all(idle[:, 0] > -.8))
        self.assertTrue(np.all(idle[:, 1] > 1.2) and np.all(idle[:, 1] < 2.5))
        exterieur = np.ones(len(p), dtype=bool)
        exterieur[indices] = False
        maximum = 0.
        for animation in self.doc['animations']:
            duree = acces(self.doc, self.data, animation['samplers'][0]['input'])[-1, 0]
            for t in np.linspace(0., duree, 9):
                avant = positions_animees(self.doc, reference, animation['name'], t)
                apres = positions_animees(self.doc, self.data, animation['name'], t)
                self.assertTrue(np.isfinite(apres).all())
                np.testing.assert_array_equal(apres[exterieur], avant[exterieur])
                maximum = max(maximum, float(np.linalg.norm(apres-avant, axis=1).max()))
        self.assertGreater(maximum, .05)
        self.assertLessEqual(maximum, .42, 'La retouche est amplifiee pendant un battement')

    def test_idempotence_et_binaire_altere_refuse(self):
        with tempfile.TemporaryDirectory() as tmp:
            dossier = Path(tmp)
            chemin = dossier/MODELE.name
            binaire = dossier/self.doc['buffers'][0]['uri']
            shutil.copyfile(MODELE, chemin)
            binaire.write_bytes(self.data)
            avant = (chemin.read_bytes(), binaire.read_bytes())
            self.assertTrue(corriger(chemin, appliquer=True)['deja_applique'])
            self.assertEqual((chemin.read_bytes(), binaire.read_bytes()), avant)
            binaire.write_bytes(self.data[:-1]+bytes([self.data[-1]^1]))
            with self.assertRaisesRegex(ValueError, 'binaire modifie'):
                corriger(chemin, appliquer=True)


if __name__ == '__main__':
    unittest.main()
