# Fabrique les modeles 3D de la demo et les range dans modeles/ (format .glb,
# que Godot importe tout seul) :
#   - 4 arbres : 2 especes ("parasol" et "etage"), 2 variantes de chacune ;
#   - 2 buissons et 3 rochers ;
#   - 1 hutte : plancher, mur, toit de chaume, porte ;
#   - 1 moulin (tour, porte, fenetres, cabine) et ses ailes a part (le jeu
#     les fait tourner).
# Les pilotis et pontons restent fabriques par Godot (village.gd), car leur
# longueur depend du fond du lagon a chaque endroit.
#
# Rien n'est modele a la main : tout est decrit par des nombres, comme une
# page HTML generee par un script plutot qu'ecrite balise par balise. Changer
# une graine = une autre variante ; relancer le script = memes modeles.
#
# A lancer depuis un terminal (Blender sans fenetre, quelques secondes) :
#   flatpak run --command=blender org.blender.Blender -b --factory-startup \
#       --python /home/ludo/jeu/ryzom/ryzom-godot/blender/fabrique.py
#
# Les materiaux portent les noms des fichiers de materiaux/ (ecorce,
# feuillage, planches...) : Godot remplace chacun par le sien au chargement.
# Les couleurs de sommets (attribut "Color") assombrissent le bas des
# feuillages et le pied des troncs : une "ombre peinte" qui donne du volume,
# multipliee par la couleur du materiau.

import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

DOSSIER = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "modeles"))


# --- Outils generaux ---------------------------------------------------------

def vider():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    for m in list(bpy.data.metaballs):
        bpy.data.metaballs.remove(m)


def materiau(nom, couleur):
    # La couleur ne sert que pour voir le modele dans Blender : dans le jeu,
    # le materiau du meme nom (materiaux/<nom>.tres) prend sa place.
    m = bpy.data.materials.get(nom)
    if m is None:
        m = bpy.data.materials.new(nom)
        m.diffuse_color = couleur
    return m


def objet(nom, maillage):
    o = bpy.data.objects.new(nom, maillage)
    bpy.context.scene.collection.objects.link(o)
    return o


def figer(o):
    # Applique les modificateurs (peau, lissage, allegement...) : on
    # recupere le maillage tel qu'il est affiche, comme un "copier le rendu".
    bpy.context.view_layer.update()
    evalue = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    m = bpy.data.meshes.new_from_object(evalue)
    nom = o.name
    bpy.data.objects.remove(o, do_unlink=True)
    return objet(nom, m)


def lisser(maillage):
    # Ombrage lisse : la lumiere glisse sur les faces sans montrer les
    # aretes (comme un degrade CSS au lieu d'aplats).
    maillage.shade_smooth()


def bosseler(maillage, force, frequence, decalage=0.0):
    # Pousse chaque sommet le long de sa normale selon un bruit doux :
    # les surfaces trop parfaites deviennent irregulieres, "faites main".
    for v in maillage.vertices:
        b = noise.noise(v.co * frequence + Vector((decalage, 0.0, 0.0)))
        v.co += v.normal * b * force


def allege(o, faces_max):
    # Reduit le nombre de triangles (modificateur Decimate) en gardant la
    # silhouette : moins de travail pour la carte graphique.
    nb = len(o.data.polygons)
    if nb <= faces_max:
        return o
    d = o.modifiers.new("allege", 'DECIMATE')
    d.ratio = faces_max / nb
    return figer(o)


def assembler(nom, morceaux):
    # Reunit plusieurs maillages en un seul objet a plusieurs materiaux
    # (une "surface" par materiau cote Godot). morceaux = [(objet, materiau)].
    mats = []
    bm = bmesh.new()
    for o, mat in morceaux:
        if mat not in mats:
            mats.append(mat)
        k = mats.index(mat)
        for p in o.data.polygons:
            p.material_index = k
        bm.from_mesh(o.data)
        bpy.data.objects.remove(o, do_unlink=True)
    m = bpy.data.meshes.new(nom)
    bm.to_mesh(m)
    bm.free()
    for mat in mats:
        m.materials.append(mat)
    return objet(nom, m)


def peindre(o, teinte):
    # Couleur de chaque sommet : teinte(nom_materiau, position, normale)
    # rend un gris entre 0 (noir) et 1 (blanc, couleur du materiau intacte).
    m = o.data
    attr = m.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
    noms = [mat.name for mat in m.materials]
    deja = set()
    for p in m.polygons:
        for i in p.vertices:
            if i in deja:
                continue
            deja.add(i)
            v = m.vertices[i]
            g = teinte(noms[p.material_index], v.co, v.normal)
            attr.data[i].color = (g, g, g, 1.0)


