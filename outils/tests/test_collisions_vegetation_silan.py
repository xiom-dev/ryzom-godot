"""PACS : source native, dimensions et obstacles lateraux uniquement."""
import hashlib
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from preparer_collisions_vegetation_silan import lire_primitives, preparer


def bloc(type_nel=1, length='2.5 0', **champs):
    fields={'VERSION':1,'LENGTH':length,'HEIGHT':8,'TYPE':type_nel,
            'TRIGGER':0,'OBSTACLE':1,'OCCLUSION_MASK':1,'COLLISION_MASK':0,
            'POSITION':'1 -2 -3','ORIENTATION':0.4}
    fields.update(champs)
    return ('<PRIMITIVE_BLOCK><CHECK>1262637648</CHECK><VERSION>0</VERSION>'
            '<PRIMITIVES><VECTOR size="1"><ELM>'+
            ''.join(f'<{k}>{v}</{k}>' for k,v in fields.items())+
            '</ELM></VECTOR></PRIMITIVES></PRIMITIVE_BLOCK>').encode()


class CollisionsVegetation(unittest.TestCase):
    def test_dimensions_masques_et_repere_natif(self):
        p=lire_primitives(bloc())[0]
        self.assertEqual(p['type'],'cylindre_ouvert')
        self.assertEqual(p['longueurs'],[2.5,0])
        self.assertEqual(p['hauteur'],8)
        self.assertEqual(p['position_nel'],[1,-2,-3])
        self.assertEqual(p['collision_mask_nel'],0) # statique reste obstacle
        b=lire_primitives(bloc(0,'7 3'))[0]
        self.assertEqual((b['type'],b['longueurs'],b['orientation_nel']),('boite_ouverte',[7,3],0.4))

    def test_non_obstacles_ignores_et_formats_non_portes_refuses(self):
        self.assertEqual(lire_primitives(bloc(OBSTACLE=0)),[])
        self.assertEqual(lire_primitives(bloc(OCCLUSION_MASK=2)),[])
        for data in [bloc(TYPE=2),bloc(TRIGGER=256),bloc(HEIGHT='nan'),bloc(length='2 1'),bloc(0,'2 -1')]:
            with self.subTest(data=data),self.assertRaises(ValueError):lire_primitives(data)
        with self.assertRaisesRegex(ValueError,'Nombre'):lire_primitives(bloc().replace(b'size="1"',b'size="2"'))

    def test_provenance_casse_filtrage_et_ecriture_idempotente(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)/'projet';client=Path(temp)/'client'
            (root/'donnees/silan').mkdir(parents=True);client.mkdir()
            (client/'jungle_pacs_prim.bnp').touch()
            nom='fo_arbre.shape';source=root/'donnees/silan/monde.json'
            monde={'modeles':{nom:{'etat':'converti'},'fo_absent.shape':{'etat':'absent'}},
                   'groupes':[{'instances':[{'Name':'FO_ARBRE.SHAPE'},{'Name':nom,'Visible':False},
                                            {'Name':'fo_absent.shape'},{'Name':nom}]}]}
            source.write_text(json.dumps(monde));avant=source.read_bytes()
            def archive(path):return SimpleNamespace(path=path,entries={'fo_arbre.pacs_prim':None},read=lambda n:bloc())
            with patch('preparer_collisions_vegetation_silan.BNP',side_effect=archive):
                r=preparer(root,client)
                cible=root/'donnees/silan/collisions_vegetation.json'
                self.assertFalse(cible.exists())
                preparer(root,client,True);date=cible.stat().st_mtime_ns
                preparer(root,client,True);self.assertEqual(date,cible.stat().st_mtime_ns)
            self.assertEqual(r['instances'],2)
            self.assertEqual(r['sha256_monde'],hashlib.sha256(avant).hexdigest())
            self.assertEqual(r['modeles'][nom]['source']['sha256'],hashlib.sha256(bloc()).hexdigest())
            self.assertEqual(source.read_bytes(),avant)


if __name__=='__main__':unittest.main()
