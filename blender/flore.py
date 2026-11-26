# Fabrique la flore de la demo (plantes originales) : modeles/<nom>.glb.
#
#   herbe_haute  : touffe d'herbes fines et courbes ;
#   fleur_lune   : tiges fines portant des clochettes bleu pale ;
#   fleur_soleil : fleurs plates en etoile, orange et jaune ;
#   fougere      : frondes arquees decoupees en folioles ;
#   fleur_seve   : la plante a cueillir (touche E) : larges feuilles a la
#                  base, haute tige, bulbe de seve lumineux.
# Les couleurs sont dans les sommets ; dans le jeu, chaque materiau est
# remplace par le fichier du meme nom de materiaux/ ("plante" : vu des
# deux cotes, couleur des sommets ; "seve" : lumineux).
#
# A lancer (Blender sans fenetre, une seconde) :
#   flatpak run --command=blender org.blender.Blender -b --factory-startup \
#       --python /home/ludo/jeu/ryzom/ryzom-godot/blender/flore.py

import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

ICI = os.path.dirname(os.path.abspath(__file__))
DOSSIER = os.path.normpath(os.path.join(ICI, "..", "modeles"))


class Plante:
    # Accumule des triangles colores, puis en fait un objet.
    def __init__(self, nom):
        self.nom = nom
        self.bm = bmesh.new()
        self.couleur = self.bm.loops.layers.float_color.new("Color")
        self.mats = []

    def face(self, points, couleurs, mat="plante"):
        if mat not in self.mats:
            self.mats.append(mat)
        vs = [self.bm.verts.new(p) for p in points]
        f = self.bm.faces.new(vs)
        f.material_index = self.mats.index(mat)
        for boucle, c in zip(f.loops, couleurs):
            # Couleurs de sommets "lineaires" (glTF) : converties depuis les
            # couleurs d'ecran (sRGB), sinon tout parait delave.
            boucle[self.couleur] = (c[0] ** 2.2, c[1] ** 2.2, c[2] ** 2.2, 1.0)
        return f

    def ruban(self, centres, largeurs, cote, bas, haut, mat="plante"):
        # Une bande (brin, tige plate, foliole) le long d'une ligne de points.
        for i in range(len(centres) - 1):
            a, b = Vector(centres[i]), Vector(centres[i + 1])
            ca = bas.lerp(haut, i / (len(centres) - 1))
            cb = bas.lerp(haut, (i + 1) / (len(centres) - 1))
            la, lb = largeurs[i] / 2, largeurs[i + 1] / 2
            if lb < 1e-4:
                self.face([a - cote * la, a + cote * la, b], [ca, ca, cb], mat)
            else:
                self.face([a - cote * la, a + cote * la, b + cote * lb, b - cote * lb], [ca, ca, cb, cb], mat)

    def boule(self, centre, rayon, couleur, mat, cotes=8):
        centre = Vector(centre)
        rangs = []
        for k in range(1, 5):
            t = k / 5 * math.pi
            rangs.append([centre + Vector((rayon * math.sin(t) * math.cos(a), rayon * math.sin(t) * math.sin(a),
                                           -rayon * math.cos(t))) for a in [i * math.tau / cotes for i in range(cotes)]])
        bas, haut = centre - Vector((0, 0, rayon)), centre + Vector((0, 0, rayon))
        for i in range(cotes):
            j = (i + 1) % cotes
            self.face([bas, rangs[0][j], rangs[0][i]], [couleur] * 3, mat)
            self.face([haut, rangs[-1][i], rangs[-1][j]], [couleur] * 3, mat)
            for r1, r2 in zip(rangs, rangs[1:]):
                self.face([r1[i], r1[j], r2[j], r2[i]], [couleur] * 4, mat)

    def objet(self):
        m = bpy.data.meshes.new(self.nom)
        self.bm.to_mesh(m)
        self.bm.free()
        for nom in self.mats:
            m.materials.append(bpy.data.materials.get(nom) or bpy.data.materials.new(nom))
        o = bpy.data.objects.new(self.nom, m)
        bpy.context.scene.collection.objects.link(o)
        return o


def courbe(base, direction, longueur, flexion, n):
    # Points d'une tige qui part de "base" et se courbe vers le bas.
    pts = []
    d = Vector(direction).normalized()
    for k in range(n + 1):
        t = k / n
        p = Vector(base) + d * longueur * t
        p.z -= flexion * t * t
        pts.append(p)
    return pts


def herbe_haute(h):
    p = Plante("herbe_haute")
    for i in range(16):
        a = h.random() * math.tau
        incl = h.uniform(0.15, 0.45)
        d = Vector((math.cos(a) * incl, math.sin(a) * incl, 1.0))
        long_ = h.uniform(0.45, 0.85)
        pts = courbe((math.cos(a) * 0.04, math.sin(a) * 0.04, 0), d, long_, long_ * incl * 0.7, 4)
        cote = Vector((-math.sin(a), math.cos(a), 0))
        p.ruban(pts, [0.035, 0.03, 0.022, 0.012, 0.0], cote,
                Vector((0.16, 0.28, 0.08)), Vector((0.55, 0.68, 0.3)).lerp(Vector((0.7, 0.62, 0.3)), h.random() * 0.5))
    return p.objet()