def exporter(o, fichier):
    for x in bpy.context.scene.objects:
        x.select_set(x == o)
    bpy.context.view_layer.objects.active = o
    chemin = os.path.join(DOSSIER, fichier)
    bpy.ops.export_scene.gltf(
        filepath=chemin, export_format='GLB', use_selection=True,
        export_apply=True, export_yup=True, export_materials='EXPORT',
        export_vertex_color='NAME', export_vertex_color_name="Color")
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    dims = o.dimensions
    print("MODELE %-22s %6d triangles  %.1f x %.1f x %.1f m" % (fichier, tris, dims.x, dims.y, dims.z))


def lisse01(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


# --- Arbres ------------------------------------------------------------------
#
# Le bois est un "squelette" de points relies par des aretes (tronc,
# branches, racines), chaque point avec son rayon. Le modificateur Skin
# l'habille d'une ecorce continue, branches soudees au tronc, puis le
# lissage arrondit le tout : comme un fil de fer recouvert de pate.
#
# Le feuillage est fait de "metaballs" : des boules qui fusionnent quand
# elles se touchent, comme des gouttes d'eau. Une grappe par bout de branche,
# et l'ensemble donne une seule masse bosselee.

class Squelette:
    def __init__(self):
        self.points = []
        self.rayons = []
        self.aretes = []

    def point(self, p, r):
        self.points.append(Vector(p))
        self.rayons.append(r)
        return len(self.points) - 1

    def chaine(self, depart, chemin, rayons):
        # Ajoute une suite de points relies a partir du point "depart".
        precedent = depart
        for p, r in zip(chemin, rayons):
            i = self.point(p, r)
            self.aretes.append((precedent, i))
            precedent = i
        return precedent

    def objet(self, nom):
        m = bpy.data.meshes.new(nom)
        m.from_pydata([tuple(p) for p in self.points], self.aretes, [])
        o = objet(nom, m)
        peau = o.modifiers.new("peau", 'SKIN')
        peau.use_smooth_shade = True
        peau.branch_smoothing = 0.6
        for i, r in enumerate(self.rayons):
            m.skin_vertices[0].data[i].radius = (r, r)
        m.skin_vertices[0].data[0].use_root = True
        lisse = o.modifiers.new("lisse", 'SUBSURF')
        lisse.levels = 1
        lisse.render_levels = 1
        # Allegement : on fusionne les faces presque alignees le long des
        # troncons (les tubes gardent leur rondeur ; une simple reduction
        # du nombre de faces aplatissait les fines branches en ailerons).
        plat = o.modifiers.new("allege", 'DECIMATE')
        plat.decimate_type = 'DISSOLVE'
        plat.angle_limit = math.radians(6)
        return figer(o)


def courbe(a, b, montee, n):
    # n points de a vers b, avec une bosse vers le haut au milieu (branche
    # qui monte puis s'etale).
    pts = []
    for k in range(1, n + 1):
        t = k / n
        p = a.lerp(b, t)
        p.z += montee * math.sin(t * math.pi * 0.75)
        pts.append(p)
    return pts


def racines(sq, base, alea, nb=5):
    # Racines qui s'etalent au pied du tronc et s'enfoncent dans le sol :
    # l'arbre "tient" au terrain au lieu d'y etre pose.
    for k in range(nb):
        a = (k + alea.uniform(-0.25, 0.25)) * math.tau / nb
        d = Vector((math.cos(a), math.sin(a), 0.0))
        l = alea.uniform(0.8, 1.2)
        sq.chaine(base, [d * l * 0.5 + Vector((0, 0, 0.1)), d * l + Vector((0, 0, -0.25))],
                  [0.17, 0.07])


def feuillage(nom, grappes, graine, finesse=0.18, bosses=((0.35, 0.8), (0.12, 2.6)),
              faces_max=1400):
    # grappes = [(centre, rayon, (etirement x, y, z))] ; finesse = taille
    # des mailles (plus petit = plus de detail) ; bosses = (force, frequence)
    # des grosses puis des petites bosses.
    mb = bpy.data.metaballs.new(nom)
    mb.resolution = finesse
    mb.render_resolution = finesse
    mb.threshold = 0.6
    for centre, rayon, etire in grappes:
        e = mb.elements.new(type='ELLIPSOID')
        e.co = centre
        e.radius = rayon
        e.size_x, e.size_y, e.size_z = etire
        e.stiffness = 2.0
    o = objet(nom, mb)
    o = figer(o)
    # Grosses bosses puis petites : contour irregulier de touffes.
    for k, (force, frequence) in enumerate(bosses):
        bosseler(o.data, force, frequence, graine + 10.0 * k)
        o.data.update()
    o = allege(o, faces_max)
    lisser(o.data)
    return o


def teinte_arbre(bas, haut):
    # Feuillage : sombre dessous et a l'interieur, clair au soleil, avec des
    # taches. Tronc : plus sombre au pied (herbe, humidite, ombre).
    def teinte(nom, p, n):
        if nom == "feuillage":
            h = lisse01(bas, haut, p.z)
            dehors = min(1.0, Vector((p.x, p.y)).length / 3.5)
            g = 0.38 + 0.5 * h ** 0.8 + 0.12 * dehors * h
            g *= 0.92 + 0.16 * noise.noise(p * 0.9)
            return max(0.25, min(1.0, g))
        return 0.55 + 0.45 * lisse01(-0.2, 1.4, p.z)
    return teinte


def arbre_parasol(graine):
    # Tronc courbe, qui se divise en 4 ou 5 branches etalees portant une
    # large ombrelle de feuillage.
    alea = random.Random(graine)
    sq = Squelette()
    base = sq.point((0, 0, 0.15), 0.42)
    racines(sq, base, alea)
    hauteur = alea.uniform(5.3, 6.0)
    penche = Vector((alea.uniform(-1, 1), alea.uniform(-1, 1), 0)).normalized() * alea.uniform(0.35, 0.6)
    chemin, rayons = [], []
    for k in range(1, 7):
        t = k / 6
        p = penche * t * t + Vector((0, 0, 0.15 + hauteur * t))
        p.x += 0.08 * noise.noise(Vector((t * 3, graine, 0)))
        chemin.append(p)
        rayons.append(0.42 - 0.18 * t)
    fourche = sq.chaine(base, chemin, rayons)
    haut = sq.points[fourche]
    # Les branches partent de 2 hauteurs (le dernier point du tronc et
    # celui d'en dessous) : trop de branches soudees au meme point donnent
    # une jointure aplatie, en ailerons.
    departs = [fourche, fourche - 1]

    # Le feuillage est pose au-dessus de la fourche : on voit la ramure
    # par en dessous, comme sous une ombrelle.
    grappes = [(haut + Vector((0, 0, 1.6)), 1.5, (1.6, 1.6, 0.75))]
    nb = alea.choice((4, 5))
    for k in range(nb):
        a = (k + alea.uniform(-0.2, 0.2)) * math.tau / nb
        d = Vector((math.cos(a), math.sin(a), 0.0))
        l = alea.uniform(2.2, 3.0)
        depart = departs[k % 2]
        pied = sq.points[depart]
        bout = pied + d * l + Vector((0, 0, alea.uniform(1.1, 1.6) + (haut.z - pied.z)))
        pts = courbe(pied, bout, 0.5, 3)
        sq.chaine(depart, pts, [0.15, 0.1, 0.06])
        grappes.append((bout + Vector((0, 0, 0.4)), 1.35, (1.5, 1.5, 0.7)))
        grappes.append((pts[1] + Vector((0, 0, 0.6)), 1.0, (1.3, 1.3, 0.7)))

    bois = sq.objet("bois")
    feuilles = feuillage("feuilles", grappes, graine)
    o = assembler("arbre", [(bois, materiau("ecorce", (0.35, 0.25, 0.18, 1))),
                            (feuilles, materiau("feuillage", (0.25, 0.5, 0.3, 1)))])
    peindre(o, teinte_arbre(haut.z, haut.z + 2.7))
    return o


def arbre_etage(graine):
    # Tronc presque droit et elance, avec 3 etages de branches courtes
    # terminees par des plateaux de feuillage plats, de plus en plus petits
    # vers le haut : une silhouette en pagode.
    alea = random.Random(graine)
    sq = Squelette()
    base = sq.point((0, 0, 0.15), 0.36)
    racines(sq, base, alea, 4)
    hauteur = alea.uniform(7.8, 8.6)
    etages = [(0.45, 2.1, 4), (0.68, 1.6, 3), (0.88, 1.1, 3)]
    precedent = base
    grappes = []
    t_avant = 0.0
    for t_etage, portee, nb in etages:
        # Tronc jusqu'a l'etage (2 points), puis les branches de l'etage.
        pts, rs = [], []
        for k in (1, 2):
            t = t_avant + (t_etage - t_avant) * k / 2
            p = Vector((0.12 * noise.noise(Vector((t * 4, graine, 1))),
                        0.12 * noise.noise(Vector((t * 4, graine, 2))), 0.15 + hauteur * t))
            pts.append(p)
            rs.append(0.36 - 0.2 * t)
        noeud = sq.chaine(precedent, pts, rs)
        centre = sq.points[noeud]
        decale = alea.uniform(0, math.tau)
        for k in range(nb):
            a = decale + (k + alea.uniform(-0.15, 0.15)) * math.tau / nb
            d = Vector((math.cos(a), math.sin(a), 0.0))
            bout = centre + d * portee * alea.uniform(0.85, 1.1) + Vector((0, 0, 0.5))
            sq.chaine(noeud, courbe(centre, bout, 0.25, 2), [0.1, 0.05])
            grappes.append((bout + Vector((0, 0, 0.2)), 0.9 + 0.25 * portee, (1.45, 1.45, 0.5)))
        grappes.append((centre + Vector((0, 0, 0.45)), 0.75 + 0.3 * portee, (1.3, 1.3, 0.55)))
        precedent = noeud
        t_avant = t_etage
    # Pointe au-dessus du dernier etage.
    sommet = sq.chaine(precedent, [sq.points[precedent] + Vector((0, 0, 1.0))], [0.08])
    grappes.append((sq.points[sommet] + Vector((0, 0, 0.2)), 0.8, (1.0, 1.0, 0.9)))

    bois = sq.objet("bois")
    feuilles = feuillage("feuilles", grappes, graine)
    o = assembler("arbre", [(bois, materiau("ecorce", (0.35, 0.25, 0.18, 1))),
                            (feuilles, materiau("feuillage", (0.4, 0.55, 0.25, 1)))])
    # Ombre peinte par etage : chaque plateau est sombre dessous.
    def teinte(nom, p, n):
        if nom == "feuillage":
            g = 0.45 + 0.55 * lisse01(-0.6, 0.6, n.z)
            g *= 0.8 + 0.2 * lisse01(2.0, hauteur, p.z)
            g *= 0.92 + 0.16 * noise.noise(p * 0.9)
            return max(0.25, min(1.0, g))
        return 0.55 + 0.45 * lisse01(-0.2, 1.4, p.z)
    peindre(o, teinte)
    return o


# --- Hutte -------------------------------------------------------------------
#
# Reperes : le centre du dessus du plancher est a l'origine, la porte
# regarde vers +Y dans Blender (devient -Z dans Godot, le "devant" que vise
# Basis.looking_at). Memes mesures que l'ancienne hutte de formes simples,
# pour garder ses collisions : plancher 3,5 m de rayon et 30 cm
# d'epaisseur, mur de 2,6 m de rayon.

R_PLANCHER = 3.5
R_MUR = 2.6


def bm_objet(nom, bm, lisse_oui):
    for f in bm.faces:
        f.smooth = lisse_oui
    m = bpy.data.meshes.new(nom)
    bm.to_mesh(m)
    bm.free()
    return objet(nom, m)


def tour(bm, profil, segments, bruit_r=0.0, graine=0.0, envers=False):
    # Surface de revolution (comme un vase au tour de potier) : profil =
    # liste de (rayon, hauteur) de bas en haut. bruit_r deforme le rayon
    # pour un aspect fait main. Les faces regardent vers l'exterieur ;
    # envers=True les retourne (dessous d'un toit, vu d'en bas).
    anneaux = []
    for r, z in profil:
        anneau = []
        for s in range(segments):
            a = s * math.tau / segments
            d = Vector((math.cos(a), math.sin(a), 0.0))
            rr = r
            if bruit_r:
                rr += bruit_r * noise.noise(Vector((d.x * 1.7, d.y * 1.7, z * 0.9 + graine)))
            anneau.append(bm.verts.new(d * rr + Vector((0, 0, z))))
        anneaux.append(anneau)
    for bas, haut in zip(anneaux, anneaux[1:]):
        bande(bm, bas, haut, envers)
    return anneaux


def bande(bm, bas, haut, envers=False):
    # Relie deux anneaux de meme taille par une bande de faces.
    n = len(bas)
    for s in range(n):
        t = (s + 1) % n
        face = (bas[s], bas[t], haut[t], haut[s])
        bm.faces.new(face[::-1] if envers else face)


def rondin(bm, a, b, r, cotes=8):
    # Cylindre d'un point a a un point b.
    axe = b - a
    rot = axe.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    m = Matrix.Translation((a + b) / 2) @ rot
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=cotes,
                          radius1=r, radius2=r * 0.92, depth=axe.length, matrix=m)


