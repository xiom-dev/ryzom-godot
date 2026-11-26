# Fabrique les armes de la demo : modeles/epee.glb et modeles/baton.glb.
#
#   epee  : epee a une main, lame en feuille (plus large aux deux tiers),
#           arete au milieu, garde de bronze recourbee, poignee de cuir,
#           pommeau rond ;
#   baton : baton de seve (pour la magie), bois sombre, trois griffes de
#           bronze qui tiennent un cristal vert lumineux.
# Origine = le milieu de la poignee (la ou la main serre) ; la lame ou le
# haut du baton vers +Z (le haut dans Blender, +Y dans Godot) ; le
# tranchant de la lame dans l'axe Y.
# Les materiaux sont exportes avec l'objet (metal, cuir, bois, cristal).
#
# A lancer (Blender sans fenetre, une seconde) :
#   flatpak run --command=blender org.blender.Blender -b --factory-startup \
#       --python /home/ludo/jeu/ryzom/ryzom-godot/blender/armes.py

import math
import os

import bmesh
import bpy
from mathutils import Vector

ICI = os.path.dirname(os.path.abspath(__file__))
DOSSIER = os.path.normpath(os.path.join(ICI, "..", "modeles"))


def materiau(nom, couleur, metal=0.0, rugueux=0.5, lumiere=None):
    m = bpy.data.materials.new(nom)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*couleur, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rugueux
    if lumiere:
        b.inputs["Emission Color"].default_value = (*lumiere, 1.0)
        b.inputs["Emission Strength"].default_value = 4.0
    return m


def objet(nom, bm, mats):
    m = bpy.data.meshes.new(nom)
    bm.to_mesh(m)
    bm.free()
    for mat in mats:
        m.materials.append(mat)
    o = bpy.data.objects.new(nom, m)
    bpy.context.scene.collection.objects.link(o)
    for p in m.polygons:
        p.use_smooth = True
    return o


def tube(bm, profil, cotes, mat_index, ovale=(1.0, 1.0)):
    # Une forme de revolution : profil = [(z, rayon)], de bas en haut.
    anneaux = []
    for z, r in profil:
        anneaux.append([bm.verts.new((r * ovale[0] * math.cos(a), r * ovale[1] * math.sin(a), z))
                        for a in [i * math.tau / cotes for i in range(cotes)]])
    for a, b in zip(anneaux, anneaux[1:]):
        for i in range(cotes):
            f = bm.faces.new((a[i], a[(i + 1) % cotes], b[(i + 1) % cotes], b[i]))
            f.material_index = mat_index
    for anneau, envers in ((anneaux[0], True), (anneaux[-1], False)):
        f = bm.faces.new(list(reversed(anneau)) if envers else anneau)
        f.material_index = mat_index


