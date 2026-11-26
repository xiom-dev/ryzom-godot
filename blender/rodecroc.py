# Fabrique le predateur de la demo : modeles/rodecroc.glb.
#
# Le rodecroc : carnassier original de l'ile (invente pour la demo). Quatre
# pattes, corps long et bas, taille fine, pattes arriere coudees comme
# celles d'un chien, longue queue. Tete allongee a machoire mobile, deux
# cornes courtes couchees vers l'arriere, une crete d'epines rouges sur le
# dos. Robe gris ardoise barree de bandes sombres, ventre clair, yeux
# jaunes.
#
# Meme fabrication que le tarlin (faune.py, dont on reprend les outils) :
# chaines de points habillees par le modificateur Skin, os poses sur les
# memes points, poids automatiques, animations calculees image par image :
#   repos   : respire, regarde autour de lui, queue qui ondule (3 s) ;
#   marche  : pas a quatre temps, une patte apres l'autre (1 s) ;
#   course  : galop, pattes par paires, dos qui se plie et se deplie (0,5 s) ;
#   menace  : tapi, gueule ouverte, queue levee qui fouette (1,5 s) ;
#   attaque : recule, bondit gueule ouverte, claque des machoires (0,8 s,
#             une fois) ;
#   mort    : tombe sur le flanc (1 s, une fois).
# Le script affiche les vitesses de marche et de course (m/s) : le jeu s'en
# sert pour que les pattes ne glissent pas.
#
# A lancer (Blender sans fenetre, quelques secondes) :
#   flatpak run --command=blender org.blender.Blender -b --factory-startup \
#       --python /home/ludo/jeu/ryzom/ryzom-godot/blender/rodecroc.py

import math
import os
import sys

import bpy
from mathutils import Vector, noise

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.normpath(os.path.join(ICI, "..", "modeles", "rodecroc.glb"))
sys.path.insert(0, ICI)
from faune import AVANT, COTE, HAUT, decale, douce, fabriquer, lier, peau, tourne, vider  # noqa: E402

# Points du tronc : nom -> (position, rayon de la peau), en metres.
# Il regarde vers +Y, sa droite est +X (comme le tarlin).
POINTS = {
    "queue_bout": ((0, -2.65, 0.50), 0.03),
    "queue_mi": ((0, -2.0, 0.72), 0.07),
    "queue_base": ((0, -1.35, 0.95), 0.13),
    "bassin": ((0, -0.9, 1.02), 0.27),
    "milieu": ((0, -0.3, 0.97), 0.29),
    "poitrine": ((0, 0.35, 1.05), 0.34),
    "cou_base": ((0, 0.75, 1.12), 0.21),
    "cou_mi": ((0, 1.05, 1.2), 0.16),
    "tete": ((0, 1.32, 1.23), 0.17),
    "museau": ((0, 1.62, 1.16), 0.11),
    "museau_bout": ((0, 1.84, 1.1), 0.07),
}
CHAINE = ["queue_bout", "queue_mi", "queue_base", "bassin", "milieu", "poitrine",
          "cou_base", "cou_mi", "tete", "museau", "museau_bout"]
MACHOIRE = [((0, 1.3, 1.11), 0.09), ((0, 1.55, 1.04), 0.075), ((0, 1.78, 0.99), 0.045)]
# Pattes : position le long du corps, et point du corps qui les porte.
PATTES = {"av": (0.38, "poitrine"), "ar": (-0.88, "bassin")}
COTES = {"g": -1, "d": 1}
# Epines de la crete : position le long du dos, hauteur du dos a cet endroit.
CRETE = [(0.45, 1.38), (0.1, 1.33), (-0.25, 1.27), (-0.6, 1.28), (-0.95, 1.27)]


def dessus_du_dos(y):
    # Hauteur du dos en y (entre deux epines, en ligne droite).
    pts = sorted(CRETE)
    if y <= pts[0][0]:
        return pts[0][1]
    for (y1, z1), (y2, z2) in zip(pts, pts[1:]):
        if y <= y2:
            return z1 + (z2 - z1) * (y - y1) / (y2 - y1)
    return pts[-1][1]


