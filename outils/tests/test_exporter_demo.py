#!/usr/bin/env python3
"""Tests de l'exporteur sans Godot : lecteur .pck et garde-fou de confidentialite.

Le garde-fou verifier_rien_de_prive doit refuser tout paquet contenant un
chemin ou un texte prive du camp (donnees locales) :
le vrai .pck de la demo du 16/11 contient encore donnees/silan/placements_camp.json.
"""

import hashlib
import json
from pathlib import Path
import struct
import sys
import tempfile
import unittest
import zipfile

PROJET = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(PROJET / "outils"))
sys.path.insert(0, str(PROJET / "outils" / "silan"))
import pck
import exporter_demo as ex

PCK_DEMO = PROJET / "export/demo-20261116-080533/linux/Silan.pck"


def fabriquer_pck(chemin, fichiers):
    """Ecrit un petit .pck valide (format 4) : dict nom -> octets."""
    file_base = 40
    contenu = bytearray()
    entrees = []
    for nom, octets in fichiers.items():
        # Drapeau 0x2 pose : les positions du repertoire sont relatives a file_base.
        entrees.append((nom, len(contenu), len(octets), hashlib.md5(octets).digest()))
        contenu.extend(octets)
    dir_offset = file_base + len(contenu)
    repertoire = struct.pack("<I", len(entrees))
    for nom, off, taille, md5 in entrees:
        brut = nom.encode("utf-8") + b"\0"
        while len(brut) % 4:
            brut += b"\0"
        repertoire += struct.pack("<I", len(brut)) + brut + struct.pack("<QQ", off, taille) + md5 + struct.pack("<I", 0)
    en_tete = struct.pack("<4s5IQQ", b"GDPC", 4, 4, 7, 2, 2, file_base, dir_offset)
    Path(chemin).write_bytes(en_tete + bytes(contenu) + repertoire)


class TestPck(unittest.TestCase):
    def test_petit_pck(self):
        with tempfile.TemporaryDirectory() as tmp:
            chemin = Path(tmp) / "test.pck"
            fichiers = {"a.txt": b"bonjour", "dossier/b.bin": bytes(range(256)), "c.json": b"{}"}
            fabriquer_pck(chemin, fichiers)
            entrees = pck.lister(chemin)
            self.assertEqual(len(entrees), 3)
            for nom, octets in fichiers.items():
                self.assertEqual(pck.lire(chemin, nom), octets)
                entree = next(e for e in entrees if e["chemin"] == nom)
                self.assertEqual(entree["md5"], hashlib.md5(octets).hexdigest())

    def test_vrai_pck_demo(self):
        if not PCK_DEMO.exists():
            self.skipTest("export/demo-20261116-080533/linux/Silan.pck absent")
        entrees = pck.lister(PCK_DEMO)
        self.assertEqual(len(entrees), 4164)
        self.assertTrue(any(e["chemin"] == "donnees/silan/placements_camp.json" for e in entrees))

    def test_refus_non_pck(self):
        with tempfile.TemporaryDirectory() as tmp:
            mauvais = Path(tmp) / "x.pck"
            mauvais.write_bytes(b"NOPE" + bytes(100))
            with self.assertRaises(ValueError):
                pck.lister(mauvais)


class TestGardeFou(unittest.TestCase):
    def test_refuse_vrai_pck_demo(self):
        # Le .pck du 16/11 contient encore le camp : le garde-fou doit le refuser.
        if not PCK_DEMO.exists():
            self.skipTest("pck de demo absent")
        with self.assertRaises(SystemExit):
            ex.verifier_archive(PCK_DEMO)

    def test_refuse_chemin_prive(self):
        with tempfile.TemporaryDirectory() as tmp:
            chemin = Path(tmp) / "faux.pck"
            fabriquer_pck(chemin, {"scenes/ile_depart/x.tscn.remap": b"x"})
            with self.assertRaises(SystemExit):
                ex.verifier_archive(chemin)

    def test_refuse_texte_prive(self):
        with tempfile.TemporaryDirectory() as tmp:
            chemin = Path(tmp) / "faux.pck"
            fabriquer_pck(chemin, {"donnees/x.json": b"voir fauna_newbieland.primitive ici"})
            with self.assertRaises(SystemExit):
                ex.verifier_archive(chemin)

    def test_accepte_primitive_publique(self):
        ex.verifier_rien_de_prive(
            ["donnees/silan/sources_reference/botobjects_newbieland.primitive"], lambda n: b"")

    def test_listes_sans_exclusions(self):
        for r in ex.ressources():
            self.assertFalse(ex.chemin_prive(r), r)
        with tempfile.TemporaryDirectory() as tmp:
            ex.SORTIE = Path(tmp)
            code = ex.archive_code()
            with zipfile.ZipFile(code) as z:
                noms = z.namelist()
                self.assertLess(code.stat().st_size, 2 * 1024**2)
            for n in noms:
                self.assertFalse(ex.chemin_prive(n.removeprefix("Silan-code/")), n)
            sources = ex.archive_sources(ex.ressources())
            with zipfile.ZipFile(sources) as z:
                for n in z.namelist():
                    self.assertFalse(ex.chemin_prive(n.removeprefix("Silan-sources/")), n)

    def test_essai_nom_et_base(self):
        self.assertTrue(ex.nom_essai_valide("eau"))
        self.assertTrue(ex.nom_essai_valide("eau-2"))
        for mauvais in ("Eau", "eau 2", "-eau", "eau-", ""):
            self.assertFalse(ex.nom_essai_valide(mauvais), mauvais)
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(SystemExit):
                ex.verifier_base(tmp)  # base absente
            base = Path(tmp) / "base"
            base.mkdir()
            paquet = base / "Silan.pck"
            fabriquer_pck(paquet, {"a.txt": b"x"})
            (base / "base.json").write_text(json.dumps(
                {"identifiant": "20261118-0900", "sha256": "faux", "taille": 1}))
            with self.assertRaises(SystemExit):
                ex.verifier_base(base)  # sha256 faux
            (base / "base.json").write_text(json.dumps(
                {"identifiant": "20261118-0900",
                 "sha256": hashlib.sha256(paquet.read_bytes()).hexdigest(),
                 "taille": paquet.stat().st_size}))
            self.assertEqual(ex.verifier_base(base), "20261118-0900")


if __name__ == "__main__":
    unittest.main()
