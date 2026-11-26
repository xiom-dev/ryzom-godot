# Prepare le dragon de glace pour le jeu : modeles/dragon_glace.gltf (+ .bin)
# et ses textures dans modeles/dragon_glace/.
#
# Modele d'origine : "icy dragon" par chengzijieczj (Sketchfab, 2020),
# licence Creative Commons Attribution 4.0 : on doit citer l'auteur (voir
# modeles/SOURCES.md). Fichier d'origine : blender/icy_source/icy_dragon.glb.
#
# Le modele n'a qu'une seule animation de 8,7 s qui enchaine : debout au
# sol (images 0 a 60), decollage, battements d'ailes (90 a 175),
# atterrissage. Ce script en tire 3 animations pour le jeu :
#   "idle"  : le debut (debout), ralenti 4 fois en aller-retour : il
#             respire doucement ;
#   "vol"   : une boucle de battement, coupee la ou la fin rejoint le
#             debut sans a-coup (cherche par le calcul) ;
#   "plane" : l'instant du battement ou les ailes sont le plus a
#             l'horizontale, etire tres lentement en aller-retour.
# Dans la prise d'origine, le dragon avance et monte en volant : on recale
# "vol" et "plane" pour que son bassin reste a la meme place qu'au sol
# (sous le cavalier).
#
# Il retire aussi 3 objets d'aide de 3ds Max perdus a 400 m du dragon,
# allege le corps (108 000 -> 35 000 triangles) et les cornes, met le
# dragon a la taille d'une monture (dos a 1,95 m du sol, comme le premier
# dragon, pour garder les reglages du cavalier), tete vers l'avant du jeu,
# selle au-dessus de l'origine. Les materiaux et textures d'origine sont
# gardes ; les textures sont des fichiers a part, avec leurs reglages
# d'import Godot ecrits a l'avance (compression + mipmaps), sinon Godot les
# importerait sans mipmaps hors de l'editeur (scintillement de loin).
#
# A lancer depuis un terminal (Blender sans fenetre, moins d'une minute) :
#   flatpak run --command=blender org.blender.Blender -b --factory-startup \
#       --python /home/ludo/jeu/ryzom/ryzom-godot/blender/dragon_glace.py

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

ICI = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(ICI, "icy_source", "icy_dragon.glb")
SORTIE = os.path.normpath(os.path.join(ICI, "..", "modeles", "dragon_glace.gltf"))
TEXTURES = "dragon_glace"      # dossier des textures, a cote du .gltf

DOS = 1.95                 # hauteur du dos (la selle) au-dessus du sol, en metres
TRIANGLES = {"Object_17": 35000, "Object_15": 7000}   # corps, cornes
AIDES = ("Object_9", "Object_11", "Object_13", "Icosphere")
IDLE_FIN = 20              # images 0 a 20 de la prise : debout, presque immobile
VOL_ZONE = (88, 176)       # ou chercher la boucle de battement
# Os reperes dans le squelette (noms generiques de 3ds Max) :
BASSIN, POITRINE = "Bone001_01", "Bone003_03"
BOUTS_AILES = ("Bone058_020", "Bone097_033")   # bout de chaque aile

scn = bpy.context.scene


def importer():
    global scn
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene        # la scene repart de zero : on la relit
    bpy.ops.import_scene.gltf(filepath=SOURCE)
    for nom in AIDES:
        o = bpy.data.objects.get(nom)
        if o:
            bpy.data.objects.remove(o, do_unlink=True)
    arm = bpy.data.objects["Object_4"]
    maillages = [o for o in bpy.data.objects if o.type == 'MESH']
    return arm, maillages


def alleger(o, cible):
    # Decimate : moins de triangles en gardant la silhouette, les UV et les
    # poids du squelette. Il doit passer avant le squelette dans la pile
    # des modificateurs, d'ou le deplacement en tete avant de l'appliquer.
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if tris <= cible:
        return
    m = o.modifiers.new("allege", 'DECIMATE')
    m.ratio = cible / tris
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o],
                                   selected_editable_objects=[o]):
        bpy.ops.object.modifier_move_to_index(modifier="allege", index=0)
        bpy.ops.object.modifier_apply(modifier="allege")


# --- Lecture de la prise d'origine ---------------------------------------------

def aller(arm, prise, t):
    # Place le squelette a l'instant t (en images, decimales permises).
    arm.animation_data.action = prise
    scn.frame_set(int(t), subframe=t - int(t))


def tetes(arm):
    # Position de chaque os par rapport au bassin : sert a comparer deux
    # poses sans tenir compte de l'endroit ou se trouve le dragon.
    b = arm.pose.bones[BASSIN].head
    return [pb.head - b for pb in arm.pose.bones]


