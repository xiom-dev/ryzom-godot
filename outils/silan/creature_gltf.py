"""Conversion CMeshMRMSkinned vers glTF, sans retargeting ni pose inventee.

Pynel evalue les pistes natives (pivots et UnheritScale compris). Les poses
globales sont converties en TRS locaux glTF ; les inverse-bind natifs restent
la reference du skin. Les Defaults de MeshBase sont des donnees de modelage,
pas une transformation supplementaire du skin dans le repere du squelette.
"""
import numpy as np
from types import SimpleNamespace


class SommetMRM:
    """Expose les floats natifs du MeshMRM sans les quantifier en octets."""
    def __init__(self, geom, indice):
        self.geom, self.indice = geom, indice
        self.matrices, poids = geom.skin_weights[indice]
        self.weights = np.asarray(poids)*255.0

    def decompact_pos(self, _scale):
        return self.geom.vertex_buffer.positions[self.indice]

    def decompact_normal(self):
        return self.geom.vertex_buffer.normals[self.indice]

    def decompact_uv(self):
        return self.geom.vertex_buffer.channels['TexCoord0'][self.indice][:2]


def adapter_mrm(mesh):
    """MeshMRM skinned (visages) -> interface commune, poids floats conserves."""
    g = mesh.geom
    if not g.skinned or len(g.skin_weights) != g.vertex_buffer.num_verts:
        raise ValueError('MeshMRM sans skin complet')
    geom = SimpleNamespace(bones_name=g.bones_name, lods=g.lods,
        decompact_scale=1., packed_vertices=[SommetMRM(g, i) for i in range(g.vertex_buffer.num_verts)])
    return SimpleNamespace(geom=geom)

# Rotation propre, determinant +1 : NeL Z-up -> Godot/glTF Y-up.
AXES = np.array([[1., 0, 0, 0], [0, 0, 1., 0], [0, -1., 0, 0], [0, 0, 0, 1.]])


def matrice_nel(m):
    out = np.eye(4)
    out[:3, :3] = np.array(m.rot or np.eye(3).ravel()).reshape(3, 3)
    out[:3, 3] = m.trans or (0, 0, 0)
    return out


def convertir_matrice(m):
    return AXES @ m @ AXES.T


def quaternion(r):
    """Quaternion xyzw d'une rotation orthogonale, y compris a 180 degres."""
    tr = np.trace(r)
    if tr > 0:
        s = np.sqrt(tr + 1) * 2
        q = [(r[2, 1]-r[1, 2])/s, (r[0, 2]-r[2, 0])/s,
             (r[1, 0]-r[0, 1])/s, s/4]
    else:
        i = int(np.argmax(np.diag(r)))
        j, k = (i+1) % 3, (i+2) % 3
        s = np.sqrt(1+r[i, i]-r[j, j]-r[k, k]) * 2
        q = np.zeros(4)
        q[i], q[j], q[k], q[3] = s/4, (r[j, i]+r[i, j])/s, (r[k, i]+r[i, k])/s, (r[k, j]-r[j, k])/s
    return np.asarray(q) / np.linalg.norm(q)


def decomposer(m, approcher=False):
    """TRS glTF d'une matrice. Miroir : echelle x negative (glTF l'accepte).
    approcher=True : un cisaillement est remplace par le TRS le plus proche
    (decomposition polaire) ; l'appelant mesure l'effet reel sur le skin."""
    s = np.linalg.norm(m[:3, :3], axis=0)
    if np.any(s < 1e-8):
        raise ValueError('Echelle nulle non prise en charge')
    if np.linalg.det(m[:3, :3]) < 0:
        s[0] = -s[0]
    r = m[:3, :3] / s
    if not np.allclose(r.T @ r, np.eye(3), atol=2e-5):
        if not approcher:
            raise ValueError('Cisaillement non representable par un TRS glTF')
        u, _, vt = np.linalg.svd(m[:3, :3] / np.sign(s))
        r = u @ vt
        s = np.diag(r.T @ m[:3, :3]).copy()
    return m[:3, 3].copy(), quaternion(r), s


def composer(t, q, s):
    x, y, z, w = np.asarray(q) / np.linalg.norm(q)
    r = np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)],
                  [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)],
                  [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])
    out = np.eye(4)
    out[:3, :3], out[:3, 3] = r * s, t
    return out


def poses_locales(squelette, mondes):
    matrices = [convertir_matrice(np.asarray(mondes[b.name])) for b in squelette.bones]
    return [decomposer(np.linalg.solve(matrices[b.father_id], matrices[i])
                       if b.father_id >= 0 else matrices[i])
            for i, b in enumerate(squelette.bones)]