def planche(bm, centre, taille, rot_z=0.0, inclinaison=0.0):
    m = (Matrix.Translation(centre) @ Matrix.Rotation(rot_z, 4, 'Z')
         @ Matrix.Rotation(inclinaison, 4, 'Y') @ Matrix.Diagonal((*taille, 1.0)))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)


def hutte():
    alea = random.Random(7)
    morceaux = []

    # Plancher : lames paralleles coupees en rond, chacune un peu de
    # travers ; dessous, une ceinture de rondins sur les pilotis.
    bm = bmesh.new()
    largeur, jeu = 0.32, 0.03
    x = -R_PLANCHER + largeur / 2
    while x < R_PLANCHER:
        bord = abs(x) + largeur / 2
        if bord < R_PLANCHER:
            demi = math.sqrt(R_PLANCHER ** 2 - bord ** 2) + 0.12
            l = 2 * demi + alea.uniform(-0.15, 0.1)
            planche(bm, Vector((x, alea.uniform(-0.06, 0.06), -0.06 + alea.uniform(-0.015, 0.01))),
                    (largeur - jeu, l, 0.12), alea.uniform(-0.012, 0.012), alea.uniform(-0.02, 0.02))
        x += largeur
    morceaux.append((bm_objet("plancher", bm, False), materiau("planches", (0.45, 0.33, 0.22, 1))))

    bm = bmesh.new()
    # Ceinture : 12 rondins en polygone sous le bord des lames.
    n = 12
    for k in range(n):
        a1, a2 = k * math.tau / n, (k + 1) * math.tau / n
        p1 = Vector((math.cos(a1), math.sin(a1), 0)) * 3.05 + Vector((0, 0, -0.21))
        p2 = Vector((math.cos(a2), math.sin(a2), 0)) * 3.05 + Vector((0, 0, -0.21))
        rondin(bm, p1 + (p1 - p2) * 0.06, p2 + (p2 - p1) * 0.06, 0.1)
    # Poutres sous les lames.
    for y in (-1.6, 0.0, 1.6):
        demi = math.sqrt(3.05 ** 2 - y ** 2)
        rondin(bm, Vector((-demi, y, -0.2)), Vector((demi, y, -0.2)), 0.09)
    # Poteaux du mur, a moitie pris dans le torchis (pas devant la porte).
    for k in range(8):
        a = math.pi / 2 + (k + 0.5) * math.tau / 8
        if abs(math.remainder(a - math.pi / 2, math.tau)) < 0.5:
            continue
        d = Vector((math.cos(a), math.sin(a), 0))
        rondin(bm, d * (R_MUR + 0.02), d * (R_MUR - 0.06) + Vector((0, 0, 3.3)), 0.1)
    # Encadrement de la porte : 2 montants et un linteau.
    yp = R_MUR + 0.06
    rondin(bm, Vector((-0.62, yp, -0.02)), Vector((-0.62, yp - 0.03, 2.08)), 0.09)
    rondin(bm, Vector((0.62, yp, -0.02)), Vector((0.62, yp - 0.03, 2.08)), 0.09)
    rondin(bm, Vector((-0.85, yp - 0.03, 2.05)), Vector((0.85, yp - 0.03, 2.1)), 0.1)
    morceaux.append((bm_objet("rondins", bm, True), materiau("ecorce", (0.35, 0.25, 0.18, 1))))

    # Mur de torchis : un peu bombe, plus etroit en haut, irregulier.
    # Il monte jusque dans le toit (3,3 m) pour qu'aucun jour n'apparaisse.
    bm = bmesh.new()
    profil = []
    for k in range(9):
        z = -0.05 + 3.35 * k / 8
        r = R_MUR + 0.06 * math.sin(math.pi * z / 3.3) - 0.08 * z / 3.3
        profil.append((r, z))
    tour(bm, profil, 40, bruit_r=0.04, graine=3.0)
    morceaux.append((bm_objet("mur", bm, True), materiau("torchis", (0.8, 0.7, 0.55, 1))))

    # Porte : 4 lames verticales et 2 traverses, posees contre le mur.
    bm = bmesh.new()
    for k in range(4):
        planche(bm, Vector((-0.39 + k * 0.26, R_MUR + 0.04, 0.95)),
                (0.26, 0.07, 1.9 + alea.uniform(-0.04, 0.02)))
    for z in (0.45, 1.5):
        planche(bm, Vector((0, R_MUR + 0.09, z)), (1.0, 0.05, 0.14), 0.0, alea.uniform(-0.03, 0.03))
    morceaux.append((bm_objet("porte", bm, False), materiau("porte", (0.3, 0.22, 0.15, 1))))

    # Toit de chaume : un grand cone legerement bombe, epais de 30 cm, au
    # bord inferieur effiloche ; 2 rangs de chaume poses par-dessus, en
    # gradins, marquent les couches de bottes ; au sommet, une botte liee
    # qui bouche la pointe.
    bm = bmesh.new()
    segs = 48
    bas, sommet, debord = 2.3, 5.8, R_PLANCHER

    def toit_z(r):
        t = 1.0 - r / debord
        return bas + (sommet - bas) * t ** 0.8

    def couche(r_bas, hausse, epaisseur, graine, dessous=False):
        # Rang de chaume du rayon r_bas jusque sous la botte du sommet,
        # "hausse" au-dessus du cone de base. La tranche du bord descend de
        # "epaisseur" ; ses points sont abaisses au hasard (bord effiloche).
        profil = []
        for k in range(7):
            r = r_bas + (0.2 - r_bas) * k / 6
            profil.append((r, toit_z(r) + hausse))
        dessus = tour(bm, profil, segs)
        bord = [bm.verts.new(v.co - Vector((0, 0, epaisseur))) for v in dessus[0]]
        bande(bm, bord, dessus[0])
        for v, w in zip(dessus[0], bord):
            chute = 0.06 + 0.1 * noise.noise(Vector((v.co.x * 2.3, v.co.y * 2.3, graine)))
            v.co.z -= chute
            w.co.z -= chute
        if dessous:
            # Dessous du rang : son premier anneau est colle au bas de la
            # tranche (les points confondus seront soudes ensuite).
            sous = tour(bm, [(r - 0.05, z - epaisseur) for r, z in profil], segs, envers=True)
            for a, b in zip(bord, sous[0]):
                b.co = a.co.copy()

    couche(debord, 0.0, 0.3, 1.0, dessous=True)
    couche(debord * 0.68, 0.12, 0.2, 2.0)
    couche(debord * 0.38, 0.22, 0.18, 3.0)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    # Botte du sommet.
    rondin(bm, Vector((0, 0, sommet - 0.3)), Vector((0, 0, sommet + 0.35)), 0.28, 12)
    morceaux.append((bm_objet("toit", bm, True), materiau("chaume", (0.7, 0.6, 0.35, 1))))
    # Lien autour de la botte.
    bm = bmesh.new()
    rondin(bm, Vector((0, 0, sommet + 0.05)), Vector((0, 0, sommet + 0.16)), 0.3, 12)
    morceaux.append((bm_objet("lien", bm, True), materiau("ecorce", (0.35, 0.25, 0.18, 1))))

    o = assembler("hutte", morceaux)

    def teinte(nom, p, n):
        g = 0.9 + 0.12 * noise.noise(p * 1.3)
        if nom == "torchis":
            # Plus sombre sous l'avancee du toit et au pied.
            g *= 1.0 - 0.35 * lisse01(1.6, 3.0, p.z) - 0.15 * (1.0 - lisse01(0.0, 0.4, p.z))
        elif nom == "chaume" and n.z < -0.2:
            g *= 0.55                    # dessous du toit
        return max(0.2, min(1.0, g))
    peindre(o, teinte)
    return o