def chaines():
    tronc = [POINTS[n] for n in CHAINE]
    liste = [tronc, MACHOIRE]
    reperes = {n: POINTS[n][0] for n in POINTS}
    reperes["machoire"] = MACHOIRE[0][0]
    reperes["machoire_bout"] = MACHOIRE[-1][0]
    for p, (y, corps) in PATTES.items():
        for s, sx in COTES.items():
            n = "%s_%s" % (p, s)
            if p == "av":
                # Coude vers l'arriere.
                patte = [((0.17 * sx, y, 0.98), 0.15), ((0.27 * sx, y - 0.12, 0.56), 0.085),
                         ((0.25 * sx, y + 0.02, 0.17), 0.06), ((0.26 * sx, y + 0.13, 0.035), 0.065)]
            else:
                # Genou vers l'avant, jarret vers l'arriere (comme un chien).
                patte = [((0.17 * sx, y, 0.98), 0.19), ((0.27 * sx, y + 0.2, 0.58), 0.1),
                         ((0.26 * sx, y - 0.16, 0.24), 0.06), ((0.27 * sx, y + 0.04, 0.035), 0.065)]
            liste.append(patte)
            for nom, (pos, r) in zip(("hanche_", "genou_", "cheville_", "griffe_"), patte):
                reperes[nom + n] = pos
    for s, sx in COTES.items():
        liste.append([((0.07 * sx, 1.3, 1.33), 0.045), ((0.12 * sx, 1.15, 1.42), 0.035),
                      ((0.15 * sx, 0.98, 1.45), 0.012)])
    # Crete : cinq epines sur le dos, penchees vers l'arriere.
    for y, dessus in CRETE:
        liste.append([((0, y, dessus - 0.06), 0.05), ((0, y - 0.14, dessus + 0.24), 0.008)])
    return liste, reperes


def peindre(o):
    m = o.data
    attr = m.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
    robe = Vector((0.31, 0.34, 0.37))
    bande = Vector((0.11, 0.12, 0.14))
    ventre = Vector((0.63, 0.6, 0.54))
    crete = Vector((0.55, 0.16, 0.1))
    corne = Vector((0.2, 0.17, 0.15))
    griffe = Vector((0.08, 0.07, 0.07))
    oeil = Vector((1.0, 0.78, 0.12))
    for v in m.vertices:
        p, n = v.co, v.normal
        c = robe.copy()
        if n.z > 0.1 and -2.2 < p.y < 0.9 and math.sin(p.y * 7.0 + noise.noise(p * 2.5) * 1.2) > 0.4:
            c = bande.copy()                                  # bandes du dos
        if n.z < -0.2 and p.z > 0.6 and p.y < 1.25:
            c = c.lerp(ventre, min(1.0, (-n.z - 0.2) * 2.0))  # ventre clair
        if p.y > 1.25 and p.z < 1.08:
            c = c.lerp(ventre, 0.45)                          # dessous de la gueule
        if abs(p.x) < 0.07 and -1.25 < p.y < 0.6 and p.z > dessus_du_dos(p.y) + 0.02:
            c = crete.lerp(Vector((0.85, 0.3, 0.15)), min(1.0, (p.z - dessus_du_dos(p.y)) * 4.0))  # epines
        if abs(p.x) > 0.07 and p.z > 1.36 and 0.9 < p.y < 1.25:
            c = corne.copy()
        if (Vector((abs(p.x), p.y, p.z)) - Vector((0.12, 1.45, 1.27))).length < 0.06:
            c = oeil.copy()
        if p.z < 0.07:
            c = griffe.copy()
        c *= 0.9 + 0.2 * noise.noise(p * 5.0 + Vector((3, 0, 0)))
        attr.data[v.index].color = (c.x ** 2.2, c.y ** 2.2, c.z ** 2.2, 1.0)
    m.materials.append(bpy.data.materials.new("faune"))


def squelette(P):
    a = bpy.data.armatures.new("rodecroc_os")
    arm = bpy.data.objects.new("Armature", a)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    os_ = {}

    def os_entre(nom, debut, fin, parent=None):
        b = a.edit_bones.new(nom)
        b.head = Vector(debut)
        b.tail = Vector(fin)
        if parent:
            b.parent = os_[parent]
        os_[nom] = b

    os_entre("racine", (0, 0, 0), (0, 0, 0.4))
    os_entre("dos", P["bassin"], P["milieu"], "racine")
    os_entre("poitrine", P["milieu"], P["poitrine"], "dos")
    os_entre("cou_1", P["cou_base"], P["cou_mi"], "poitrine")
    os_entre("cou_2", P["cou_mi"], P["tete"], "cou_1")
    os_entre("tete", P["tete"], P["museau_bout"], "cou_2")
    os_entre("machoire", P["machoire"], P["machoire_bout"], "tete")
    os_entre("queue_1", P["queue_base"], P["queue_mi"], "dos")
    os_entre("queue_2", P["queue_mi"], P["queue_bout"], "queue_1")
    for p, (y, corps) in PATTES.items():
        for s in COTES:
            n = "%s_%s" % (p, s)
            os_entre("cuisse_" + n, P["hanche_" + n], P["genou_" + n], "poitrine" if p == "av" else "dos")
            os_entre("jambe_" + n, P["genou_" + n], P["cheville_" + n], "cuisse_" + n)
            os_entre("pied_" + n, P["cheville_" + n], P["griffe_" + n], "jambe_" + n)
    bpy.ops.object.mode_set(mode='OBJECT')
    return arm