def topologie(geom):
    """LOD le plus fin ; les premiers wedges sont les placeholders geomorph."""
    lod = geom.lods[-1]
    passes = []
    for p in lod.rdr_passes:
        ids = [lod.geomorphs[i][1] if i < len(lod.geomorphs) else i for i in p.indices]
        if len(ids) % 3 or any(i < 0 or i >= lod.n_wedges for i in ids):
            raise ValueError('Indices du LOD fin invalides')
        passes.append((p.material_id, ids))
    utilises = sorted({i for _, ids in passes for i in ids})
    remap = {v: i for i, v in enumerate(utilises)}
    return utilises, [(m, [remap[i] for i in ids]) for m, ids in passes]


class Binaire:
    def __init__(self, document):
        self.document, self.data = document, bytearray()

    def ajouter(self, valeurs, type_gltf, composante=5126, cible=None, bornes=False):
        dtype = {5126: '<f4', 5123: '<u2', 5125: '<u4'}[composante]
        valeurs = np.asarray(valeurs, dtype=dtype)
        if not np.all(np.isfinite(valeurs)):
            raise ValueError('Valeur non finie dans le glTF')
        self.data.extend(b'\0' * (-len(self.data) % 4))
        vue = {'buffer': 0, 'byteOffset': len(self.data), 'byteLength': valeurs.nbytes}
        if cible:
            vue['target'] = cible
        self.document['bufferViews'].append(vue)
        self.data.extend(valeurs.tobytes())
        ac = {'bufferView': len(self.document['bufferViews'])-1, 'componentType': composante,
              'count': len(valeurs), 'type': type_gltf}
        if bornes:
            ac['min'] = np.atleast_1d(valeurs.min(axis=0)).tolist()
            ac['max'] = np.atleast_1d(valeurs.max(axis=0)).tolist()
        self.document['accessors'].append(ac)
        return len(self.document['accessors'])-1