# --- Buissons ------------------------------------------------------------------

def buisson(graine):
    # Une touffe basse : 5 a 7 boules de feuillage fondues ensemble, plus
    # finement bosselees que les arbres (on les voit de plus pres).
    alea = random.Random(graine)
    grappes = [(Vector((0, 0, 0.5)), 0.7, (1.3, 1.3, 1.0))]
    for k in range(alea.randint(5, 7)):
        a = alea.uniform(0, math.tau)
        d = alea.uniform(0.3, 0.8)
        centre = Vector((math.cos(a) * d, math.sin(a) * d, alea.uniform(0.3, 0.55)))
        grappes.append((centre, alea.uniform(0.45, 0.62), (1.2, 1.2, 0.9)))
    # Meme encombrement que les anciens buissons (~2,2 m de large).
    grappes = [(c * 1.3, r * 1.3, e) for c, r, e in grappes]
    feuilles = feuillage("feuilles", grappes, graine, finesse=0.1,
                         bosses=((0.12, 1.8), (0.05, 4.5)), faces_max=450)
    o = assembler("buisson", [(feuilles, materiau("feuillage", (0.3, 0.5, 0.25, 1)))])

    def teinte(nom, p, n):
        g = 0.4 + 0.6 * lisse01(-0.1, 1.0, p.z) ** 0.8
        g *= 0.9 + 0.2 * noise.noise(p * 1.5)
        return max(0.25, min(1.0, g))
    peindre(o, teinte)
    return o


