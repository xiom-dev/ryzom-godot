"""La copie finale preserve les archives precedentes en cas d'echec de copie."""
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import exporter_demo


class CopiesArchives(unittest.TestCase):
    def preparer(self, racine):
        sortie, site = racine / 'construction', racine / 'site'
        sortie.mkdir()
        site.mkdir()
        archives = []
        for nom in ['Silan-linux.zip', 'Silan-windows.zip', 'Silan-sources.zip']:
            archive = sortie / nom
            archive.write_bytes(('nouvelle version ' + nom).encode())
            (site / nom).write_bytes(('ancienne version ' + nom).encode())
            archives.append(archive)
        (site / 'page.html').write_text('page existante')
        return archives, site

    def test_remplacement_sans_modifier_les_archives_liees(self):
        with tempfile.TemporaryDirectory() as temporaire:
            racine = Path(temporaire)
            archives, site = self.preparer(racine)
            ancienne = racine / 'archive-a-conserver.zip'
            ancienne.hardlink_to(site / 'Silan-linux.zip')
            contenu_ancien = ancienne.read_bytes()
            cibles = exporter_demo.copier_archives(archives, site)
            self.assertEqual(cibles, [site / p.name for p in archives])
            for archive, cible in zip(archives, cibles):
                self.assertEqual(cible.read_bytes(), archive.read_bytes())
            self.assertEqual(ancienne.read_bytes(), contenu_ancien)
            self.assertEqual((site / 'page.html').read_text(), 'page existante')
            self.assertEqual(len(list(site.iterdir())), 4)

    def test_copie_interrompue_conserve_toutes_les_anciennes_archives(self):
        with tempfile.TemporaryDirectory() as temporaire:
            archives, site = self.preparer(Path(temporaire))
            anciens = {p.name: p.read_bytes() for p in site.iterdir()}
            copier = exporter_demo.shutil.copy2
            def interrompre(source, cible):
                if source.name == 'Silan-windows.zip':
                    raise OSError('disque plein simule')
                return copier(source, cible)
            with patch.object(exporter_demo.shutil, 'copy2', side_effect=interrompre):
                with self.assertRaises(OSError):
                    exporter_demo.copier_archives(archives, site)
            self.assertEqual({p.name: p.read_bytes() for p in site.iterdir()}, anciens)

    def test_copie_alteree_refusee_avant_remplacement(self):
        with tempfile.TemporaryDirectory() as temporaire:
            archives, site = self.preparer(Path(temporaire))
            anciens = {p.name: p.read_bytes() for p in site.iterdir()}
            with patch.object(exporter_demo.shutil, 'copy2', side_effect=lambda source, cible: cible.write_bytes(b'tronque')):
                with self.assertRaisesRegex(OSError, 'Copie incorrecte'):
                    exporter_demo.copier_archives(archives, site)
            self.assertEqual({p.name: p.read_bytes() for p in site.iterdir()}, anciens)


if __name__ == '__main__':
    unittest.main()
