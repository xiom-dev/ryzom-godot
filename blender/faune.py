# Fabrique la faune de la demo : modeles/tarlin.glb.
#
# Le tarlin : herbivore original de l'ile (invente pour la demo), a six
# pattes, qui vit en troupeau. Corps en tonneau, long cou, tete plate a
# museau court, deux cornes recourbees vers l'arriere, queue epaisse.
# Robe brun-olive rayee sur le dos, ventre clair, sabots sombres.
#
# Fabrication : un "squelette" de points relies (comme les troncs d'arbre
# de fabrique.py), habille par le modificateur Skin (une peau de rayon
# choisi autour de chaque segment, comme un ballon gonfle autour d'un fil
# de fer), lisse. Puis un vrai squelette d'os (Armature) pose sur les memes
# points ; Blender calcule lui-meme quelle partie de la peau suit quel os
# ("poids automatiques").
# Les animations sont calculees ici, image par image :
#   repos  : respire, tourne la tete, balance la queue (3 s) ;
#   marche : trois pattes a la fois, en triangle, comme les insectes (1,2 s) ;
#   broute : cou baisse jusqu'a l'herbe, machonne (3 s) ;
#   fuite  : meme pas, plus ample et plus rapide (0,5 s) ;
#   mort   : tombe sur le flanc, pattes repliees (1 s, une seule fois).
# Le script affiche la vitesse de la marche et de la fuite (m/s) : le jeu
# s'en sert pour que les pattes ne glissent pas sur le sol.
#
# A lancer (Blender sans fenetre, quelques secondes) :
#   flatpak run --command=blender org.blender.Blender -b --factory-startup \
#       --python /home/ludo/jeu/ryzom/ryzom-godot/blender/faune.py

import math
import os

import bpy
from mathutils import Matrix, Quaternion, Vector, noise

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.normpath(os.path.join(ICI, "..", "modeles", "tarlin.glb"))
IPS = 24                     # images par seconde

# Reperes (Blender, Z vers le haut) : le tarlin regarde vers +Y, sa droite
# est +X. Dans Godot, +Y de Blender devient l'avant (-Z).
AVANT = Vector((0, 1, 0))
HAUT = Vector((0, 0, 1))
COTE = Vector((1, 0, 0))

# Points du corps : nom -> (position, rayon de la peau), en metres.
POINTS = {
    "queue_bout": ((0, -1.95, 0.95), 0.05),
    "queue_mi": ((0, -1.45, 1.15), 0.12),
    "queue_base": ((0, -1.05, 1.30), 0.24),
    "bassin": ((0, -0.72, 1.36), 0.46),
    "milieu": ((0, 0.0, 1.42), 0.52),
    "poitrine": ((0, 0.62, 1.38), 0.48),
    "cou_base": ((0, 0.95, 1.52), 0.27),
    "cou_mi": ((0, 1.40, 1.86), 0.18),
    "tete": ((0, 1.75, 2.02), 0.22),
    "museau": ((0, 2.08, 1.91), 0.14),
    "museau_bout": ((0, 2.24, 1.83), 0.09),
}
CHAINE = ["queue_bout", "queue_mi", "queue_base", "bassin", "milieu", "poitrine",
          "cou_base", "cou_mi", "tete", "museau", "museau_bout"]
# Pattes : avant, milieu, arriere ; rattachees a ce point du corps.
PAIRES = {"av": (0.55, "poitrine"), "mi": (0.0, "milieu"), "ar": (-0.65, "bassin")}
COTES = {"g": -1, "d": 1}


def vider():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def chaines():
    # Le corps en plusieurs chaines de points, chacune habillee a part : le
    # tronc (de la queue au museau), chaque patte, chaque corne. Les pattes
    # et les cornes partent de l'interieur du corps : les morceaux se
    # recouvrent, sans couture visible. (Une seule peau avec des
    # embranchements faisait des plaques plates aux hanches.)
    tronc = [POINTS[n] for n in CHAINE]
    liste = [tronc]
    reperes = {n: POINTS[n][0] for n in POINTS}
    for p, (y, corps) in PAIRES.items():
        for s, sx in COTES.items():
            n = "%s_%s" % (p, s)
            patte = [((0.20 * sx, y, 1.22), 0.17), ((0.50 * sx, y + 0.12, 0.62), 0.095),
                     ((0.50 * sx, y - 0.02, 0.13), 0.07), ((0.52 * sx, y + 0.09, 0.03), 0.08)]
            liste.append(patte)
            for nom, (pos, r) in zip(("hanche_", "genou_", "cheville_", "sabot_"), patte):
                reperes[nom + n] = pos
    for s, sx in COTES.items():
        corne = [((0.08 * sx, 1.72, 2.08), 0.07), ((0.16 * sx, 1.70, 2.17), 0.065),
                 ((0.32 * sx, 1.50, 2.36), 0.045), ((0.38 * sx, 1.24, 2.34), 0.02)]
        liste.append(corne)
        for k, (pos, r) in enumerate(corne[1:]):
            reperes["corne%d_%s" % (k + 1, s)] = pos
    return liste, reperes


