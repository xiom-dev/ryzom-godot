# Prepare le personnage du joueur : modeles/personnage.gltf (+ .bin) et ses
# textures dans modeles/personnage/.
#
# Pieces d'origine, toutes de Quaternius, licence CC0 (domaine public, voir
# modeles/SOURCES.md), copiees dans blender/perso_source/ :
#   tenue/    "Modular Character Outfits - Fantasy" : tenue de rodeur
#             (Male_Ranger) ;
#   base/     "Universal Base Characters" : homme de base (Superhero_Male) ;
#   cheveux/  meme pack : cheveux longs (Hair_Long), accroches a l'os de la
#             tete.
# Tous ont le meme squelette (65 os, memes noms) que les animations de la
# "Universal Animation Library" (modeles/animations_ual.glb) : Godot les
# applique au personnage, voir scripts/personnage.gd.
#
# La tenue gratuite n'a pas de tete. Ce script :
#   - decoupe celle de l'homme de base (tete + cou), avec ses yeux et ses
#     sourcils, et la pose sur l'os de la tete de la tenue ;
#   - ajoute les cheveux, pose de la meme facon ;
#   - range le tout sur un seul squelette, celui de la tenue ;
#   - retire la capuche (elle cacherait les cheveux ; CAPUCHE = True pour
#     la garder) ;
#   - peau claire : texture "Light" pour la tete ; les mains (texture de la
#     tenue, fournie seulement en peau foncee) sont eclaircies d'apres
#     l'ecart entre les deux peaux de l'homme de base ;
# Les textures sont des fichiers a part, avec leurs reglages d'import Godot
# ecrits a l'avance (compression + mipmaps), comme pour le dragon de glace ;
# Godot y reduit aussi celles de la tenue de 4096 a 2048 pixels (de pres on
# ne voit pas la difference, et la carte graphique en garde 4 fois moins).
#
# A lancer depuis un terminal (Blender sans fenetre, moins d'une minute) :
#   flatpak run --command=blender org.blender.Blender -b --factory-startup \
#       --python /home/ludo/jeu/ryzom/ryzom-godot/blender/personnage.py

import os

import bmesh
import bpy
import numpy as np

ICI = os.path.dirname(os.path.abspath(__file__))
SOURCES = os.path.join(ICI, "perso_source")
TENUE = os.path.join(SOURCES, "tenue", "Male_Ranger.gltf")
BASE = os.path.join(SOURCES, "base", "Superhero_Male_FullBody.gltf")
CHEVEUX = os.path.join(SOURCES, "cheveux", "Hair_Long.gltf")
PEAU_FONCEE = os.path.join(SOURCES, "base", "T_Superhero_Male_Dark.png")
PEAU_CLAIRE = os.path.join(SOURCES, "base", "T_Superhero_Male_Ligh.png")
GENERE = os.path.join(SOURCES, "genere")     # textures fabriquees ici
SORTIE = os.path.normpath(os.path.join(ICI, "..", "modeles", "personnage.gltf"))
TEXTURES = "personnage"      # dossier des textures, a cote du .gltf

CAPUCHE = False              # True : garder la capuche du rodeur
TAILLE_MAX = 2048            # cote maximal des textures dans le jeu, en pixels
# Un sommet du corps de base fait partie de la tete s'il suit les os de la
# tete et du cou a 50 % au moins (chaque sommet est "tire" par un ou
# plusieurs os, avec des poids dont la somme fait 1).
OS_TETE = ("Head", "neck_01")
SEUIL_TETE = 0.5


def importer(chemin):
    # Importe un fichier glTF ; rend son squelette et ses maillages.
    avant = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=chemin)
    nouveaux = [o for o in bpy.data.objects if o not in avant]
    squelette = [o for o in nouveaux if o.type == 'ARMATURE'][0]
    return squelette, [o for o in nouveaux if o.type == 'MESH']


def repos_tete(squelette):
    # Position et orientation de l'os de la tete au repos, dans la scene.
    return squelette.matrix_world @ squelette.data.bones["Head"].matrix_local


def garder_tete(o):
    # Efface tout le corps sauf la tete et le cou.
    groupes = {g.index for g in o.vertex_groups if g.name in OS_TETE}
    bm = bmesh.new()
    bm.from_mesh(o.data)
    poids = bm.verts.layers.deform.active
    jeter = [v for v in bm.verts
             if sum(w for g, w in v[poids].items() if g in groupes) < SEUIL_TETE]
    bmesh.ops.delete(bm, geom=jeter, context='VERTS')
    bm.to_mesh(o.data)
    bm.free()


def rattacher(o, squelette, deplacement):
    # Deplace une piece (tete, cheveux...) et la fait suivre le squelette de
    # la tenue : meme os, memes noms, donc les poids des sommets restent bons.
    monde = o.matrix_world.copy()
    o.parent = squelette
    o.matrix_world = deplacement @ monde
    for m in o.modifiers:
        if m.type == 'ARMATURE':
            m.object = squelette


def image_couleur(materiau):
    # L'image qui donne la couleur de base du materiau. Elle peut passer par
    # d'autres noeuds avant d'arriver (melange avec la couleur des sommets,
    # par exemple) : on remonte les fils depuis l'entree "Base Color", comme
    # on remonterait les parents d'un element HTML.
    arbre = materiau.node_tree
    bsdf = [n for n in arbre.nodes if n.type == 'BSDF_PRINCIPLED'][0]
    a_voir = [bsdf.inputs["Base Color"]]
    while a_voir:
        entree = a_voir.pop()
        for l in entree.links:
            if l.from_node.type == 'TEX_IMAGE':
                return l.from_node
            a_voir += list(l.from_node.inputs)
    raise RuntimeError("pas de texture de couleur dans %s : %s" % (
        materiau.name, [(l.from_node.type, l.to_socket.name) for l in arbre.links]))


