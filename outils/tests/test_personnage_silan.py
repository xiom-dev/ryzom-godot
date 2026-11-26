"""Reperes de nage et variantes des reflets du personnage natif."""
import copy
import hashlib
import io
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from importer_personnage_silan import (clip_racines_natives, instance_nage,
    module_pynel, decrire_materiau, preparer_reflets)


class ReperesNage(unittest.TestCase):
    def test_racine_native_explicite_sans_modifier_les_sources(self):
        anim = module_pynel('ryzom_animation')
        position = anim.Vector3(0, 0, 0)
        rotation = anim.Quaternion(0, 0, 0, 1)
        root = SimpleNamespace(name='Racine', father_id=-1,
                               default_pos=position, default_rot_quat=rotation)
        enfant = SimpleNamespace(name='Enfant', father_id=0)
        clip = anim.Animation('nage', {}, [])
        copie = clip_racines_natives(clip, SimpleNamespace(bones=[root, enfant]))
        self.assertEqual(clip.tracks, [])
        self.assertEqual(clip.id_by_name, {})
        self.assertEqual(set(copie.id_by_name), {'Racine.pos', 'Racine.rotquat'})
        self.assertEqual(anim.evaluate_track(copie.tracks[0], .4), position)
        self.assertEqual(anim.evaluate_track(copie.tracks[1], .4), rotation)
        # Une piste vraiment animee doit rester prioritaire sur la valeur de repos.
        copie.tracks[0] = anim.Track('CTrackDefaultVector', value=anim.Vector3(1, 2, 3))
        seconde = clip_racines_natives(copie, SimpleNamespace(bones=[root]))
        self.assertEqual(anim.evaluate_track(seconde.tracks[0], .4), anim.Vector3(1, 2, 3))

    def test_instance_conserve_hauteur_et_inclinaison_sans_trajet_horizontal(self):
        anim = module_pynel('ryzom_animation')
        clip = anim.Animation('nage', {'pos': 0, 'rotquat': 1}, [
            anim.Track('CTrackDefaultVector', value=anim.Vector3(7, -8, .85)),
            anim.Track('CTrackDefaultQuat', value=anim.Quaternion(2**-.5, 0, 0, 2**-.5))])
        m = instance_nage(clip, .5)
        np.testing.assert_allclose(m@[0, 0, 1, 1], [0, -1, .85, 1], atol=1e-12)
        np.testing.assert_allclose(m@[1, 0, 0, 1], [1, 0, .85, 1], atol=1e-12)


class RefletsPersonnage(unittest.TestCase):
    def materiau(self):
        face = SimpleNamespace(class_name='CTextureMultiFile', file_name='nospec.tga',
            file_names=['nospec.tga', 'spec_base.tga', 'spec_luxe.tga'])
        cube = SimpleNamespace(class_name='CTextureCube', sub_textures=[copy.deepcopy(face) for _ in range(6)])
        return SimpleNamespace(shader_type=4, flags=8212, alpha_test_threshold=.5,
            textures=[None, cube], tex_user_mat={}, tex_coord_gen_mode=0)

    def test_variante_de_fiche_sur_les_six_faces_sans_mutation(self):
        m = self.materiau(); avant = copy.deepcopy(m)
        for indice, nom in enumerate(['nospec.tga', 'spec_base.tga', 'spec_luxe.tga']):
            source = decrire_materiau(m, indice)
            self.assertEqual([f['_FileName'] for f in source['_Textures'][1]['_Textures']], [nom]*6)
            self.assertEqual(source['variante_fiche'], indice)
        self.assertEqual(m, avant)
        with self.assertRaisesRegex(ValueError, 'Variante'):
            decrire_materiau(m, 3)
        m.tex_user_mat = {1: object()}
        with self.assertRaisesRegex(ValueError, 'Matrice'):
            decrire_materiau(m, 2)

    def test_faces_distinctes_et_types_non_portes_refuses(self):
        m = self.materiau()
        m.textures[1].sub_textures[0].file_names[2] = 'autre.tga'
        with self.assertRaisesRegex(ValueError, 'faces distinctes'):
            decrire_materiau(m, 2)
        m.textures[1].class_name = 'CTextureFile'
        with self.assertRaisesRegex(ValueError, 'Cubemap'):
            decrire_materiau(m, 2)

    def test_pixels_rgb_meme_avec_alpha_nul_provenance_et_chemins(self):
        flux = io.BytesIO(); Image.new('RGBA', (4, 4), (70, 120, 180, 0)).save(flux, format='PNG')
        data = flux.getvalue()
        client = SimpleNamespace(lire=lambda nom: data,
            sources={'spec_luxe.dds': {'archive': 'characters_maps_hr.bnp'}})
        doc = {'materials': [{'name': 'body_0', 'doubleSided': False,
            'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}},
            'extras': {'nel_materiau': decrire_materiau(self.materiau(), 2)}}],
            'textures': [{'source': 0}], 'images': [{'uri': 'torso.png'}]}
        fichiers = {'gabarit_zorai.gltf': b'gltf conserve', 'gabarit_zorai.bin': b'geometrie conservee'}
        precedent = dict(fichiers)
        refs = preparer_reflets(client, doc, fichiers)
        self.assertEqual({n: fichiers[n] for n in precedent}, precedent)
        scene = 'res://modeles/silan/personnages/gabarit_zorai/gabarit_zorai.gltf'
        surface = refs['modeles'][scene]['materiaux']['body_0']
        self.assertEqual(surface['faces'], ['res://modeles/silan/personnages/gabarit_zorai/spec_luxe.png']*6)
        self.assertEqual(surface['diffuse'], 'res://modeles/silan/personnages/gabarit_zorai/torso.png')
        self.assertEqual(next(iter(refs['textures'].values()))['sha256_source'], hashlib.sha256(data).hexdigest())
        with Image.open(io.BytesIO(fichiers['spec_luxe.png'])) as image:
            self.assertEqual(image.mode, 'RGB')
            self.assertEqual(image.getpixel((0, 0)), (70, 120, 180))


if __name__ == '__main__':
    unittest.main()
