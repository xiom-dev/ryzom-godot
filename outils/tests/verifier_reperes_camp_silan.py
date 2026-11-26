"""Controle en lecture seule : geometrie locale NeL contre les dix glTF du camp.

Le lecteur Pynel est independant du convertisseur historique. Les BotObjects
du client remplacent position/rotation, mais conservent l'echelle artiste
via setRelativeScale. La fiche et le placement restent a la charge du parent.
Ne confirme ni le placement ni l'orientation du camp actuellement en service.
"""
import json
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'outils/silan'))
from environnement import module_pynel


def accessoire(document, dossier, numero):
    a = document['accessors'][numero]
    if 'sparse' in a:
        raise ValueError('Accessor sparse non pris en charge')
    vue = document['bufferViews'][a['bufferView']]
    dtype = {5126: '<f4', 5125: '<u4', 5123: '<u2'}[a['componentType']]
    largeur = {'SCALAR': 1, 'VEC3': 3}[a['type']]
    data = (dossier / document['buffers'][vue['buffer']]['uri']).read_bytes()
    offset = vue.get('byteOffset', 0) + a.get('byteOffset', 0)
    taille = np.dtype(dtype).itemsize
    return np.ndarray((a['count'], largeur), dtype=dtype, buffer=data, offset=offset,
                      strides=(vue.get('byteStride', taille * largeur), taille))


def axes(points):
    result = np.asarray(points, dtype=np.float64)[:, [0, 2, 1]].copy()
    result[:, 2] *= -1
    return result


def verifier(nom, description, lecteur):
    native = lecteur.load_shape(ROOT / 'donnees/silan/shapes' / nom).value
    geom = native.slots[0].mesh_geom if hasattr(native, 'slots') else native.geom
    scene = ROOT / description['scene'].removeprefix('res://')
    doc = json.loads(scene.read_text())
    if doc['scenes'][doc.get('scene', 0)]['nodes'] != [0]:
        raise ValueError(nom + ' : un seul LOD actif attendu')
    node = doc['nodes'][0]
    echelle = native.base.default_scale
    echelle_godot = [echelle.x, echelle.z, echelle.y]
    if (node.get('children') or node.get('translation', [0, 0, 0]) != [0, 0, 0]
            or node.get('rotation', [0, 0, 0, 1]) != [0, 0, 0, 1]
            or node.get('scale', [1, 1, 1]) != echelle_godot
            or not np.array_equal(np.array(node.get('matrix', np.eye(4).ravel())).reshape(4, 4), np.eye(4))):
        raise ValueError(nom + ' : transformation supplementaire du modele')
    primitives = doc['meshes'][node['mesh']]['primitives']
    passes = [p for b in geom.matrix_blocks for p in b.rdr_passes if p.indices]
    if len(passes) != len(primitives):
        raise ValueError(nom + ' : nombre de passes different')
    positions = axes(geom.vertex_buffer.positions)
    ecart = 0.0
    for p, source in zip(primitives, passes):
        if p['material'] != source.material_id:
            raise ValueError(nom + ' : materiau different')
        indices = accessoire(doc, scene.parent, p['indices']).ravel()
        if not np.array_equal(indices, source.indices):
            raise ValueError(nom + ' : triangles ou ordre des sommets modifies')
        for canal, attendu in [('POSITION', positions), ('NORMAL', axes(geom.vertex_buffer.normals))]:
            obtenu = accessoire(doc, scene.parent, p['attributes'][canal])
            if obtenu.shape != attendu.shape:
                raise ValueError(nom + ' : nombre de sommets different')
            erreur = float(np.max(np.abs(obtenu - attendu)))
            ecart = max(ecart, erreur)
            if erreur > 1e-6:
                raise ValueError(f'{nom} : {canal}, ecart {erreur}')
    dimensions = np.ptp(positions * echelle_godot, axis=0)
    print(f'{nom} : {len(positions)} sommets ; dimensions X/hauteur/Z '
          + ' / '.join(f'{d:.4f}' for d in dimensions) + f' m ; ecart {ecart:.3g}')
    return len(positions)


def main():
    catalogue = json.loads((ROOT / 'donnees/silan/catalogue_camp.json').read_text())
    lecteur = module_pynel('ryzom_shape')
    convertis = {n: d for n, d in catalogue['modeles'].items() if d['etat'] == 'converti'}
    if len(convertis) != 10:
        raise ValueError('Dix modeles convertis attendus')
    total = sum(verifier(n, d, lecteur) for n, d in sorted(convertis.items()))
    print(f'REPERES CAMP : {len(convertis)} modeles, {total} sommets, normales et triangles conformes')


if __name__ == '__main__':
    main()