def evaluer(o, nom="tarlin"):
    bpy.context.view_layer.update()
    evalue = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    m = bpy.data.meshes.new_from_object(evalue)
    bpy.data.objects.remove(o, do_unlink=True)
    o = bpy.data.objects.new(nom, m)
    bpy.context.scene.collection.objects.link(o)
    return o


def peau(liste):
    # Chaque chaine : fil de fer + modificateur Skin + lissage, fige ; puis
    # tous les morceaux reunis en un seul objet.
    morceaux = []
    for chaine in liste:
        m = bpy.data.meshes.new("morceau")
        m.from_pydata([c[0] for c in chaine], [(i, i + 1) for i in range(len(chaine) - 1)], [])
        o = bpy.data.objects.new("morceau", m)
        bpy.context.scene.collection.objects.link(o)
        o.modifiers.new("peau", 'SKIN')
        for i, c in enumerate(chaine):
            m.skin_vertices[0].data[i].radius = (c[1], c[1])
        m.skin_vertices[0].data[0].use_root = True
        o.modifiers.new("lisse", 'SUBSURF').levels = 2
        morceaux.append(evaluer(o))
    for x in bpy.context.scene.objects:
        x.select_set(x in morceaux)
    bpy.context.view_layer.objects.active = morceaux[0]
    bpy.ops.object.join()
    o = morceaux[0]
    # Surface un peu irreguliere (muscles, poil), puis allegement.
    for v in o.data.vertices:
        v.co += v.normal * noise.noise(v.co * 3.0) * 0.025
    d = o.modifiers.new("allege", 'DECIMATE')
    d.ratio = min(1.0, 2500 / len(o.data.polygons))
    o = evaluer(o)
    # L'allegement laisse parfois des faces ou aretes degenerees (sommets
    # confondus) : on les retire ici, sinon l'export glTF le signale.
    if o.data.validate():
        print("FAUNE maillage nettoye")
    o.data.shade_smooth()
    return o


def peindre(o):
    # Couleur de chaque sommet (le materiau "faune" du jeu la reprend).
    m = o.data
    attr = m.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
    robe = Vector((0.40, 0.34, 0.20))
    raie = Vector((0.19, 0.16, 0.10))
    ventre = Vector((0.74, 0.66, 0.50))
    corne = Vector((0.86, 0.80, 0.64))
    sabot = Vector((0.12, 0.10, 0.08))
    for v in m.vertices:
        p, n = v.co, v.normal
        c = robe.copy()
        if n.z > 0.25 and p.y < 1.0 and math.sin(p.y * 9.0 + noise.noise(p * 2.0) * 1.5) > 0.35:
            c = raie.copy()                                   # rayures du dos
        if n.z < -0.2 and p.z > 0.9:
            c = c.lerp(ventre, min(1.0, (-n.z - 0.2) * 2.0))  # ventre clair
        if p.y > 1.95:
            c = c.lerp(ventre, 0.5)                           # museau
        if p.z > 2.06 and abs(p.x) > 0.08:
            c = corne.copy()
        if p.z < 0.16:
            c = sabot.copy()
        c *= 0.9 + 0.2 * noise.noise(p * 5.0 + Vector((7, 0, 0)))
        # Les couleurs de sommets du glTF sont "lineaires" : on convertit
        # depuis les couleurs d'ecran (sRGB), sinon tout parait delave.
        attr.data[v.index].color = (c.x ** 2.2, c.y ** 2.2, c.z ** 2.2, 1.0)
    mat = bpy.data.materials.new("faune")
    m.materials.append(mat)


