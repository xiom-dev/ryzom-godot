# Prepare le dragon-monture pour le jeu : modeles/dragon.glb.
#
# Modele d'origine : "Black Dragon with Idle Animation" par 3DHaupt
# (Sketchfab), licence Creative Commons Attribution-NonCommercial : on doit
# citer l'auteur, et pas d'usage commercial (voir modeles/SOURCES.md).
# Fichier d'origine (FBX) et textures : blender/dragon_source/.
#
# Ce que fait ce script :
#   - ouvre le FBX, retire le sol et la lampe fournis avec ;
#   - met le dragon a la taille d'une monture (1/10 : selle a 1,95 m du sol,
#     10,8 m de long), tete vers l'avant du jeu, selle au-dessus de
#     l'origine (la ou se pose le cavalier) ;
#   - garde son animation "idle" (au sol : il respire, regarde autour) ;
#   - fabrique 2 animations de vol a partir de son squelette, pattes
#     repliees vers l'arriere dans les deux :
#       "vol"   : battement d'ailes (coup vers le bas rapide, aile a moitie
#                 repliee en remontant, corps porte par chaque coup, tete
#                 stable, queue qui ondule) ;
#       "plane" : ailes grandes ouvertes et immobiles, legerement relevees
#                 en V ; seuls les bouts d'ailes et la queue bougent un peu ;
#   - un seul materiau "dragon" : Godot le remplace par materiaux/dragon.tres.
#
# A lancer depuis un terminal (Blender sans fenetre, quelques secondes) :
#   flatpak run --command=blender org.blender.Blender -b --factory-startup \
#       --python /home/ludo/jeu/ryzom/ryzom-godot/blender/dragon.py

import math
import os

import bpy
from mathutils import Matrix, Quaternion, Vector

ICI = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(ICI, "dragon_source", "source", "ef2da8ba53194e35a4be77969cff3949.fbx.fbx")
SORTIE = os.path.normpath(os.path.join(ICI, "..", "modeles", "dragon.glb"))

ECHELLE = 0.1
SELLE_Y = 4.0          # la selle, sur le dos, en unites d'origine (axe Y)
DUREE_BATTEMENT = 38   # images par battement d'ailes (24 par seconde) : 1,6 s
DUREE_PLANE = 72       # un cycle des petits mouvements en plane : 3 s

# Directions dans le fichier d'origine (Blender, Z vers le haut) : la tete
# regarde vers -Y, l'aile gauche est du cote +X.
AVANT = Vector((0, -1, 0))
HAUT = Vector((0, 0, 1))
COTE = Vector((1, 0, 0))


def importer():
    # Contournement : le lecteur FBX de Blender 5.2 plante sur les lampes du
    # fichier (reglage "cast_shadow" disparu) ; on remplace la lampe par une
    # lampe vide, retiree juste apres.
    import io_scene_fbx.import_fbx as lecteur_fbx
    lampe = lecteur_fbx.blen_read_light

    def lampe_sure(*args, **kw):
        try:
            return lampe(*args, **kw)
        except AttributeError:
            return bpy.data.lights.new("lampe", 'POINT')
    lecteur_fbx.blen_read_light = lampe_sure

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=SOURCE)
    for nom in ("Plane", "Hemi"):
        o = bpy.data.objects.get(nom)
        if o:
            bpy.data.objects.remove(o, do_unlink=True)
    return bpy.data.objects["Dragon Idle"], bpy.data.objects["Dragon"]


# --- Outils de pose ----------------------------------------------------------
#
# Chaque os tourne dans son propre repere (sa "rotation locale"), pas dans
# celui de la scene. Pour dire "tourne autour de l'axe avant du dragon", on
# convertit cet axe dans le repere de l'os, comme on convertirait des
# coordonnees de page en coordonnees relatives a un element (offsetX).

def repere(arm, pb):
    return arm.matrix_world.to_3x3() @ pb.bone.matrix_local.to_3x3()


def tourne(arm, pb, axe, angle):
    return Quaternion((repere(arm, pb).inverted() @ axe).normalized(), angle)


def decale(arm, pb, deplacement):
    return repere(arm, pb).inverted() @ deplacement


def replier(arm, articulation, bout, angle):
    # Replie une patte vers l'arriere autour de l'articulation (hanche ou
    # epaule). Le pied est un os a part (rattache a la racine, pas a la
    # jambe) : on le deplace du meme mouvement, sinon il resterait au sol
    # et la patte s'etirerait.
    articulation.rotation_quaternion = tourne(arm, articulation, COTE, angle)
    pivot = arm.matrix_world @ articulation.bone.head_local
    pied = arm.matrix_world @ bout.bone.head_local
    arrivee = pivot + Matrix.Rotation(angle, 3, COTE) @ (pied - pivot)
    bout.location = decale(arm, bout, arrivee - pied)
    bout.rotation_quaternion = tourne(arm, bout, COTE, angle)


def douce(t):
    # De 0 a 1 en accelerant puis en ralentissant (comme "ease-in-out" en CSS).
    return 0.5 - 0.5 * math.cos(math.pi * t)


def queue(arm, os_, phase, haut, cote):
    # Queue un peu relevee, qui ondule (de haut en bas et de gauche a
    # droite, angles en degres) ; chaque morceau est en retard sur le
    # precedent : une vague.
    for k, nom in enumerate(("tail_1", "tail_2", "tail_3", "ik_ACT_tail_5")):
        pb = os_[nom]
        q = tourne(arm, pb, HAUT, math.radians(cote) * math.sin(phase - 0.8 * k))
        releve = math.radians(8) if k == 0 else 0.0
        pb.rotation_quaternion = tourne(arm, pb, COTE, releve + math.radians(haut) * math.sin(phase - 0.9 * k)) @ q


