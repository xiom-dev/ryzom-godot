"""Les references publiques sont examinees avant activation dans le jeu."""
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from analyser_primitives_silan import analyser
from test_placements_silan import CATALOGUE, XML

MONDE = {'origine_nel': [10276.9912109375, -11755.29296875, 0],
         'zones': [{'min': [-100, -5, -100], 'max': [100, 20, 100]}]}


class AnalysePrimitives(unittest.TestCase):
    def test_propositions_distinguent_hors_carte_et_conservent_sources(self):
        with tempfile.TemporaryDirectory() as temporaire:
            p = Path(temporaire)
            (p/'urban.primitive').write_text(XML)
            (p/'autre.primitive').write_text(XML.replace('10286.9912109375', '20286.9912109375'))
            rapport = analyser(p, CATALOGUE, MONDE)
            self.assertEqual(rapport['fichiers_examines'], 2)
            self.assertEqual(rapport['objets_resolus'], 2)
            self.assertEqual(rapport['objets_dans_rectangle_carte'], 1)
            self.assertEqual(rapport['sheets_exclues'], {'chiang': 2})
            for objet in rapport['placements']:
                self.assertIn('sha256', objet['source'])
                self.assertIn('chemin', objet['source'])
            self.assertEqual((p/'urban.primitive').read_text(), XML)
            self.assertFalse((p/'placements_camp.json').exists())
            json.dumps(rapport, allow_nan=False)

    def test_fichier_invalide_signale_sans_masquer_les_autres(self):
        with tempfile.TemporaryDirectory() as temporaire:
            p = Path(temporaire)
            (p/'urban.primitive').write_text(XML)
            (p/'invalide.primitive').write_text('<PRIMITIVES>')
            rapport = analyser(p, CATALOGUE, MONDE)
            self.assertEqual(rapport['objets_resolus'], 1)
            self.assertEqual(len(rapport['erreurs']), 1)


if __name__ == '__main__':
    unittest.main()
