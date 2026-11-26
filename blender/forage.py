# Fabrique les objets du forage : modeles/pic.glb et modeles/veine.glb.
#
#   pic   : pic de foreur. Manche de bois, poignee de cuir, douille de
#           bronze ; la tete porte une pointe recourbee d'un cote, une
#           lame plate de l'autre, et une pierre de seve sertie de chaque
#           cote (c'est elle qui "ecoute" le sol).
#           Memes conventions que armes.py : origine = la ou la main serre,
#           le haut vers +Z, la tete dans l'axe Y.
#   veine : ce qui sort de terre quand on prospecte : une motte soulevee,
#           des cailloux, et des eclats de matiere qui percent le sol.
#           Origine au niveau du sol. Les eclats sont blancs a gris (couleur
#           des sommets) : le jeu les teinte selon la matiere (ambre, ocre,
#           nacre...) ; la motte garde ses couleurs de terre.
#           Materiaux : "motte" (remplace par materiaux/motte.tres) et
#           "eclat" (fabrique par forage.gd pour chaque matiere).
#
# A lancer (Blender sans fenetre, une seconde) :
#   flatpak run --command=blender org.blender.Blender -b --factory-startup \
#       --python /home/ludo/jeu/ryzom/ryzom-godot/blender/forage.py

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ICI = os.path.dirname(os.path.abspath(__file__))
DOSSIER = os.path.normpath(os.path.join(ICI, "..", "modeles"))
sys.path.insert(0, ICI)
from armes import materiau, objet, tube  # noqa: E402  (fonctions communes aux objets tenus)


def section(bm, centre, axe_a, axe_b, demi_a, demi_b):
    # Quatre sommets en losange autour de "centre" (pointe, lame).
    c = Vector(centre)
    return [bm.verts.new(c + axe_a * demi_a), bm.verts.new(c + axe_b * demi_b),
            bm.verts.new(c - axe_a * demi_a), bm.verts.new(c - axe_b * demi_b)]


def relier(bm, sections, mat_index):
    faces = []
    for a, b in zip(sections, sections[1:]):
        for i in range(4):
            faces.append(bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i])))
    for f in faces:
        f.material_index = mat_index
    return faces


def pic():
    mats = [materiau("bois", (0.25, 0.16, 0.09), 0.0, 0.65),
            materiau("cuir", (0.22, 0.13, 0.07), 0.0, 0.7),
            materiau("bronze", (0.72, 0.5, 0.22), 1.0, 0.35),
            materiau("cristal", (0.35, 1.0, 0.6), 0.0, 0.1, lumiere=(0.3, 1.0, 0.55))]
    bm = bmesh.new()
    x, z = Vector((1, 0, 0)), Vector((0, 0, 1))
    # Manche (la main au milieu de la poignee), poignee, douille.
    tube(bm, [(-0.17, 0.017), (-0.14, 0.02), (0.2, 0.019), (0.5, 0.021), (0.66, 0.023)], 8, 0)
    tube(bm, [(-0.12, 0.0225), (0.1, 0.0225)], 8, 1)
    tube(bm, [(0.56, 0.026), (0.58, 0.031), (0.69, 0.031), (0.71, 0.026)], 8, 2)
    # Pointe (+Y) : s'amincit et plonge vers le bas, comme un bec.
    sections = []
    for k in range(9):
        t = k / 8
        demi = 0.022 * (1.0 - 0.85 * t)
        sections.append(section(bm, (0, 0.025 + 0.25 * t, 0.635 - 0.075 * t * t), x, z, demi, demi * 1.15))
    relier(bm, sections, 2)
    bout = bm.verts.new((0, 0.29, 0.635 - 0.09))
    for i in range(4):
        bm.faces.new((sections[-1][i], sections[-1][(i + 1) % 4], bout)).material_index = 2
    bm.faces.new(list(reversed(sections[0]))).material_index = 2
    # Lame plate (-Y) : s'elargit et s'affine vers le tranchant.
    sections = []
    for k in range(6):
        t = k / 5
        sections.append(section(bm, (0, -0.025 - 0.15 * t, 0.635 - 0.03 * t * t), x, z,
                                0.02 + 0.032 * t, 0.018 * (1.0 - 0.75 * t)))
    relier(bm, sections, 2)
    bm.faces.new(list(reversed(sections[0]))).material_index = 2
    bm.faces.new(sections[-1]).material_index = 2
    # Pierre de seve sertie de chaque cote de la douille.
    for s in (-1, 1):
        c = Vector((s * 0.034, 0, 0.635))
        r = 0.016
        p = [c + Vector(v) * r for v in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1.3), (0, 0, -1.3))]
        v = [bm.verts.new(q) for q in p]
        for a, b in ((2, 0), (0, 3), (3, 1), (1, 2)):
            for pole in (4, 5):
                bm.faces.new((v[a], v[b], v[pole])).material_index = 3
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    o = objet("pic", bm, mats)
    for f in o.data.polygons:
        if f.material_index == 3:
            f.use_smooth = False
    return o