def epee():
    mats = [materiau("metal", (0.75, 0.78, 0.82), 1.0, 0.25),
            materiau("bronze", (0.72, 0.5, 0.22), 1.0, 0.35),
            materiau("cuir", (0.22, 0.13, 0.07), 0.0, 0.7)]
    bm = bmesh.new()
    # Lame : section en losange (arete au milieu), largeur en feuille.
    sections = []
    for k in range(13):
        t = k / 12
        z = 0.14 + t * 0.80
        large = 0.028 + 0.045 * math.sin(math.pi * min(1.0, t / 0.66) * 0.5) * (1.0 - max(0.0, (t - 0.66) / 0.34) ** 1.6)
        epais = 0.011 * (1.0 - 0.6 * t)
        sections.append([bm.verts.new((0, -large, z)), bm.verts.new((epais, 0, z)),
                         bm.verts.new((0, large, z)), bm.verts.new((-epais, 0, z))])
    pointe = bm.verts.new((0, 0, 1.02))
    for a, b in zip(sections, sections[1:]):
        for i in range(4):
            bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
    for i in range(4):
        bm.faces.new((sections[-1][i], sections[-1][(i + 1) % 4], pointe))
    bm.faces.new(list(reversed(sections[0])))
    # Garde : barre de bronze aux bouts releves vers la lame.
    garde = []
    for k in range(9):
        y = -0.13 + k * 0.26 / 8
        z = 0.12 + 0.05 * (abs(y) / 0.13) ** 3
        garde.append((y, z))
    anneaux = []
    for y, z in garde:
        r = 0.018 if abs(y) < 0.1 else 0.013
        anneaux.append([bm.verts.new((r * math.cos(a), y, z + r * math.sin(a)))
                        for a in [i * math.tau / 6 for i in range(6)]])
    for a, b in zip(anneaux, anneaux[1:]):
        for i in range(6):
            f = bm.faces.new((a[i], b[i], b[(i + 1) % 6], a[(i + 1) % 6]))
            f.material_index = 1
    for anneau, envers in ((anneaux[0], False), (anneaux[-1], True)):
        f = bm.faces.new(list(reversed(anneau)) if envers else anneau)
        f.material_index = 1
    # Poignee (cuir) et pommeau (bronze).
    tube(bm, [(-0.11, 0.017), (-0.05, 0.019), (0.05, 0.019), (0.11, 0.017)], 8, 2)
    tube(bm, [(-0.16, 0.0), (-0.155, 0.02), (-0.135, 0.03), (-0.115, 0.02), (-0.11, 0.0)], 8, 1)
    return objet("epee", bm, mats)


def baton():
    mats = [materiau("bois", (0.25, 0.16, 0.09), 0.0, 0.65),
            materiau("bronze", (0.72, 0.5, 0.22), 1.0, 0.35),
            materiau("cristal", (0.35, 1.0, 0.6), 0.0, 0.1, lumiere=(0.3, 1.0, 0.55))]
    bm = bmesh.new()
    # Le bois : un peu plus fin en bas, renfle sous la tete.
    profil = [(-0.55, 0.016), (-0.2, 0.02), (0.3, 0.022), (0.75, 0.024), (0.82, 0.032), (0.86, 0.03)]
    tube(bm, profil, 8, 0)
    # Trois griffes de bronze, courbees vers le cristal.
    for g in range(3):
        a = g * math.tau / 3
        points = [(0.85, 0.02), (0.92, 0.05), (1.0, 0.055), (1.07, 0.03)]
        anneaux = []
        for z, r in points:
            c = Vector((r * math.cos(a), r * math.sin(a), z))
            anneaux.append([bm.verts.new(c + Vector((0.007 * math.cos(b), 0.007 * math.sin(b), 0.0)))
                            for b in [i * math.tau / 5 for i in range(5)]])
        for x, y in zip(anneaux, anneaux[1:]):
            for i in range(5):
                f = bm.faces.new((x[i], x[(i + 1) % 5], y[(i + 1) % 5], y[i]))
                f.material_index = 1
    # Le cristal : un losange allonge a six faces.
    bas = bm.verts.new((0, 0, 0.88))
    haut = bm.verts.new((0, 0, 1.12))
    milieu = [bm.verts.new((0.035 * math.cos(a), 0.035 * math.sin(a), 0.99))
              for a in [i * math.tau / 6 for i in range(6)]]
    for i in range(6):
        for f in (bm.faces.new((bas, milieu[(i + 1) % 6], milieu[i])),
                  bm.faces.new((milieu[i], milieu[(i + 1) % 6], haut))):
            f.material_index = 2
    o = objet("baton", bm, mats)
    for p in o.data.polygons:
        if p.material_index == 2:
            p.use_smooth = False
    return o


def exporter(o, fichier):
    for x in bpy.context.scene.objects:
        x.select_set(x == o)
    bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=os.path.join(DOSSIER, fichier), export_format='GLB',
                              use_selection=True, export_yup=True, export_materials='EXPORT')
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    print("ARME %-10s %4d triangles, %.2f m" % (fichier, tris, o.dimensions.z))


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    exporter(epee(), "epee.glb")
    exporter(baton(), "baton.glb")


# Lance seulement si on execute ce fichier (pas quand forage.py
# l'importe pour reprendre ses fonctions).
if __name__ == "__main__":
    main()