# --- Animations ---------------------------------------------------------

def gueule(arm, os_, ouverture):
    os_["machoire"].rotation_quaternion = tourne(arm, os_["machoire"], COTE, -ouverture)


def queue(arm, os_, phase, ampleur, levee=0.0):
    os_["queue_1"].rotation_quaternion = tourne(arm, os_["queue_1"], HAUT, ampleur * math.sin(phase)) \
        @ tourne(arm, os_["queue_1"], COTE, -levee)
    os_["queue_2"].rotation_quaternion = tourne(arm, os_["queue_2"], HAUT, ampleur * 1.6 * math.sin(phase - 1.0))


def pas(arm, os_, p, phases, ampleur, levee, appui, rebond):
    # Une image du pas. Chaque patte a sa phase ; pendant "appui" (part du
    # cycle) elle pousse au sol de l'avant vers l'arriere, puis elle se
    # leve, se plie et revient vers l'avant.
    for n, phase in phases.items():
        q = (p - phase) % 1.0
        if q < appui:
            angle = ampleur * (1.0 - 2.0 * q / appui)
            pli = 0.0
        else:
            t = (q - appui) / (1.0 - appui)
            angle = ampleur * (2.0 * douce(t) - 1.0)
            pli = levee * math.sin(math.pi * t)
        os_["cuisse_" + n].rotation_quaternion = tourne(arm, os_["cuisse_" + n], COTE, angle)
        os_["jambe_" + n].rotation_quaternion = tourne(arm, os_["jambe_" + n], COTE, -pli)
        os_["pied_" + n].rotation_quaternion = tourne(arm, os_["pied_" + n], COTE, pli * 0.7)
    os_["racine"].location = decale(arm, os_["racine"], HAUT * rebond * math.cos(4.0 * math.pi * p))


MARCHE = {"ar_g": 0.0, "av_g": 0.25, "ar_d": 0.5, "av_d": 0.75}
GALOP = {"ar_g": 0.0, "ar_d": 0.08, "av_g": 0.5, "av_d": 0.58}


def pose_repos(arm, os_, p):
    ph = math.tau * p
    os_["racine"].location = decale(arm, os_["racine"], HAUT * 0.01 * math.sin(2 * ph))
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], HAUT, 0.35 * math.sin(ph))
    os_["tete"].rotation_quaternion = tourne(arm, os_["tete"], COTE, 0.1 * math.sin(2 * ph + 1.0))
    gueule(arm, os_, 0.06 + 0.06 * math.sin(2 * ph))
    queue(arm, os_, 2 * ph, 0.25)


def pose_marche(arm, os_, p):
    pas(arm, os_, p, MARCHE, math.radians(20), math.radians(45), 0.6, 0.015)
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], COTE, -0.12 + 0.05 * math.sin(4 * math.pi * p))
    queue(arm, os_, math.tau * p, 0.2)


def pose_course(arm, os_, p):
    pas(arm, os_, p, GALOP, math.radians(38), math.radians(80), 0.4, 0.07)
    # Le dos se plie quand les pattes se rassemblent, se deplie au bond.
    pli = 0.14 * math.sin(math.tau * p)
    os_["dos"].rotation_quaternion = tourne(arm, os_["dos"], COTE, pli)
    os_["poitrine"].rotation_quaternion = tourne(arm, os_["poitrine"], COTE, -pli)
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], COTE, -0.25 + 0.1 * math.sin(math.tau * p + 1.0))
    gueule(arm, os_, 0.2)
    queue(arm, os_, math.tau * p, 0.1, 0.25)


def pose_menace(arm, os_, p):
    ph = math.tau * p
    os_["racine"].location = decale(arm, os_["racine"], HAUT * -0.12)
    for s in COTES:
        for n in ("av_" + s, "ar_" + s):
            os_["cuisse_" + n].rotation_quaternion = tourne(arm, os_["cuisse_" + n], COTE, 0.18 if n[:2] == "av" else -0.1)
            os_["jambe_" + n].rotation_quaternion = tourne(arm, os_["jambe_" + n], COTE, -0.25)
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], COTE, -0.3)
    os_["tete"].rotation_quaternion = tourne(arm, os_["tete"], COTE, 0.22 + 0.03 * math.sin(6 * ph))
    gueule(arm, os_, 0.55 + 0.08 * math.sin(9 * ph))      # gronde : la gueule tremble
    queue(arm, os_, 3 * ph, 0.45, 0.45)                     # queue levee, qui fouette