# --- Rochers -------------------------------------------------------------------

def rocher(graine):
    # Une boule cabossee par du bruit, puis "cassee" : quelques plans
    # tires au hasard l'aplatissent par endroits, comme des eclats de
    # roche. Les aretes vives entre ces faces planes font la difference
    # avec un simple galet.
    alea = random.Random(graine)
    decale = Vector((graine * 1.7, graine * 0.3, graine * 2.1))
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    for v in bm.verts:
        d = v.co.normalized()
        b = (noise.noise(d * 1.1 + decale) + 0.5 * noise.noise(d * 2.3 + decale)
             + 0.25 * noise.noise(d * 4.7 + decale))
        v.co = d * (1.0 + 0.28 * b)
    for k in range(alea.randint(6, 9)):
        # Plan de cassure : direction surtout horizontale ou vers le haut
        # (le dessous est enterre, inutile d'y tailler).
        n = Vector((alea.uniform(-1, 1), alea.uniform(-1, 1), alea.uniform(-0.3, 1))).normalized()
        distance = alea.uniform(0.62, 0.88)
        for v in bm.verts:
            exces = v.co.dot(n) - distance
            if exces > 0:
                v.co -= n * exces
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * 0.025 * noise.noise(v.co * 6.0 + decale)
        v.co.z *= 0.7
    o = bm_objet("rocher", bm, True)
    o = allege(o, 700)
    o.data.shade_smooth()
    # Aretes vives au-dela de 35 degres ; le reste reste arrondi.
    o.data.set_sharp_from_angle(angle=math.radians(35))
    o = assembler("rocher", [(o, materiau("rocher", (0.4, 0.4, 0.38, 1)))])

    def teinte(nom, p, n):
        # Plus sombre vers le bas (terre, ombre, humidite).
        g = 0.55 + 0.45 * lisse01(-0.5, 0.45, p.z)
        g *= 0.9 + 0.15 * noise.noise(p * 2.0 + decale)
        return max(0.3, min(1.0, g))
    peindre(o, teinte)
    return o


