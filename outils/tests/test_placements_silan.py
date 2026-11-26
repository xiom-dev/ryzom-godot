"""Verification des placements XML sans lire ni modifier le client Ryzom."""
import json
import copy
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from importer_placements_silan import importer

CATALOGUE={'version':1,'alias':{
    'object_tent_fyros.creature':{'modele':'ge_mission_tente_fy.shape'}},
    'modeles':{'ge_mission_tente_fy.shape':{'etat':'converti','scene':'res://modele.gltf'}}}
XML='''<PRIMITIVES VERSION="1"><ROOT_PRIMITIVE TYPE="CPrimNode">
<CHILD TYPE="CPrimNode">
 <PROPERTY TYPE="string"><NAME>sheet_client</NAME><STRING>object_tent_fyros</STRING></PROPERTY>
 <CHILD TYPE="CPrimPoint"><PT X="10286.9912109375" Y="-11775.29296875" Z="3"/>
  <ANGLE VALUE="1.5707963267948966"/>
  <PROPERTY TYPE="string"><NAME>name</NAME><STRING>tente_a</STRING></PROPERTY>
  <PROPERTY TYPE="string"><NAME>scale</NAME><STRING>2 3 4</STRING></PROPERTY>
 </CHILD>
</CHILD>
<CHILD TYPE="CPrimPoint"><PT X="1" Y="2" Z="0"/>
 <PROPERTY TYPE="string"><NAME>class</NAME><STRING>npc_bot</STRING></PROPERTY>
 <PROPERTY TYPE="string"><NAME>sheet_client</NAME><STRING>chiang</STRING></PROPERTY>
</CHILD>
</ROOT_PRIMITIVE></PRIMITIVES>'''

class Placements(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.file=Path(self.temp.name)/'urban_newbieland.primitive'
        self.file.write_text(XML)

    def test_position_rotation_and_inherited_sheet(self):
        r=importer([self.file,self.file],CATALOGUE)
        self.assertEqual(len(r['placements']),1)
        p=r['placements'][0]
        self.assertEqual(p['position_nel'],[10286.9912109375,-11775.29296875,3])
        self.assertAlmostEqual(p['rotation_z_nel'],1.5707963267948966)
        self.assertEqual(p['echelle_nel'],[2,3,4])
        self.assertEqual(p['modele'],'ge_mission_tente_fy.shape')
        self.assertFalse(p['poser_sur_sol'])
        self.assertEqual(len(r['exclus']),1)
        self.assertEqual(p['id'],importer([self.file],CATALOGUE)['placements'][0]['id'])
        self.assertEqual(self.file.read_text(),XML)

    def test_height_strategy_is_explicit(self):
        self.file.write_text(XML.replace('Z="3"','Z="0"'))
        self.assertFalse(importer([self.file],CATALOGUE)['placements'][0]['poser_sur_sol'])
        self.assertTrue(importer([self.file],CATALOGUE,'si-zero')['placements'][0]['poser_sur_sol'])

    def test_native_sheet_scale_and_traversability(self):
        c = copy.deepcopy(CATALOGUE)
        c['alias']['object_tent_fyros.creature'].update(echelle_sheet=2.5,traversable=True)
        p = importer([self.file],c)['placements'][0]
        self.assertEqual(p['echelle_nel'],[5.0,7.5,10.0])
        self.assertFalse(p['collision_active'])

    def test_invalid_numbers_and_scale_rejected(self):
        for original,replacement in [('X="10286.9912109375"','X="nan"'),
            ('2 3 4','2 0 4'),('VALUE="1.5707963267948966"','VALUE="inf"')]:
            with self.subTest(replacement=replacement):
                self.file.write_text(XML.replace(original,replacement))
                with self.assertRaises(ValueError):importer([self.file],CATALOGUE)

    def test_unknown_npc_not_replaced(self):
        r=importer([self.file],{'modeles':{},'alias':{}})
        self.assertEqual(r['placements'],[])
        self.assertEqual(len(r['exclus']),2)

    def test_xml_entities_rejected(self):
        self.file.write_text('<!DOCTYPE PRIMITIVES [<!ENTITY x SYSTEM "file:///etc/passwd">]>'+XML)
        with self.assertRaises(ValueError):importer([self.file],CATALOGUE)

    def test_empty_import_preserves_output(self):
        catalogue=Path(self.temp.name)/'catalogue.json'
        catalogue.write_text(json.dumps({'modeles':{},'alias':{}}))
        output=Path(self.temp.name)/'placements.json';output.write_text('existant')
        script=Path(__file__).resolve().parents[1]/'importer_placements_silan.py'
        r=subprocess.run([sys.executable,str(script),str(self.file),'--catalogue',str(catalogue),
            '--sortie',str(output)],capture_output=True,text=True)
        self.assertNotEqual(r.returncode,0)
        self.assertEqual(output.read_text(),'existant')

if __name__=='__main__':unittest.main()