def chercher_boucle(arm, prise, debut, fin, lmin=30, lmax=70):
    # Cherche 2 images dont les poses se ressemblent le plus : la boucle
    # ira de l'une a l'autre, et la fin rejoindra le debut sans a-coup.
    poses = {}
    for f in range(debut, fin + 1):
        aller(arm, prise, f)
        poses[f] = tetes(arm)
    meilleur = None
    for a in range(debut, fin + 1):
        for b in range(a + lmin, min(fin, a + lmax) + 1):
            e = sum((x - y).length for x, y in zip(poses[a], poses[b])) / len(poses[a])
            if meilleur is None or e < meilleur[0]:
                meilleur = (e, a, b)
    return meilleur


def chercher_plane(arm, prise, a, b):
    # Instant ou les 2 bouts d'ailes sont le plus a hauteur de la poitrine
    # (ailes a l'horizontale) et le plus ecartes.
    meilleur = None
    for f in range(a, b + 1):
        aller(arm, prise, f)
        p = arm.pose.bones[POITRINE].head
        g, d = (arm.pose.bones[n].head for n in BOUTS_AILES)
        note = abs(g.z - p.z) + abs(d.z - p.z) - 0.3 * (g - d).length
        if meilleur is None or note < meilleur[0]:
            meilleur = (note, f)
    return meilleur[1]


def selle_et_pente(arm):
    # Point du dos ou s'assoit le cavalier (entre poitrine et bassin) et
    # pente du dos (angle du bassin vers la poitrine ; tete vers -Y).
    p = arm.pose.bones[POITRINE].head
    b = arm.pose.bones[BASSIN].head
    v = p - b
    return b.lerp(p, 0.6), math.atan2(v.z, -v.y)


# --- Fabrication des animations -------------------------------------------------

def fabriquer(arm, prise, nom, instants, reference=None, derive=False):
    # Nouvelle animation : l'image i reprend la pose de la prise d'origine
    # a l'instant instants[i].
    # reference = (selle, pente) du dragon debout : tout le dragon est
    # alors pivote autour de sa selle pour retrouver la pente du dos
    # qu'il a debout, puis deplace pour que la selle revienne a sa place
    # (sous le cavalier). Les ailes, le cou et la queue gardent le geste
    # d'origine. derive=True retire l'avancee reguliere entre la premiere
    # et la derniere image (une boucle doit revenir a son point de depart).
    poses, selles, pentes = [], [], []
    for t in instants:
        aller(arm, prise, t)
        poses.append([pb.matrix_basis.copy() for pb in arm.pose.bones])
        sl, pt = selle_et_pente(arm)
        selles.append(sl)
        pentes.append(pt)
    n = len(poses)
    noms = [pb.name for pb in arm.pose.bones]
    racine = noms.index("_rootJoint")
    repos = arm.pose.bones[racine].bone.matrix_local
    correction = [Matrix() for i in range(n)]
    if reference is not None:
        selle_ref, pente_ref = reference
        centre = sum(selles, Vector()) / n
        tourne = Matrix.Rotation(sum(pentes) / n - pente_ref, 4, 'X')
        pivot = Matrix.Translation(centre) @ tourne @ Matrix.Translation(-centre)
        avance = tourne.to_3x3() @ (selles[-1] - selles[0]) if derive else Vector()
        for i in range(n):
            vise = selle_ref + avance * (i / max(1, n - 1) - 0.5)
            correction[i] = Matrix.Translation(selle_ref - centre - (vise - selle_ref)) @ pivot
            # (la selle moyenne va sur celle du dragon debout ; l'avance
            # est repartie de -1/2 a +1/2 et retiree)

    act = bpy.data.actions.new(nom)
    arm.animation_data.action = act
    for i, pose in enumerate(poses):
        for pb, m in zip(arm.pose.bones, pose):
            pb.matrix_basis = m
        # La racine n'a pas de parent : sa pose dans le repere du squelette
        # vaut repos @ matrix_basis ; on la corrige dans ce repere.
        rb = arm.pose.bones[racine]
        rb.matrix_basis = repos.inverted() @ correction[i] @ repos @ pose[racine]
        for pb in arm.pose.bones:
            pb.keyframe_insert("location", frame=i)
            pb.keyframe_insert("rotation_quaternion", frame=i)
            pb.keyframe_insert("scale", frame=i)
    return act, selles, pentes


def aller_retour(debut, fin, lenteur):
    # Instants pour un aller-retour de debut a fin, ralenti "lenteur" fois.
    n = int(round((fin - debut) * lenteur))
    aller_ = [debut + (fin - debut) * i / n for i in range(n + 1)]
    return aller_ + aller_[-2::-1]