def tiges_et_fleurs(nom, h, nb, hauteur, fleur):
    p = Plante(nom)
    for i in range(nb):
        a = h.random() * math.tau
        r = h.uniform(0.0, 0.12)
        base = Vector((math.cos(a) * r, math.sin(a) * r, 0))
        haut = h.uniform(*hauteur)
        d = Vector((math.cos(a) * 0.2, math.sin(a) * 0.2, 1.0))
        pts = courbe(base, d, haut, 0.05, 4)
        cote = Vector((-math.sin(a), math.cos(a), 0))
        p.ruban(pts, [0.02, 0.016, 0.013, 0.01, 0.008], cote, Vector((0.15, 0.3, 0.1)), Vector((0.3, 0.5, 0.2)))
        # Deux feuilles en bas de la tige.
        for s in (-1, 1):
            f = courbe(base + Vector((0, 0, 0.05)), Vector((cote.x * s, cote.y * s, 0.8)), 0.18, 0.06, 3)
            p.ruban(f, [0.0, 0.05, 0.04, 0.0], Vector((0, 0, 1)).cross(cote * s).normalized(),
                    Vector((0.18, 0.36, 0.12)), Vector((0.3, 0.55, 0.2)))
        fleur(p, pts[-1], h)
    return p.objet()


def clochette(p, sommet, h):
    # Petite cloche tournee vers le bas, bleu pale.
    c1, c2 = Vector((0.55, 0.65, 0.95)), Vector((0.9, 0.94, 1.0))
    bord = [sommet + Vector((0.045 * math.cos(a), 0.045 * math.sin(a), -0.06))
            for a in [i * math.tau / 6 for i in range(6)]]
    for i in range(6):
        p.face([sommet, bord[i], bord[(i + 1) % 6]], [c2, c1, c1])
        p.face([sommet, bord[(i + 1) % 6], bord[i]], [c2, c1, c1])


def etoile(p, centre, h):
    # Fleur plate a six petales, orange au coeur, jaune au bout.
    coeur, bout = Vector((0.95, 0.45, 0.1)), Vector((1.0, 0.85, 0.25))
    for i in range(6):
        a = i * math.tau / 6
        d = Vector((math.cos(a), math.sin(a), 0.15))
        c = Vector((-math.sin(a), math.cos(a), 0))
        p.face([centre, centre + d * 0.06 + c * 0.03, centre + d * 0.11, centre + d * 0.06 - c * 0.03],
               [coeur, bout, bout, bout])


def fougere(h):
    p = Plante("fougere")
    for i in range(7):
        a = i * math.tau / 7 + h.uniform(-0.2, 0.2)
        d = Vector((math.cos(a) * 0.7, math.sin(a) * 0.7, 1.0))
        long_ = h.uniform(0.7, 1.0)
        pts = courbe((0, 0, 0), d, long_, long_ * 0.55, 8)
        cote = Vector((-math.sin(a), math.cos(a), 0))
        p.ruban(pts, [0.02] * 8 + [0.0], cote, Vector((0.12, 0.3, 0.08)), Vector((0.25, 0.5, 0.15)))
        # Folioles de chaque cote, de plus en plus petites vers le bout.
        for k in range(1, 8):
            t = k / 8
            base = pts[k]
            for s in (-1, 1):
                l = 0.16 * (1.0 - t * 0.8)
                bout = base + cote * s * l + Vector((0, 0, -0.03))
                avant = (pts[k + 1] - pts[k]).normalized() * 0.03
                p.face([base, base + cote * s * l * 0.5 + avant, bout, base + cote * s * l * 0.5 - avant],
                       [Vector((0.14, 0.34, 0.1))] + [Vector((0.3, 0.58, 0.18))] * 3)
    return p.objet()


def fleur_seve(h):
    p = Plante("fleur_seve")
    # Larges feuilles a la base.
    for i in range(5):
        a = i * math.tau / 5
        cote = Vector((-math.sin(a), math.cos(a), 0))
        pts = courbe((0, 0, 0.02), (math.cos(a), math.sin(a), 0.9), 0.5, 0.25, 5)
        p.ruban(pts, [0.03, 0.12, 0.15, 0.13, 0.08, 0.0], cote, Vector((0.1, 0.28, 0.12)), Vector((0.2, 0.55, 0.3)))
    # Tige et bulbes de seve.
    tige = courbe((0, 0, 0), (0.05, 0.0, 1.0), 0.85, 0.02, 5)
    for c in (Vector((1, 0, 0)), Vector((0, 1, 0))):
        p.ruban(tige, [0.03, 0.025, 0.022, 0.02, 0.018, 0.016], c, Vector((0.15, 0.3, 0.12)), Vector((0.25, 0.45, 0.2)))
    p.boule(tige[-1] + Vector((0, 0, 0.07)), 0.09, Vector((0.55, 1.0, 0.7)), "seve")
    p.boule(tige[3] + Vector((0.07, 0.0, 0.0)), 0.045, Vector((0.55, 1.0, 0.7)), "seve")
    return p.objet()


def exporter(o):
    for x in bpy.context.scene.objects:
        x.select_set(x == o)
    bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=os.path.join(DOSSIER, o.name + ".glb"), export_format='GLB',
                              use_selection=True, export_yup=True, export_materials='EXPORT',
                              export_vertex_color='NAME', export_vertex_color_name="Color")
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    print("PLANTE %-13s %4d triangles, %.2f m de haut" % (o.name, tris, o.dimensions.z))


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    h = random.Random(5)
    for o in (herbe_haute(h),
              tiges_et_fleurs("fleur_lune", h, 5, (0.35, 0.6), clochette),
              tiges_et_fleurs("fleur_soleil", h, 3, (0.25, 0.45), etoile),
              fougere(h), fleur_seve(h)):
        exporter(o)


main()