def veine():
    h = random.Random(11)
    bm = bmesh.new()
    couleur = bm.loops.layers.float_color.new("Color")

    def peindre(faces, teinte):
        # teinte(sommet) -> couleur d'ecran ; glTF veut du lineaire.
        for f in faces:
            for boucle in f.loops:
                c = teinte(boucle.vert)
                boucle[couleur] = (c[0] ** 2.2, c[1] ** 2.2, c[2] ** 2.2, 1.0)

    # La motte : un disque bombe, bossele, dont le bord s'enfonce sous le sol.
    cotes, anneaux, rayon = 18, 5, 0.8
    centre = bm.verts.new((0, 0, 0.17))
    rangs = []
    for k in range(1, anneaux + 1):
        t = k / anneaux
        rang = []
        for i in range(cotes):
            a = i * math.tau / cotes
            r = rayon * t * (1.0 + 0.12 * math.sin(3 * a + 1.0) + h.uniform(-0.05, 0.05))
            hauteur = 0.17 * (1.0 - t * t) - 0.07 * t ** 4 + h.uniform(-0.02, 0.02)
            rang.append(bm.verts.new((r * math.cos(a), r * math.sin(a), hauteur)))
        rangs.append(rang)
    motte = []
    for i in range(cotes):
        j = (i + 1) % cotes
        motte.append(bm.faces.new((centre, rangs[0][i], rangs[0][j])))
        for r1, r2 in zip(rangs, rangs[1:]):
            motte.append(bm.faces.new((r1[i], r2[i], r2[j], r1[j])))
    terre_haut, terre_bord = Vector((0.45, 0.34, 0.23)), Vector((0.27, 0.2, 0.13))
    taches = {v: h.uniform(-0.04, 0.04) for f in motte for v in f.verts}
    peindre(motte, lambda v: terre_bord.lerp(terre_haut, max(0.0, min(1.0, v.co.z / 0.17)))
            + Vector((1, 1, 1)) * taches[v])

    # Des cailloux sur la motte.
    for k in range(6):
        a = h.random() * math.tau
        r = h.uniform(0.35, 0.65)
        taille = h.uniform(0.05, 0.11)
        place = Matrix.Translation((r * math.cos(a), r * math.sin(a), 0.1 * (1.0 - (r / rayon) ** 2)))
        forme = Matrix.Diagonal((h.uniform(0.8, 1.3), h.uniform(0.8, 1.3), h.uniform(0.5, 0.8), 1.0))
        res = bmesh.ops.create_icosphere(bm, subdivisions=1 if k < 3 else 0, radius=taille, matrix=place @ forme)
        for v in res["verts"]:
            v.co += Vector((h.uniform(-1, 1), h.uniform(-1, 1), h.uniform(-1, 1))) * taille * 0.12
        faces = list({f for v in res["verts"] for f in v.link_faces})
        gris = h.uniform(0.38, 0.5)
        peindre(faces, lambda v, g=gris: Vector((g, g * 0.94, g * 0.86)))

    # Les eclats : prismes a six pans qui percent la motte, penches vers
    # l'exterieur ; les plus hauts au milieu.
    for k in range(7):
        a = k * math.tau / 7 + h.uniform(-0.3, 0.3)
        r = 0.0 if k == 0 else h.uniform(0.12, 0.42)
        base = Vector((r * math.cos(a), r * math.sin(a), 0.17 * (1.0 - (r / rayon) ** 2) - 0.12))
        penche = math.radians(h.uniform(4, 10) if k == 0 else h.uniform(15, 38))
        axe = Vector((math.sin(penche) * math.cos(a), math.sin(penche) * math.sin(a), math.cos(penche)))
        longueur = (0.72 if k == 0 else h.uniform(0.25, 0.55)) + 0.12
        epais = (0.085 if k == 0 else h.uniform(0.035, 0.065))
        u = axe.orthogonal().normalized()
        w = axe.cross(u)
        tour = h.random() * math.tau
        def anneau(centre, rr):
            return [bm.verts.new(centre + (u * math.cos(tour + i * math.tau / 6) + w * math.sin(tour + i * math.tau / 6)) * rr)
                    for i in range(6)]
        bas = anneau(base, epais * 0.9)
        milieu = anneau(base + axe * longueur * 0.72, epais)
        pointe = bm.verts.new(base + axe * longueur)
        faces = [bm.faces.new(list(reversed(bas)))]
        for i in range(6):
            j = (i + 1) % 6
            faces.append(bm.faces.new((bas[i], bas[j], milieu[j], milieu[i])))
            faces.append(bm.faces.new((milieu[i], milieu[j], pointe)))
        bmesh.ops.recalc_face_normals(bm, faces=faces)
        for f in faces:
            f.material_index = 1
        peindre(faces, lambda v, b=base, ax=axe, l=longueur:
                Vector((1, 1, 1)) * (0.55 + 0.45 * max(0.0, min(1.0, (v.co - b).dot(ax) / l))))

    o = objet("veine", bm, [bpy.data.materials.new("motte"), bpy.data.materials.new("eclat")])
    for f in o.data.polygons:
        f.use_smooth = f.material_index == 0
    return o


def exporter(o, fichier, couleurs):
    for x in bpy.context.scene.objects:
        x.select_set(x == o)
    bpy.context.view_layer.objects.active = o
    options = dict(filepath=os.path.join(DOSSIER, fichier), export_format='GLB', use_selection=True,
                   export_yup=True, export_materials='EXPORT')
    if couleurs:
        options.update(export_vertex_color='NAME', export_vertex_color_name="Color")
    bpy.ops.export_scene.gltf(**options)
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    print("FORAGE %-10s %4d triangles, %.2f m" % (fichier, tris, o.dimensions.z))


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    exporter(pic(), "pic.glb", False)
    exporter(veine(), "veine.glb", True)


main()