def construire(mesh, squelette, animations, evaluer, duree, echelle, materiaux, images, fps=120, globales=False, approcher=False):
    # Les humanoides NeL annulent l'echelle de certains parents. Leurs
    # matrices relatives cisaillent : echantillonner les os independamment
    # en espace squelette conserve leurs matrices sans approximer ce cisaillement.
    def poses(mondes):
        if globales:
            return [decomposer(convertir_matrice(np.asarray(mondes[b.name])), approcher) for b in squelette.bones]
        return poses_locales(squelette, mondes)
    geom = mesh.geom
    utilises, passes = topologie(geom)
    noms = {b.name: i for i, b in enumerate(squelette.bones)}
    palette = [noms[n] for n in geom.bones_name]
    vertices = [geom.packed_vertices[i] for i in utilises]
    positions = np.array([v.decompact_pos(geom.decompact_scale) for v in vertices]) @ AXES[:3, :3].T
    normales = np.array([v.decompact_normal() for v in vertices]) @ AXES[:3, :3].T
    normales /= np.linalg.norm(normales, axis=1)[:, None]
    joints, poids = [], []
    for v in vertices:
        if not np.isclose(sum(v.weights), 255, rtol=0, atol=0.001):
            raise ValueError('Poids natifs non normalises ; conversion interrompue')
        joints.append([palette[j] if w else 0 for j, w in zip(v.matrices, v.weights)])
        poids.append(np.array(v.weights) / 255.)

    doc = {'asset': {'version': '2.0', 'generator': 'Silan / Pynel / creature_gltf.py'},
           'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': [], 'meshes': [], 'skins': [],
           'materials': materiaux, 'images': [{'uri': n} for n in images],
           'samplers': [{'magFilter': 9729, 'minFilter': 9987, 'wrapS': 10497, 'wrapT': 10497}],
           'textures': [{'source': i, 'sampler': 0} for i in range(len(images))],
           'accessors': [], 'bufferViews': [], 'animations': []}
    buf = Binaire(doc)
    attributs = {
        'POSITION': buf.ajouter(positions, 'VEC3', cible=34962, bornes=True),
        'NORMAL': buf.ajouter(normales, 'VEC3', cible=34962),
        'TEXCOORD_0': buf.ajouter([v.decompact_uv() for v in vertices], 'VEC2', cible=34962),
        'JOINTS_0': buf.ajouter(joints, 'VEC4', 5123, 34962),
        'WEIGHTS_0': buf.ajouter(poids, 'VEC4', cible=34962)}
    primitives = [{'attributes': attributs, 'indices': buf.ajouter(ids, 'SCALAR', 5123, 34963),
                   'material': m, 'mode': 4} for m, ids in passes]
    doc['meshes'] = [{'name': 'Corps', 'primitives': primitives}]
    ibms = [convertir_matrice(matrice_nel(b.inv_bind_pos)) for b in squelette.bones]
    # Pynel restitue le repos natif et reconstitue la racine depuis InvBindPos.
    # Les inverse-bind de deux Dummy inutilises contiennent un cisaillement :
    # ils restent dans le skin, mais ne servent pas a inventer leur TRS de repos.
    repos = evaluer(squelette)
    roots = [i+2 for i, b in enumerate(squelette.bones) if globales or b.father_id < 0]
    if not globales and len(roots) != 1:
        raise ValueError('Un seul squelette racine est pris en charge')
    doc['nodes'] = [{'name': 'chdfa1', 'scale': [echelle]*3, 'children': [1, *roots]},
                    {'name': 'Corps', 'mesh': 0, 'skin': 0}]
    for i, (b, (t, q, s)) in enumerate(zip(squelette.bones, poses(repos))):
        n = {'name': b.name, 'translation': t.tolist(), 'rotation': q.tolist(), 'scale': s.tolist()}
        enfants = [j+2 for j, child in enumerate(squelette.bones) if child.father_id == i]
        if enfants and not globales:
            n['children'] = enfants
        doc['nodes'].append(n)
    doc['skins'] = [{'name': 'Squelette', 'skeleton': 0 if globales else roots[0],
                     'joints': list(range(2, 2+len(ibms))),
                     'inverseBindMatrices': buf.ajouter([m.T.ravel() for m in ibms], 'MAT4')}]
    echantillons = {}
    for nom, anim in animations.items():
        longueur = duree(anim)
        frequence = fps[nom] if isinstance(fps, dict) else fps
        temps = np.linspace(0, longueur, round(longueur*frequence)+1)
        frames = [poses(evaluer(squelette, anim, float(t))) for t in temps]
        canaux, samplers = [], []
        temps_ac = buf.ajouter(temps, 'SCALAR', bornes=True)
        valeurs = {}
        for i, bone in enumerate(squelette.bones):
            ts, qs, ss = (np.array([p[i][j] for p in frames]) for j in range(3))
            for k in range(1, len(qs)):
                if np.dot(qs[k-1], qs[k]) < 0:
                    qs[k] *= -1
            valeurs[bone.name] = (ts, qs, ss)
            for path, tab, typ in [('translation', ts, 'VEC3'), ('rotation', qs, 'VEC4'), ('scale', ss, 'VEC3')]:
                canaux.append({'sampler': len(samplers), 'target': {'node': i+2, 'path': path}})
                samplers.append({'input': temps_ac, 'output': buf.ajouter(tab, typ), 'interpolation': 'LINEAR'})
        doc['animations'].append({'name': nom, 'channels': canaux, 'samplers': samplers})
        echantillons[nom] = (temps, valeurs)
    doc['buffers'] = [{'uri': 'chdfa1.bin', 'byteLength': len(buf.data)}]
    return doc, bytes(buf.data), utilises, echantillons


def interpoler_poses(squelette, echantillons, temps, globales=False):
    """Relecture des TRS exportes pour les confronter au skin natif."""
    ts, valeurs = echantillons
    k = int(np.clip(np.searchsorted(ts, temps, side='right')-1, 0, len(ts)-2))
    f = (temps-ts[k])/(ts[k+1]-ts[k])
    locales = []
    for b in squelette.bones:
        t, q, s = valeurs[b.name]
        cos = float(np.clip(np.dot(q[k], q[k+1]), -1, 1))
        if cos > .9995:
            rot = (1-f)*q[k]+f*q[k+1]
        else:
            a = np.arccos(cos)
            rot = (np.sin((1-f)*a)*q[k]+np.sin(f*a)*q[k+1])/np.sin(a)
        locales.append(composer((1-f)*t[k]+f*t[k+1], rot, (1-f)*s[k]+f*s[k+1]))
    if globales:
        return locales
    mondes = {}

    def monde(i):
        if i not in mondes:
            parent = squelette.bones[i].father_id
            mondes[i] = monde(parent) @ locales[i] if parent >= 0 else locales[i]
        return mondes[i]

    return [monde(i) for i in range(len(locales))]
