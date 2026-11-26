#!/usr/bin/env python3
"""Affiner le raccord de la membrane gauche du dragon de glace.

Correction de modelage locale, calibree sur l'attache droite et le retour
visuel du cavalier. Aucune modification des triangles, UV, poids ou animations.
Sans --appliquer : lecture seule. Rejouer une correction deja appliquee est neutre.
"""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np

from silan.creature_gltf import composer

MODELE = Path(__file__).resolve().parents[1]/'modeles/dragon_glace.gltf'
MARQUE = 'silan_attache_aile_gauche'


def acces(doc, data, indice):
    a = doc['accessors'][indice]
    v = doc['bufferViews'][a['bufferView']]
    dtype = np.dtype({5126: '<f4', 5123: '<u2', 5125: '<u4', 5121: 'u1'}[a['componentType']])
    n = {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[a['type']]
    return np.ndarray((a['count'], n), dtype=dtype, buffer=data,
        offset=v.get('byteOffset', 0)+a.get('byteOffset', 0),
        strides=(v.get('byteStride', dtype.itemsize*n), dtype.itemsize))


def evaluer_pose(doc, data, animation='idle', temps=0.):
    local = {i: {k: node.get(k, valeur) for k, valeur in
        [('translation', [0, 0, 0]), ('rotation', [0, 0, 0, 1]), ('scale', [1, 1, 1])]}
        for i, node in enumerate(doc['nodes'])}
    idle = next(a for a in doc['animations'] if a['name'] == animation)
    for canal in idle['channels']:
        s = idle['samplers'][canal['sampler']]
        valeurs = acces(doc, data, s['output'])
        if temps <= 0.:
            valeur = valeurs[0]
        else:
            ts = acces(doc, data, s['input']).ravel()
            k = int(np.clip(np.searchsorted(ts, temps, side='right')-1, 0, len(ts)-2))
            facteur = float(np.clip((temps-ts[k])/(ts[k+1]-ts[k]), 0., 1.))
            a, b = valeurs[k].astype(float), valeurs[k+1].astype(float)
            if canal['target']['path'] == 'rotation':
                a, b = a/np.linalg.norm(a), b/np.linalg.norm(b)
                if a@b < 0.: b = -b
                cos = float(np.clip(a@b, -1., 1.))
                if cos < .9995:
                    angle = np.arccos(cos)
                    valeur = (np.sin((1.-facteur)*angle)*a+np.sin(facteur*angle)*b)/np.sin(angle)
                else:
                    valeur = (1.-facteur)*a+facteur*b
            else:
                valeur = (1.-facteur)*a+facteur*b
        local[canal['target']['node']][canal['target']['path']] = valeur
    parents = {enfant: i for i, n in enumerate(doc['nodes']) for enfant in n.get('children', [])}
    cache = {}
    def monde(i):
        if i not in cache:
            n = local[i]
            m = composer(n['translation'], n['rotation'], n['scale'])
            cache[i] = monde(parents[i])@m if i in parents else m
        return cache[i]
    return np.array([monde(i) for i in range(len(doc['nodes']))])


def premiere_pose(doc, data):
    return evaluer_pose(doc, data)


def attributs_corps(doc):
    mesh = next(m for m in doc['meshes'] if m.get('name') == 'low body_defaultMat_0')
    if len(mesh['primitives']) != 1:
        raise ValueError('Geometrie du dragon inattendue')
    return mesh['primitives'][0]


def donnees_preservees(doc, data):
    copie = bytearray(data)
    attr = attributs_corps(doc)['attributes']
    for cle in ('POSITION', 'NORMAL'):
        acces(doc, copie, attr[cle])[:] = 0
    return hashlib.sha256(copie).hexdigest()


def positions_animees(doc, data, animation='idle', temps=0.):
    attr = attributs_corps(doc)['attributes']
    p = acces(doc, data, attr['POSITION'])
    poids = acces(doc, data, attr['WEIGHTS_0'])
    joints = acces(doc, data, attr['JOINTS_0'])
    skin = doc['skins'][0]
    mondes = evaluer_pose(doc, data, animation, temps)
    inverses = acces(doc, data, skin['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1)
    palette = mondes[skin['joints']]@inverses
    matrices = np.sum(palette[joints]*poids[:, :, None, None], axis=1)
    return np.einsum('nij,nj->ni', matrices, np.c_[p, np.ones(len(p))])[:, :3]


def douce(a, b, valeurs):
    t = np.clip((valeurs-a)/(b-a), 0., 1.)
    return t*t*(3.-2.*t)


def normales_retouchees(positions, nouvelles, normales, triangles, touches, gauche):
    """Tourner les normales avec les faces, en gardant leur lissage d'origine."""
    def sommes(vertices):
        faces = np.cross(vertices[triangles[:, 1]]-vertices[triangles[:, 0]],
                         vertices[triangles[:, 2]]-vertices[triangles[:, 0]])
        resultat = np.zeros_like(vertices, dtype=float)
        for coin in range(3):
            np.add.at(resultat, triangles[:, coin], faces)
        return resultat
    avant, apres = sommes(positions), sommes(nouvelles)
    voisins = np.zeros(len(positions), dtype=bool)
    voisins[triangles[touches[triangles].any(axis=1)].ravel()] = True
    resultat = normales.copy()
    groupes = {}
    for i, (p, n) in enumerate(zip(positions, normales)):
        groupes.setdefault(tuple(np.round(np.r_[p, n], 5)), []).append(i)
    for indices in groupes.values():
        if not voisins[indices].any() or not gauche[indices].all():
            continue
        a, b = avant[indices].sum(axis=0), apres[indices].sum(axis=0)
        if min(np.linalg.norm(a), np.linalg.norm(b)) < 1e-10:
            continue
        a, b = a/np.linalg.norm(a), b/np.linalg.norm(b)
        axe, cos = np.cross(a, b), float(np.clip(a@b, -1., 1.))
        if cos < -.9999:
            raise ValueError('Retouche avec retournement de normale : correction refusee')
        # Rodrigues : rotation minimale de l'ancienne moyenne vers la nouvelle.
        for i in indices:
            n = normales[i]
            q = n+np.cross(axe, n)+np.cross(axe, np.cross(axe, n))/(1.+cos)
            resultat[i] = q/np.linalg.norm(q)
    return resultat


def corriger(chemin=MODELE, appliquer=False):
    chemin = Path(chemin)
    doc = json.loads(chemin.read_text())
    binaire = chemin.parent/doc['buffers'][0]['uri']
    original = binaire.read_bytes()
    existant = doc.get('extras', {}).get(MARQUE)
    if existant:
        if existant.get('version') != 1 or hashlib.sha256(original).hexdigest() != existant['sha256_apres']:
            raise ValueError('Correction deja marquee mais binaire modifie : verification necessaire')
        return {**existant, 'deja_applique': True}
    data = bytearray(original)
    primitive = attributs_corps(doc)
    attr = primitive['attributes']
    p = acces(doc, data, attr['POSITION']).copy()
    n = acces(doc, data, attr['NORMAL']).copy()
    poids = acces(doc, data, attr['WEIGHTS_0'])
    joints = acces(doc, data, attr['JOINTS_0'])
    triangles = acces(doc, data, primitive['indices']).reshape(-1, 3)
    skin = doc['skins'][0]
    mondes = premiere_pose(doc, data)
    inverses = acces(doc, data, skin['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1)
    palette = mondes[skin['joints']]@inverses
    matrices = np.sum(palette[joints]*poids[:, :, None, None], axis=1)
    monde = np.einsum('nij,nj->ni', matrices, np.c_[p, np.ones(len(p))])[:, :3]
    os_gauche = next(i for i, node in enumerate(doc['nodes']) if node.get('name') == 'Bone100_029')
    os_droit = next(i for i, node in enumerate(doc['nodes']) if node.get('name') == 'Bone053_015')
    def descendants(i):
        return [i]+[x for enfant in doc['nodes'][i].get('children', []) for x in descendants(enfant)]
    aile = np.sum(poids*np.isin(np.array(skin['joints'])[joints], descendants(os_gauche)), axis=1)
    centre = (mondes[os_gauche, 0, 3]+mondes[os_droit, 0, 3])*.5
    x = -(monde[:, 0]-centre)
    # Raccord progressif sur les 75 premiers centimetres de l'aile gauche.
    # Le bord arriere est avance vers l'epaule, pour liberer la jambe.
    force = (douce(.12, .22, x)*(1.-douce(.30, .75, x))
        *douce(-.60, .35, monde[:, 2])*(1.-douce(2.10, 2.40, monde[:, 1]))
        *douce(.03, .35, aile)*(monde[:, 0] < 0))
    delta = np.zeros_like(monde)
    delta[:, 2] = -.40*force
    # Modeler dans le repere rigide de l'aile, pas dans l'inverse du melange
    # des os. A l'attache, certains melanges se compensent au repos : les
    # inverser amplifierait la retouche de plusieurs metres pendant le vol.
    repere_aile = palette[skin['joints'].index(os_gauche), :3, :3]
    deplacement = np.linalg.solve(repere_aile, delta.T).T
    # Les duplications d'UV gardent exactement la meme position de raccord.
    groupes = {}
    for i, v in enumerate(p):
        groupes.setdefault(tuple(np.round(v, 6)), []).append(i)
    nouveau = p.copy()
    for indices in groupes.values():
        if np.max(force[indices]) > .001:
            if (monde[indices, 0] >= 0).any():
                raise ValueError('La retouche atteindrait le cote droit')
            nouveau[indices] += deplacement[indices].mean(axis=0)
    touches = np.any(nouveau != p, axis=1)
    normales = normales_retouchees(p, nouveau, n, triangles, touches, monde[:, 0] < -.05)
    if not touches.any() or touches.sum() > len(p)*.05:
        raise ValueError('Etendue de retouche inattendue')
    if not np.isfinite(nouveau).all() or not np.isfinite(normales).all():
        raise ValueError('Donnees non finies')
    acces(doc, data, attr['POSITION'])[:] = nouveau
    acces(doc, data, attr['NORMAL'])[:] = normales
    droite = monde[:, 0] >= 0.
    if not np.array_equal(nouveau[droite], p[droite]) or not np.array_equal(normales[droite], n[droite]):
        raise ValueError('La retouche aurait modifie le cote droit')
    if donnees_preservees(doc, data) != donnees_preservees(doc, original):
        raise ValueError('Des donnees hors retouche ont change')
    for cle, valeurs in [('POSITION', nouveau)]:
        doc['accessors'][attr[cle]]['min'] = valeurs.min(axis=0).tolist()
        doc['accessors'][attr[cle]]['max'] = valeurs.max(axis=0).tolist()
    rapport = {'version': 1, 'sommets': int(touches.sum()),
        'retrait_max_metres': .40, 'description': 'Raccord de membrane gauche affine pour le passage de la jambe ; aile droite conservee',
        'sha256_avant': hashlib.sha256(original).hexdigest(),
        'sha256_apres': hashlib.sha256(data).hexdigest(),
        'sha256_donnees_preservees': donnees_preservees(doc, original),
        'sha256_cote_droit': hashlib.sha256(p[droite].tobytes()+n[droite].tobytes()).hexdigest(),
        'positions_avant': [[int(i), *p[i].tolist()] for i in np.flatnonzero(touches)]}
    if appliquer:
        doc.setdefault('extras', {})[MARQUE] = rapport
        binaire.write_bytes(data)
        chemin.write_text(json.dumps(doc, ensure_ascii=False, indent='\t', separators=(',', ':'))+'\n')
    return rapport


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--appliquer', action='store_true')
    args = parser.parse_args()
    r = corriger(appliquer=args.appliquer)
    print('ATTACHE GAUCHE DRAGON :', r['sommets'], 'sommets ;',
          'deja appliquee' if r.get('deja_applique') else ('corrigee' if args.appliquer else 'lecture seule'))


if __name__ == '__main__':
    main()