def pixels(image):
    a = np.empty(image.size[0] * image.size[1] * 4, dtype=np.float32)
    image.pixels.foreach_get(a)
    return a.reshape(-1, 4)


def eclaircir(foncee, modele_fonce, modele_clair, nom):
    # Fabrique une version claire de la peau "foncee" (les mains de la
    # tenue). L'homme de base existe en peau foncee et claire, dessinees au
    # meme endroit de la texture : pour chaque niveau de rouge, de vert et
    # de bleu de sa peau foncee, on releve la valeur moyenne qu'a la peau
    # claire aux memes pixels. Ca donne une "courbe de niveaux" par couleur
    # (comme dans un logiciel de dessin), qu'on applique a la peau des
    # mains.
    f = np.clip((pixels(modele_fonce)[:, :3] * 255).astype(int), 0, 255)
    c = pixels(modele_clair)[:, :3]
    p = pixels(foncee)
    for k in range(3):
        somme = np.bincount(f[:, k], weights=c[:, k], minlength=256)
        nombre = np.bincount(f[:, k], minlength=256)
        connus = nombre > 0
        niveaux = np.arange(256)
        courbe = np.interp(niveaux, niveaux[connus], somme[connus] / nombre[connus])
        p[:, k] = courbe[np.clip((p[:, k] * 255).astype(int), 0, 255)]
    claire = bpy.data.images.new(nom, foncee.size[0], foncee.size[1])
    claire.pixels.foreach_set(p.ravel())
    claire.filepath_raw = os.path.join(GENERE, nom + ".png")
    claire.file_format = 'PNG'
    claire.save()
    return claire


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(GENERE, exist_ok=True)

    squelette, pieces = importer(TENUE)
    if not CAPUCHE:
        for o in [o for o in pieces if "Hood" in o.name]:
            pieces.remove(o)
            bpy.data.objects.remove(o, do_unlink=True)

    # Tete de l'homme de base. "deplacement" amene son os de la tete sur
    # celui de la tenue (les deux corps n'ont pas tout a fait les memes
    # proportions) ; la tete, les yeux et les sourcils suivent.
    base, morceaux = importer(BASE)
    deplacement = repos_tete(squelette) @ repos_tete(base).inverted()
    corps = max(morceaux, key=lambda o: len(o.data.vertices))
    garder_tete(corps)
    for o in morceaux:
        rattacher(o, squelette, deplacement)
    pieces += morceaux

    # Peau claire : la tete prend la texture "Light" de l'homme de base.
    noeud = image_couleur(corps.active_material)
    modele_fonce = noeud.image
    if os.path.basename(modele_fonce.filepath) != os.path.basename(PEAU_FONCEE):
        modele_fonce = bpy.data.images.load(PEAU_FONCEE)
    modele_clair = bpy.data.images.load(PEAU_CLAIRE)
    noeud.image = modele_clair

    # Cheveux, accroches a l'os de la tete.
    tif, meches = importer(CHEVEUX)
    for o in meches:
        rattacher(o, squelette, repos_tete(squelette) @ repos_tete(tif).inverted())
    pieces += meches

    # Mains (peau de la tenue) eclaircies.
    for o in pieces:
        for m in o.data.materials:
            if m and m.name.startswith("MI_Regular_Male"):
                n = image_couleur(m)
                if not n.image.name.startswith("T_Regular_Male_Light"):
                    n.image = eclaircir(n.image, modele_fonce, modele_clair,
                                        "T_Regular_Male_Light_BaseColor")

    # Les squelettes de la tete et des cheveux ne servent plus.
    for s in (base, tif):
        bpy.data.objects.remove(s, do_unlink=True)

    # Images branchees sur une "Normal Map" : cartes de relief (Godot les
    # compresse autrement).
    normales = set()
    for m in bpy.data.materials:
        if m.node_tree:
            for l in m.node_tree.links:
                if l.to_node.type == 'NORMAL_MAP' and l.from_node.type == 'TEX_IMAGE' and l.from_node.image:
                    normales.add(os.path.splitext(l.from_node.image.name)[0])

    squelette.name = "Armature"
    for o in bpy.context.scene.objects:
        o.select_set(o == squelette or o in pieces)
    bpy.context.view_layer.objects.active = squelette
    bpy.ops.export_scene.gltf(
        filepath=SORTIE, export_format='GLTF_SEPARATE', export_texture_dir=TEXTURES,
        use_selection=True, export_yup=True, export_apply=False, export_skins=True,
        export_animations=False, export_materials='EXPORT', export_image_format='AUTO')

    dossier = os.path.join(os.path.dirname(SORTIE), TEXTURES)
    for f in sorted(os.listdir(dossier)):
        if f.endswith(".import"):
            continue
        relief = 1 if os.path.splitext(f)[0] in normales else 0
        with open(os.path.join(dossier, f + ".import"), "w") as sortie:
            sortie.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n'
                         '[deps]\n\nsource_file="res://modeles/%s/%s"\n\n'
                         '[params]\n\ncompress/mode=2\ncompress/normal_map=%d\n'
                         'mipmaps/generate=true\nprocess/size_limit=%d\n'
                         % (TEXTURES, f, relief, TAILLE_MAX))
        print("TEXTURE %s%s" % (f, " (relief)" if relief else ""))
    t = deplacement.to_translation()
    haut = max((o.matrix_world @ v.co).z for o in pieces for v in o.data.vertices)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in pieces)
    print("PERSONNAGE %d pieces, %d triangles, tete deplacee de (%.3f, %.3f, %.3f), "
          "%.2f m de haut -> %s" % (len(pieces), tris, t.x, t.y, t.z, haut, SORTIE))


main()