def pose_battement(arm, os_, p):
    # p = moment du cycle, de 0 a 1. Les ailes descendent vite (40 % du
    # cycle, de +50 a -30 degres) puis remontent lentement (60 %).
    if p < 0.4:
        t = p / 0.4
        aile = math.radians(50 - 80 * douce(t))
        repli = 0.0
        pli = math.radians(12) * math.sin(math.pi * t)      # bouts releves par l'air
        corps = 1.5 * math.sin(math.pi * t)                 # le coup porte le corps
    else:
        t = (p - 0.4) / 0.6
        aile = math.radians(-30 + 80 * douce(t))
        repli = math.sin(math.pi * t)                       # aile a moitie repliee
        pli = -math.radians(22) * math.sin(math.pi * t)     # bouts qui trainent
        corps = -0.9 * math.sin(math.pi * t)
    for s, signe in (("L", 1), ("R", -1)):
        racine = os_["w_C_%s.001" % s]
        racine.rotation_quaternion = tourne(arm, racine, AVANT, signe * aile)
        # Les 3 "doigts" de l'aile se rabattent vers l'arriere en remontant
        # (l'aile se replie a moitie), puis se rouvrent.
        for doigt in ("w1", "w4", "w7"):
            pb = os_["%s_%s" % (doigt, s)]
            pb.rotation_quaternion = tourne(arm, pb, HAUT, signe * math.radians(25) * repli)
        for doigt in ("w2", "w5", "w8"):
            pb = os_["%s_%s" % (doigt, s)]
            pb.rotation_quaternion = tourne(arm, pb, AVANT, signe * pli)
    os_["__0"].location = decale(arm, os_["__0"], HAUT * corps)
    # Tete stable : quand le corps monte, le cou s'abaisse un peu.
    cou = os_["ACT_neck_4"]
    cou.rotation_quaternion = tourne(arm, cou, COTE, math.radians(3) * corps / 1.5)
    queue(arm, os_, math.tau * p, haut=4, cote=3)


def pose_plane(arm, os_, p):
    # Ailes ouvertes, relevees de 6 degres (en V), avec de petits
    # mouvements : remous de l'air, bouts d'ailes qui fremissent.
    phase = math.tau * p
    aile = math.radians(6) + math.radians(1.5) * math.sin(phase)
    for s, signe in (("L", 1), ("R", -1)):
        racine = os_["w_C_%s.001" % s]
        racine.rotation_quaternion = tourne(arm, racine, AVANT, signe * aile)
        for k, doigt in enumerate(("w2", "w5", "w8")):
            pb = os_["%s_%s" % (doigt, s)]
            fremit = math.radians(3) * math.sin(2 * phase + 1.3 * k)
            pb.rotation_quaternion = tourne(arm, pb, AVANT, signe * fremit)
    os_["__0"].location = decale(arm, os_["__0"], HAUT * 0.4 * math.sin(phase))
    queue(arm, os_, phase, haut=2, cote=4)


def fabriquer(arm, nom, duree, pose):
    # Une animation de vol : pour chaque image (une sur deux), tous les os
    # repartent de la pose de repos (ailes ouvertes), pattes repliees, puis
    # "pose" place les ailes, le corps et la queue. Tous les os recoivent
    # une cle, pour que chaque animation remplace entierement les autres
    # quand le jeu passe de l'une a l'autre.
    act = bpy.data.actions.new(nom)
    arm.animation_data.action = act
    os_ = arm.pose.bones
    for f in range(0, duree + 1, 2):
        for pb in os_:
            pb.location = (0, 0, 0)
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.scale = (1, 1, 1)
        for s in ("L", "R"):
            replier(arm, os_["Oberschenkel_" + s], os_["back_food_" + s], math.radians(55))
            replier(arm, os_["upper_arm_" + s], os_["Hand_" + s], math.radians(65))
        pose(arm, os_, f / duree)
        for pb in os_:
            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("scale", frame=f)
    return act


def main():
    arm, corps = importer()
    idle = arm.animation_data.action
    vol = fabriquer(arm, "vol", DUREE_BATTEMENT, pose_battement)
    plane = fabriquer(arm, "plane", DUREE_PLANE, pose_plane)

    # Les 3 animations deviennent 3 "pistes" nommees : le .glb aura
    # "idle", "vol" et "plane".
    ad = arm.animation_data
    ad.action = None
    for nom, act in (("idle", idle), ("vol", vol), ("plane", plane)):
        piste = ad.nla_tracks.new()
        piste.name = nom
        piste.strips.new(nom, int(act.frame_range[0]), act)

    # Taille, sens et origine : on deplace l'objet squelette (le corps suit).
    arm.matrix_world = (Matrix.Translation((0, SELLE_Y * ECHELLE, 0))
                        @ Matrix.Rotation(math.pi, 4, 'Z') @ Matrix.Scale(ECHELLE, 4)
                        @ arm.matrix_world)

    # Un seul materiau, remplace dans Godot.
    mat = bpy.data.materials.new("dragon")
    for p in corps.data.polygons:
        p.material_index = 0
    corps.data.materials.clear()
    corps.data.materials.append(mat)

    for o in bpy.context.scene.objects:
        o.select_set(o in (arm, corps))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=SORTIE, export_format='GLB', use_selection=True, export_yup=True,
        export_apply=False, export_skins=True, export_animations=True,
        export_animation_mode='NLA_TRACKS', export_materials='EXPORT',
        export_image_format='NONE')
    tris = sum(len(p.vertices) - 2 for p in corps.data.polygons)
    print("DRAGON %d triangles, %d os, animations %s -> %s"
          % (tris, len(arm.data.bones), [t.name for t in ad.nla_tracks], SORTIE))


main()