def squelette(pts):
    # Les os, poses sur les points du corps. "Head" = debut de l'os, "tail"
    # = fin ; chaque os tourne autour de son debut.
    a = bpy.data.armatures.new("tarlin_os")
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

    P = pts
    os_entre("racine", (0, 0, 0), (0, 0, 0.4))
    os_entre("dos", P["bassin"], P["milieu"], "racine")
    os_entre("poitrine", P["milieu"], P["poitrine"], "dos")
    os_entre("cou_1", P["cou_base"], P["cou_mi"], "poitrine")
    os_entre("cou_2", P["cou_mi"], P["tete"], "cou_1")
    os_entre("tete", P["tete"], P["museau_bout"], "cou_2")
    os_entre("queue_1", P["queue_base"], P["queue_mi"], "dos")
    os_entre("queue_2", P["queue_mi"], P["queue_bout"], "queue_1")
    for s in COTES:
        os_entre("corne_" + s, P["corne1_" + s], P["corne3_" + s], "tete")
    for p, (y, corps) in PAIRES.items():
        parent = {"poitrine": "poitrine", "milieu": "dos", "bassin": "dos"}[corps]
        for s in COTES:
            n = "%s_%s" % (p, s)
            os_entre("cuisse_" + n, P["hanche_" + n], P["genou_" + n], parent)
            os_entre("jambe_" + n, P["genou_" + n], P["cheville_" + n], "cuisse_" + n)
            os_entre("pied_" + n, P["cheville_" + n], P["sabot_" + n], "jambe_" + n)
    bpy.ops.object.mode_set(mode='OBJECT')
    return arm


def lier(o, arm):
    for x in bpy.context.scene.objects:
        x.select_set(x in (o, arm))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')


# --- Animations ---------------------------------------------------------

def repere(arm, pb):
    return arm.matrix_world.to_3x3() @ pb.bone.matrix_local.to_3x3()


def tourne(arm, pb, axe, angle):
    # Rotation autour d'un axe de la scene, exprimee dans le repere de l'os.
    return Quaternion((repere(arm, pb).inverted() @ axe).normalized(), angle)


def decale(arm, pb, v):
    return repere(arm, pb).inverted() @ v


def douce(t):
    return 0.5 - 0.5 * math.cos(math.pi * t)


def pas(arm, os_, p, ampleur, levee, rebond):
    # Une image du pas a trois pattes. Groupe A (avant gauche, milieu droit,
    # arriere gauche) et groupe B (les trois autres) alternent : pendant
    # que l'un pousse au sol, l'autre se leve et revient vers l'avant.
    for paire in PAIRES:
        for s in COTES:
            groupe_a = (paire == "mi") == (s == "d")
            q = (p + (0.0 if groupe_a else 0.5)) % 1.0
            if q < 0.5:
                angle = ampleur * (1.0 - 4.0 * q)            # appui : de l'avant vers l'arriere
                pli = 0.0
            else:
                t = (q - 0.5) * 2.0
                angle = ampleur * (2.0 * douce(t) - 1.0)     # en l'air : retour vers l'avant
                pli = levee * math.sin(math.pi * t)
            n = "%s_%s" % (paire, s)
            os_["cuisse_" + n].rotation_quaternion = tourne(arm, os_["cuisse_" + n], COTE, angle)
            os_["jambe_" + n].rotation_quaternion = tourne(arm, os_["jambe_" + n], COTE, -pli)
            os_["pied_" + n].rotation_quaternion = tourne(arm, os_["pied_" + n], COTE, pli * 0.6)
    # Le corps monte un peu a chaque appui (deux fois par cycle).
    os_["racine"].location = decale(arm, os_["racine"], HAUT * rebond * math.cos(4.0 * math.pi * p))
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], COTE, 0.05 * math.sin(4.0 * math.pi * p))
    queue(arm, os_, math.tau * p, 0.15)


def queue(arm, os_, phase, ampleur):
    os_["queue_1"].rotation_quaternion = tourne(arm, os_["queue_1"], HAUT, ampleur * math.sin(phase))
    os_["queue_2"].rotation_quaternion = tourne(arm, os_["queue_2"], HAUT, ampleur * 1.5 * math.sin(phase - 0.9))


def pose_repos(arm, os_, p):
    ph = math.tau * p
    os_["racine"].location = decale(arm, os_["racine"], HAUT * 0.012 * math.sin(2 * ph))
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], HAUT, 0.25 * math.sin(ph))
    os_["tete"].rotation_quaternion = tourne(arm, os_["tete"], COTE, 0.08 * math.sin(2 * ph + 1.0))
    queue(arm, os_, 2 * ph, 0.18)


