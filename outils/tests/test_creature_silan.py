import sys
from pathlib import Path
from types import SimpleNamespace as Objet
import unittest

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'silan'))
from creature_gltf import AXES, composer, convertir_matrice, decomposer, topologie, adapter_mrm, construire, interpoler_poses


class CreatureTests(unittest.TestCase):
    def test_axes_et_inverse_bind_conservent_le_skin(self):
        p = np.array([.4, -.3, .7, 1.])
        monde = composer([.2, .3, -.1], [.2, .7, -.1, .5], [1.2, .8, 1.1])
        inv_bind = np.linalg.inv(composer([-.1, .2, .6], [0, 0, 1, 0], [1, 1, 1]))
        np.testing.assert_allclose(convertir_matrice(monde) @ convertir_matrice(inv_bind) @ AXES @ p,
                                   AXES @ monde @ inv_bind @ p, atol=1e-12)
        self.assertAlmostEqual(np.linalg.det(AXES), 1.)

    def test_trs_rotation_180_et_echelles(self):
        for q in ([1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [.1, -.3, .4, .8]):
            m = composer([1, 2, 3], q, [1, .8, 1.3])
            np.testing.assert_allclose(composer(*decomposer(m)), m, atol=1e-12)

    def test_cisaillement_refuse(self):
        m = np.eye(4)
        m[0, 1] = .1
        with self.assertRaisesRegex(ValueError, 'Cisaillement'):
            decomposer(m)

    def test_miroir_echelle_negative(self):
        m = composer([1, 2, 3], [.1, -.3, .4, .8], [1, .8, 1.3])
        m[:3, 0] *= -1
        t, q, s = decomposer(m)
        self.assertLess(s[0], 0)
        np.testing.assert_allclose(composer(t, q, s), m, atol=1e-12)

    def test_cisaillement_approche(self):
        m = np.eye(4)
        m[0, 1] = .1
        t, q, s = decomposer(m, approcher=True)
        self.assertLess(np.abs(composer(t, q, s)-m).max(), .1)

    def test_geomorph_fin_et_compaction(self):
        lod = Objet(n_wedges=8, geomorphs=[(6, 4), (7, 5)],
                    rdr_passes=[Objet(material_id=2, indices=[0, 1, 7])])
        utilises, passes = topologie(Objet(lods=[lod]))
        self.assertEqual(utilises, [4, 5, 7])
        self.assertEqual(passes, [(2, [0, 1, 2])])

    def test_visage_garde_les_poids_flottants(self):
        vb = Objet(num_verts=1, positions=[(.1, .2, .3)], normals=[(0, 0, 1)],
                   channels={'TexCoord0': [(.25, .75)]})
        g = Objet(skinned=True, vertex_buffer=vb, skin_weights=[((0, 1, 0, 0), (.12345, .87655, 0, 0))],
                  bones_name=['a', 'b'], lods=[])
        v = adapter_mrm(Objet(geom=g)).geom.packed_vertices[0]
        np.testing.assert_allclose(v.weights/255., [.12345, .87655, 0, 0], atol=1e-15)
        self.assertEqual(v.decompact_pos(1), (.1, .2, .3))
        g.skinned = False
        with self.assertRaises(ValueError):
            adapter_mrm(Objet(geom=g))

    def test_poses_globales_preservent_unherit_scale(self):
        # Parent et enfant globaux representables, relation locale cisaillee.
        parent = composer([0, 0, 0], [0, 0, 0, 1], [2, 1, 1])
        enfant = composer([1, 0, 0], [0, 0, .3, .9539392014], [1, 1, 1])
        with self.assertRaises(ValueError):
            decomposer(np.linalg.solve(parent, enfant))
        bones = [Objet(name=n, father_id=i-1, inv_bind_pos=Objet(rot=None, trans=None)) for i,n in enumerate(['a','b'])]
        vb = Objet(num_verts=3, positions=[(0,0,0),(1,0,0),(0,1,0)], normals=[(0,0,1)]*3,
                   channels={'TexCoord0': [(0,0),(1,0),(0,1)]})
        g = Objet(skinned=True, vertex_buffer=vb, skin_weights=[((0,1,0,0),(.4,.6,0,0))]*3,
                  bones_name=['a','b'], lods=[Objet(n_wedges=3, geomorphs=[], rdr_passes=[Objet(material_id=0, indices=[0,1,2])])])
        mesh = adapter_mrm(Objet(geom=g)); sk = Objet(bones=bones)
        doc, _, _, samples = construire(mesh, sk, {'repos': object(), 'lateral': object()}, lambda *_: {'a':parent,'b':enfant},
                                       lambda _: 1., 1., [{}], [], fps={'repos':2, 'lateral':4}, globales=True)
        self.assertEqual(len(samples['repos'][0]), 3)
        self.assertEqual(len(samples['lateral'][0]), 5)
        self.assertEqual(doc['nodes'][0]['children'], [1,2,3])
        self.assertNotIn('children', doc['nodes'][2])
        result = interpoler_poses(sk, samples['repos'], .37, globales=True)
        np.testing.assert_allclose(result[1], convertir_matrice(enfant), atol=1e-12)


if __name__ == '__main__':
    unittest.main()