def main():
    arm, maillages = importer()
    prise = arm.animation_data.action
    for o in maillages:
        if o.name in TRIANGLES:
            alleger(o, TRIANGLES[o.name])

    e, a, b = chercher_boucle(arm, prise, *VOL_ZONE)
    g = chercher_plane(arm, prise, a, b)
    print("BOUCLE de vol : images %d a %d (%.1f s, ecart %.1f) ; plane : image %d" % (a, b, (b - a) / 24, e, g))

    instants_idle = aller_retour(0, IDLE_FIN, 4)
    instants_vol = list(range(a, b + 1))
    instants_plane = aller_retour(g - 1, g + 1, 24)
    idle, selles, pentes = fabriquer(arm, prise, "idle", instants_idle)
    debout = (sum(selles, Vector()) / len(selles), sum(pentes) / len(pentes))
    vol = fabriquer(arm, prise, "vol", instants_vol, debout, derive=True)[0]
    plane = fabriquer(arm, prise, "plane", instants_plane, debout)[0]
    print("PENTE du dos debout %.0f degres" % math.degrees(debout[1]))

    # Mesures debout (premiere image de "idle") : pieds, dos, selle.
    arm.animation_data.action = idle
    scn.frame_set(0)
    dg = bpy.context.evaluated_depsgraph_get()
    corps = bpy.data.objects["Object_17"].evaluated_get(dg)
    me = corps.to_mesh()
    pts = [corps.matrix_world @ v.co for v in me.vertices]
    corps.to_mesh_clear()
    pieds = min(p.z for p in pts)
    selle = arm.matrix_world @ selle_et_pente(arm)[0]
    dos = max(p.z for p in pts if abs(p.x - selle.x) < 6 and abs(p.y - selle.y) < 6)
    echelle = DOS / (dos - pieds)
    longueur = (max(p.y for p in pts) - min(p.y for p in pts)) * echelle

    # Pistes nommees pour l'export ; la prise d'origine n'est pas exportee.
    ad = arm.animation_data
    ad.action = None
    for piste in list(ad.nla_tracks):     # piste de la prise, creee a l'import
        ad.nla_tracks.remove(piste)
    for nom, act in (("idle", idle), ("vol", vol), ("plane", plane)):
        piste = ad.nla_tracks.new()
        piste.name = nom
        piste.strips.new(nom, 0, act)

    # Taille, sens (tete vers -Y dans le fichier -> avant du jeu) et
    # origine (sous la selle, au niveau des pieds).
    arm.matrix_world = (Matrix.Rotation(math.pi, 4, 'Z') @ Matrix.Scale(echelle, 4)
                        @ Matrix.Translation((-selle.x, -selle.y, -pieds)) @ arm.matrix_world)

    for o in bpy.context.scene.objects:
        o.select_set(o == arm or o in maillages)
    bpy.context.view_layer.objects.active = arm
    # Images branchees sur une "Normal Map" : cartes de relief (Godot les
    # compresse autrement).
    normales = set()
    for m in bpy.data.materials:
        if m.node_tree:
            for l in m.node_tree.links:
                if l.to_node.type == 'NORMAL_MAP' and l.from_node.type == 'TEX_IMAGE' and l.from_node.image:
                    normales.add(l.from_node.image.name)
    bpy.ops.export_scene.gltf(
        filepath=SORTIE, export_format='GLTF_SEPARATE', export_texture_dir=TEXTURES,
        use_selection=True, export_yup=True,
        export_apply=False, export_skins=True, export_animations=True,
        export_animation_mode='NLA_TRACKS', export_materials='EXPORT',
        export_image_format='AUTO')
    # Degager le raccord gauche pour la jambe du cavalier, comme l'aile droite.
    sys.path.insert(0, os.path.normpath(os.path.join(ICI, '..', 'outils')))
    from corriger_attache_aile_dragon import corriger
    retouche = corriger(SORTIE, appliquer=True)
    print('ATTACHE GAUCHE : %d sommets retouches' % retouche['sommets'])
    dossier = os.path.join(os.path.dirname(SORTIE), TEXTURES)
    for f in sorted(os.listdir(dossier)):
        if f.endswith(".import"):
            continue
        relief = 1 if os.path.splitext(f)[0] in normales else 0
        with open(os.path.join(dossier, f + ".import"), "w") as sortie:
            sortie.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n'
                         '[deps]\n\nsource_file="res://modeles/%s/%s"\n\n'
                         '[params]\n\ncompress/mode=2\ncompress/normal_map=%d\n'
                         'mipmaps/generate=true\n' % (TEXTURES, f, relief))
        print("TEXTURE %s%s" % (f, " (relief)" if relief else ""))
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in maillages)
    print("DRAGON_GLACE %d triangles, echelle %.4f, longueur %.1f m, animations %s -> %s"
          % (tris, echelle, longueur, [t.name for t in ad.nla_tracks], SORTIE))


main()