# --- Moulin --------------------------------------------------------------------
#
# Reperes : pied de la tour a l'origine ; l'avant (cote lagon, la ou sont
# les ailes) vers +Y dans Blender, qui devient -Z dans Godot. Memes mesures
# que l'ancien moulin : tour de 12 m, axe des ailes a 12,2 m de haut et
# 1,1 m devant l'axe de la tour.

def prisme(bm, points, epaisseur):
    # Plaque a la forme du polygone "points", epaisse du vecteur donne
    # (pignons triangulaires).
    a = [bm.verts.new(p) for p in points]
    b = [bm.verts.new(p + epaisseur) for p in points]
    faces = [bm.faces.new(a), bm.faces.new(b[::-1])]
    n = len(points)
    for i in range(n):
        j = (i + 1) % n
        faces.append(bm.faces.new((a[i], a[j], b[j], b[i])))
    bmesh.ops.recalc_face_normals(bm, faces=faces)


def moulin():
    alea = random.Random(5)
    morceaux = []

    def rayon_tour(z):
        # Tour en cone : 0,8 m de rayon en bas, 0,48 m en haut.
        return 0.8 - 0.32 * (z - 0.5) / 10.8

    # Tour de pierre : socle plus large (il s'enfonce de 60 cm, pour ne
    # pas flotter sur une pente), fut conique, corniche en haut, et un
    # disque qui ferme le dessus.
    bm = bmesh.new()
    profil = [(1.0, -0.6), (1.02, 0.35), (0.98, 0.45), (0.8, 0.5)]
    for k in range(1, 9):
        z = 0.5 + 10.8 * k / 8
        profil.append((rayon_tour(z), z))
    profil += [(0.6, 11.42), (0.63, 11.6), (0.63, 11.9)]
    anneaux = tour(bm, profil, 24, bruit_r=0.02, graine=5.0)
    bm.faces.new(anneaux[-1])
    morceaux.append((bm_objet("tour", bm, True), materiau("pierre", (0.5, 0.48, 0.45, 1))))

    # Porte en bas (cote lagon) et 2 volets de fenetre, poses contre la tour.
    bm = bmesh.new()
    for k in range(3):
        planche(bm, Vector((-0.2 + k * 0.2, 0.83, 1.35)), (0.2, 0.06, 1.7 + alea.uniform(-0.03, 0.0)))
    for z, cote in ((7.0, 1), (4.0, -1)):
        r = rayon_tour(z)
        for k in range(2):
            planche(bm, Vector((-0.09 + k * 0.18, cote * (r + 0.03), z)), (0.18, 0.05, 0.5))
    morceaux.append((bm_objet("porte", bm, False), materiau("porte", (0.3, 0.22, 0.15, 1))))

    # Encadrements en rondins : montants et linteau de la porte, appui et
    # linteau des fenetres.
    bm = bmesh.new()
    rondin(bm, Vector((-0.36, 0.76, 0.45)), Vector((-0.36, 0.74, 2.3)), 0.08)
    rondin(bm, Vector((0.36, 0.76, 0.45)), Vector((0.36, 0.74, 2.3)), 0.08)
    rondin(bm, Vector((-0.44, 0.76, 2.28)), Vector((0.44, 0.76, 2.3)), 0.09)
    for z, cote in ((7.0, 1), (4.0, -1)):
        y = cote * (rayon_tour(z) + 0.03)
        for dz in (-0.29, 0.29):
            rondin(bm, Vector((-0.27, y, z + dz)), Vector((0.27, y, z + dz)), 0.05, 6)
    morceaux.append((bm_objet("cadres", bm, True), materiau("ecorce", (0.35, 0.25, 0.18, 1))))

    # Cabine en planches qui porte l'axe des ailes.
    bm = bmesh.new()
    planche(bm, Vector((0, 0, 12.25)), (1.1, 2.0, 0.7))
    # Pignons triangulaires devant et derriere, sous le toit.
    for y, sens in ((1.0, -1), (-1.0, 1)):
        prisme(bm, [Vector((-0.6, y, 12.6)), Vector((0.6, y, 12.6)), Vector((0, y, 13.08))],
               Vector((0, sens * 0.05, 0)))
    morceaux.append((bm_objet("cabine", bm, False), materiau("planches", (0.45, 0.33, 0.22, 1))))

    # Toit de chaume a deux pentes, comme les huttes, avec une faitiere.
    bm = bmesh.new()
    pente = math.atan2(0.6, 0.75)
    for cote in (1, -1):
        planche(bm, Vector((cote * 0.36, 0, 12.9)), (1.06, 2.4, 0.14), 0.0, cote * pente)
    rondin(bm, Vector((0, -1.22, 13.2)), Vector((0, 1.22, 13.2)), 0.1, 8)
    morceaux.append((bm_objet("toit", bm, False), materiau("chaume", (0.7, 0.6, 0.35, 1))))

    o = assembler("moulin", morceaux)
    o.data.set_sharp_from_angle(angle=math.radians(40))

    def teinte(nom, p, n):
        g = 0.9 + 0.12 * noise.noise(p * 1.3)
        if nom == "pierre":
            # Pied plus sombre (terre, humidite) et haut a l'ombre de la
            # cabine.
            g *= 0.7 + 0.3 * lisse01(-0.3, 1.5, p.z)
            g *= 1.0 - 0.25 * lisse01(11.0, 11.9, p.z)
        elif n.z < -0.2:
            g *= 0.6                     # dessous du toit et de la cabine
        return max(0.2, min(1.0, g))
    peindre(o, teinte)
    return o