def pose_attaque(arm, os_, p):
    # 0 -> 0,35 : se ramasse en arriere ; 0,35 -> 0,55 : bondit, gueule
    # grande ouverte ; 0,55 : claque ; puis revient.
    if p < 0.35:
        t = douce(p / 0.35)
        avance, bas, ouverture = -0.18 * t, -0.12 * t, 0.3 * t
    elif p < 0.55:
        t = douce((p - 0.35) / 0.2)
        avance, bas, ouverture = -0.18 + 0.68 * t, -0.12 + 0.12 * t, 0.3 + 0.5 * t
    else:
        t = douce((p - 0.55) / 0.45)
        avance, bas, ouverture = 0.5 * (1.0 - t), 0.0, 0.8 * max(0.0, 1.0 - (p - 0.55) / 0.06)
    os_["racine"].location = decale(arm, os_["racine"], AVANT * avance + HAUT * bas)
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], COTE, -0.35 + 0.25 * (avance + 0.18))
    os_["tete"].rotation_quaternion = tourne(arm, os_["tete"], COTE, 0.25 * min(1.0, ouverture * 2.0))
    gueule(arm, os_, ouverture)
    for s in COTES:
        os_["cuisse_av_" + s].rotation_quaternion = tourne(arm, os_["cuisse_av_" + s], COTE, 0.6 * max(0.0, avance))
    queue(arm, os_, math.tau * p, 0.15, 0.3)


def pose_mort(arm, os_, p):
    t = douce(min(1.0, p * 1.2))
    os_["racine"].rotation_quaternion = tourne(arm, os_["racine"], AVANT, math.radians(85) * t)
    os_["racine"].location = decale(arm, os_["racine"], HAUT * 0.28 * t)
    for n in ("av_g", "av_d", "ar_g", "ar_d"):
        os_["cuisse_" + n].rotation_quaternion = tourne(arm, os_["cuisse_" + n], COTE, 0.4 * t)
        os_["jambe_" + n].rotation_quaternion = tourne(arm, os_["jambe_" + n], COTE, -0.8 * t)
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], COTE, -0.3 * t)
    gueule(arm, os_, 0.35 * t)


def vitesse(arm, duree, pose, phases, appui):
    # Chemin parcouru par une griffe pendant son appui, divise par la
    # duree de l'appui : la vitesse ou elle ne glisse pas.
    os_ = arm.pose.bones
    debut = phases["ar_d"]
    positions = []
    for p in (debut, debut + appui):
        for pb in os_:
            pb.location = (0, 0, 0)
            pb.rotation_quaternion = (1, 0, 0, 0)
        pose(arm, os_, p % 1.0 if p < 1.0 else p - 1.0 + 1e-6)
        bpy.context.view_layer.update()
        positions.append((arm.matrix_world @ os_["pied_ar_d"].tail).y)
    return abs(positions[0] - positions[1]) / (duree * appui)


def main():
    vider()
    liste, reperes = chaines()
    o = peau(liste)
    o.name = "rodecroc"
    o.data.name = "rodecroc"
    peindre(o)
    arm = squelette(reperes)
    lier(o, arm)
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    v_marche = vitesse(arm, 1.0, pose_marche, MARCHE, 0.6)
    v_course = vitesse(arm, 0.5, pose_course, GALOP, 0.4)

    anims = [("repos", 3.0, pose_repos), ("marche", 1.0, pose_marche), ("course", 0.5, pose_course),
             ("menace", 1.5, pose_menace), ("attaque", 0.8, pose_attaque), ("mort", 1.0, pose_mort)]
    actions = [(nom, fabriquer(arm, nom, d, pose)) for nom, d, pose in anims]
    ad = arm.animation_data
    ad.action = None
    for nom, act in actions:
        piste = ad.nla_tracks.new()
        piste.name = nom
        piste.strips.new(nom, 0, act)

    # Juste avant l'export : si la peinture ou le squelette ont laisse le
    # maillage mal forme, on le corrige ici (et on le dit dans le journal).
    if o.data.validate():
        print("RODECROC maillage corrige juste avant l'export")

    for x in bpy.context.scene.objects:
        x.select_set(x in (o, arm))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=SORTIE, export_format='GLB', use_selection=True, export_yup=True,
        export_apply=False, export_skins=True, export_animations=True,
        export_animation_mode='NLA_TRACKS', export_materials='EXPORT',
        export_vertex_color='NAME', export_vertex_color_name="Color")
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    sans_poids = sum(1 for v in o.data.vertices if not v.groups)
    print("RODECROC %d triangles, %d os, %d sommets sans os, marche %.2f m/s, course %.2f m/s -> %s"
          % (tris, len(arm.data.bones), sans_poids, v_marche, v_course, SORTIE))


main()