def pose_broute(arm, os_, p):
    ph = math.tau * p
    os_["poitrine"].rotation_quaternion = tourne(arm, os_["poitrine"], COTE, -0.15)
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], COTE, -1.0)
    os_["cou_2"].rotation_quaternion = tourne(arm, os_["cou_2"], COTE, -0.5)
    # Machonne : petits coups de tete, trois par seconde.
    os_["tete"].rotation_quaternion = tourne(arm, os_["tete"], COTE, -0.3 + 0.07 * math.sin(9 * ph))
    # Pattes avant un peu ecartees pour baisser le poitrail.
    for s, sx in COTES.items():
        os_["cuisse_av_" + s].rotation_quaternion = tourne(arm, os_["cuisse_av_" + s], AVANT, 0.12 * sx)
    os_["racine"].location = decale(arm, os_["racine"], HAUT * -0.05)
    queue(arm, os_, ph, 0.12)


def pose_marche(arm, os_, p):
    pas(arm, os_, p, math.radians(18), math.radians(40), 0.025)


def pose_fuite(arm, os_, p):
    pas(arm, os_, p, math.radians(30), math.radians(65), 0.06)
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], COTE, 0.15 + 0.08 * math.sin(4 * math.pi * p))


def pose_mort(arm, os_, p):
    t = douce(min(1.0, p * 1.2))
    os_["racine"].rotation_quaternion = tourne(arm, os_["racine"], AVANT, math.radians(85) * t)
    os_["racine"].location = decale(arm, os_["racine"], HAUT * 0.42 * t)
    for paire in PAIRES:
        for s in COTES:
            n = "%s_%s" % (paire, s)
            os_["cuisse_" + n].rotation_quaternion = tourne(arm, os_["cuisse_" + n], COTE, 0.5 * t)
            os_["jambe_" + n].rotation_quaternion = tourne(arm, os_["jambe_" + n], COTE, -1.0 * t)
    os_["cou_1"].rotation_quaternion = tourne(arm, os_["cou_1"], COTE, -0.4 * t)


def fabriquer(arm, nom, duree, pose):
    # Toutes les images de l'animation ; tous les os recoivent une cle,
    # pour que chaque animation remplace entierement la precedente.
    act = bpy.data.actions.new(nom)
    arm.animation_data_create()
    arm.animation_data.action = act
    os_ = arm.pose.bones
    images = max(2, round(duree * IPS))
    for f in range(images + 1):
        for pb in os_:
            pb.rotation_mode = 'QUATERNION'
            pb.location = (0, 0, 0)
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.scale = (1, 1, 1)
        pose(arm, os_, f / images)
        for pb in os_:
            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("scale", frame=f)
    return act


def vitesse(arm, duree, pose):
    # Vitesse a laquelle le corps doit avancer pour que les sabots au sol
    # ne glissent pas : chemin parcouru par un sabot pendant son appui.
    os_ = arm.pose.bones
    positions = []
    for p in (0.0, 0.5):
        for pb in os_:
            pb.location = (0, 0, 0)
            pb.rotation_quaternion = (1, 0, 0, 0)
        pose(arm, os_, p)
        bpy.context.view_layer.update()
        positions.append((arm.matrix_world @ os_["pied_mi_d"].tail).y)
    return abs(positions[0] - positions[1]) / (duree / 2.0)


def main():
    vider()
    liste, reperes = chaines()
    o = peau(liste)
    peindre(o)
    arm = squelette(reperes)
    lier(o, arm)
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    v_marche = vitesse(arm, 1.2, pose_marche)
    v_fuite = vitesse(arm, 0.5, pose_fuite)

    anims = [("repos", 3.0, pose_repos), ("marche", 1.2, pose_marche),
             ("broute", 3.0, pose_broute), ("fuite", 0.5, pose_fuite), ("mort", 1.0, pose_mort)]
    actions = [(nom, fabriquer(arm, nom, d, pose)) for nom, d, pose in anims]
    ad = arm.animation_data
    ad.action = None
    for nom, act in actions:
        piste = ad.nla_tracks.new()
        piste.name = nom
        piste.strips.new(nom, 0, act)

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
    print("TARLIN %d triangles, %d os, %d sommets sans os, marche %.2f m/s, fuite %.2f m/s -> %s"
          % (tris, len(arm.data.bones), sans_poids, v_marche, v_fuite, SORTIE))


# Lance seulement si on execute ce fichier (pas quand rodecroc.py l'importe
# pour reprendre la peau, les os et les cles d'animation).
if __name__ == "__main__":
    main()