def moulin_ailes():
    # Les ailes, a part car le jeu les fait tourner : moyeu, 4 bras, et
    # sur chaque bras une voile de toile tendue sur un cadre a lattes,
    # legerement gonflee par le vent. Origine = centre du moyeu ; axe de
    # rotation = Y de Blender (Z de Godot), l'avant vers +Y.
    morceaux = []
    bm = bmesh.new()
    rondin(bm, Vector((0, -0.3, 0)), Vector((0, 0.2, 0)), 0.28, 12)
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=12, radius1=0.28,
                          radius2=0.08, depth=0.25,
                          matrix=Matrix.Translation((0, 0.325, 0)) @ Matrix.Rotation(-math.pi / 2, 4, 'X'))
    for k in range(4):
        th = k * math.pi / 2
        d = Vector((math.cos(th), 0, math.sin(th)))     # le long du bras
        e = Vector((-math.sin(th), 0, math.cos(th)))    # en travers
        planche(bm, d * 2.65, (5.3, 0.14, 0.14), 0.0, -th)
        # Lattes en travers, et une barre au bord de la voile.
        for j in range(7):
            s = 0.9 + 4.2 * j / 6
            planche(bm, d * s + e * 0.72 + Vector((0, -0.03, 0)), (1.3, 0.05, 0.05), 0.0, -(th + math.pi / 2))
        planche(bm, d * 3.0 + e * 1.32 + Vector((0, -0.03, 0)), (4.2, 0.05, 0.05), 0.0, -th)
    morceaux.append((bm_objet("bois", bm, False), materiau("planches", (0.45, 0.33, 0.22, 1))))

    # Toile : une grille creusee vers l'arriere au milieu (gonflee), en deux
    # couches pour etre vue des deux cotes.
    bm = bmesh.new()
    nu, nv = 8, 3
    for k in range(4):
        th = k * math.pi / 2
        d = Vector((math.cos(th), 0, math.sin(th)))
        e = Vector((-math.sin(th), 0, math.cos(th)))
        for couche, recul in ((0, 0.0), (1, 0.015)):
            grille = []
            for i in range(nu + 1):
                ligne = []
                for j in range(nv + 1):
                    u, v = i / nu, j / nv
                    creux = 0.08 + 0.14 * math.sin(math.pi * u) * math.sin(math.pi * v) + recul
                    ligne.append(bm.verts.new(d * (0.9 + 4.2 * u) + e * (0.12 + 1.2 * v) - Vector((0, creux, 0))))
                grille.append(ligne)
            for i in range(nu):
                for j in range(nv):
                    face = (grille[i][j], grille[i + 1][j], grille[i + 1][j + 1], grille[i][j + 1])
                    # Couche avant tournee vers +Y, couche arriere vers -Y.
                    bm.faces.new(face[::-1] if couche == 0 else face)
    morceaux.append((bm_objet("toile", bm, True), materiau("toile", (0.85, 0.82, 0.75, 1))))

    o = assembler("ailes", morceaux)

    def teinte(nom, p, n):
        return max(0.3, min(1.0, 0.9 + 0.12 * noise.noise(p * 1.1)))
    peindre(o, teinte)
    return o


# --- Fabrication ---------------------------------------------------------------

def main():
    os.makedirs(DOSSIER, exist_ok=True)
    noise.seed_set(2026)
    commandes = [
        ("arbre_parasol_1.glb", lambda: arbre_parasol(11)),
        ("arbre_parasol_2.glb", lambda: arbre_parasol(23)),
        ("arbre_etage_1.glb", lambda: arbre_etage(31)),
        ("arbre_etage_2.glb", lambda: arbre_etage(47)),
        ("buisson_1.glb", lambda: buisson(3)),
        ("buisson_2.glb", lambda: buisson(8)),
        ("rocher_1.glb", lambda: rocher(2026)),
        ("rocher_2.glb", lambda: rocher(2027)),
        ("rocher_3.glb", lambda: rocher(2028)),
        ("hutte.glb", hutte),
        ("moulin.glb", moulin),
        ("moulin_ailes.glb", moulin_ailes),
    ]
    for fichier, fabriquer in commandes:
        vider()
        exporter(fabriquer(), fichier)


main()
