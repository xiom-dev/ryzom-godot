@tool
extends StaticBody3D
# Terrain fabrique par le code : une ile entouree de mer, avec un lagon
# creuse au milieu et quelques collines.
#
# Analogie web : au lieu d'ecrire le HTML a la main, on le genere en JS avec
# une boucle. Ici la boucle pose un sommet tous les metres.
#
# @tool : le script tourne aussi dans l'editeur, pour y voir le terrain.

@export var taille := 400                 # cote du terrain, en metres

@export_group("Ile")
@export var rayon_ile := 115.0            # le sol plat s'arrete ici (en moyenne)
@export var largeur_plage := 20.0         # de la terre (0 m) a -3 m
@export var largeur_tombant := 40.0       # de -3 m au fond du large
@export var fond_large := 14.0            # profondeur du large, en m

@export_group("Lagon")
@export var centre_lagon := Vector2(0, -50)
@export var rayon_bord := 40.0            # la plage commence ici (hauteur 0)
@export var rayon_fond := 12.0            # le fond plat commence ici
@export var profondeur := 10.0            # hauteur du fond sous le sol, en m

@export_group("")
@export var materiau: Material

# Collines : position x, position z, rayon, hauteur (en m).
# Les hauteurs en image (1 pixel = 1 m, une valeur flottante par pixel) :
# l'herbe (herbe.gd) la lit dans la carte graphique pour poser ses touffes.
var texture_hauteurs: ImageTexture

const COLLINES := [
	Vector4(55, 50, 26, 14),
	Vector4(-50, 55, 22, 9),
	Vector4(15, 75, 16, 6),
]


func _ready() -> void:
	var n := taille + 1                   # sommets par cote
	var demi := taille / 2.0
	# Une seule liste de hauteurs, rangee ligne par ligne (comme les pixels
	# d'une image) : elle sert a la fois au dessin et a la collision.
	var hauteurs := PackedFloat32Array()
	hauteurs.resize(n * n)
	for j in n:
		for i in n:
			hauteurs[j * n + i] = hauteur(i - demi, j - demi)
	_creer_collision(n, hauteurs)
	_creer_maillage(n, demi, hauteurs)
	texture_hauteurs = ImageTexture.create_from_image(
			Image.create_from_data(n, n, false, Image.FORMAT_RF, hauteurs.to_byte_array()))


func hauteur(x: float, z: float) -> float:
	# Appelee aussi par les decors et le village, pour poser leurs objets
	# sur le sol.
	# 1) L'ile : plat au centre, plage, puis tombant vers le large. Le rayon
	#    varie avec l'angle, pour une cote irreguliere plutot qu'un cercle.
	var angle := atan2(z, x)
	var rayon := rayon_ile + 12.0 * sin(3.0 * angle + 1.0) + 6.0 * sin(5.0 * angle + 2.0)
	var d := Vector2(x, z).length()
	var h := -3.0 * _lisse((d - rayon) / largeur_plage) \
			- (fond_large - 3.0) * _lisse((d - rayon - largeur_plage) / largeur_tombant)
	# 2) Collines : des bosses arrondies, qui s'effacent avant la cote.
	var terre := 1.0 - _lisse((d - (rayon - 25.0)) / 25.0)
	for c in COLLINES:
		var dc := Vector2(x - c.x, z - c.y).length()
		h += c.w * _lisse(1.0 - dc / c.z) * terre
	# 3) Le lagon, creuse dans l'ile : dans son cercle, on garde le plus bas
	#    des deux (en dehors, il ne doit pas raboter les collines a 0).
	var dl := Vector2(x, z).distance_to(centre_lagon)
	if dl < rayon_bord:
		h = minf(h, -profondeur * _lisse((rayon_bord - dl) / (rayon_bord - rayon_fond)))
	return h


func _lisse(t: float) -> float:
	# 0 -> 0, 1 -> 1, avec un depart et une arrivee en douceur (comme un
	# ease-in-out en CSS) ; en dehors de 0..1, on reste a 0 ou a 1.
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _creer_collision(n: int, hauteurs: PackedFloat32Array) -> void:
	# HeightMapShape3D : forme de collision faite pour les terrains, une
	# grille de hauteurs espacees de 1 m, centree sur le noeud.
	var forme := HeightMapShape3D.new()
	forme.map_width = n
	forme.map_depth = n
	forme.map_data = hauteurs
	var noeud := CollisionShape3D.new()
	noeud.shape = forme
	add_child(noeud)


func _creer_maillage(n: int, demi: float, hauteurs: PackedFloat32Array) -> void:
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	sommets.resize(n * n)
	normales.resize(n * n)
	for j in n:
		for i in n:
			var k := j * n + i
			sommets[k] = Vector3(i - demi, hauteurs[k], j - demi)
			# Normale (direction "face au ciel" du sol, pour l'eclairage) :
			# deduite de la pente mesuree entre les voisins.
			var h_gauche := hauteurs[j * n + maxi(i - 1, 0)]
			var h_droite := hauteurs[j * n + mini(i + 1, n - 1)]
			var h_avant := hauteurs[maxi(j - 1, 0) * n + i]
			var h_arriere := hauteurs[mini(j + 1, n - 1) * n + i]
			normales[k] = Vector3(h_gauche - h_droite, 2.0, h_avant - h_arriere).normalized()

	# Chaque case de la grille = 2 triangles. Godot affiche la face dont les
	# sommets tournent dans le sens des aiguilles d'une montre vus de dessus.
	var indices := PackedInt32Array()
	indices.resize((n - 1) * (n - 1) * 6)
	var p := 0
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			var c := a + n
			indices[p] = a
			indices[p + 1] = a + 1
			indices[p + 2] = c + 1
			indices[p + 3] = a
			indices[p + 4] = c + 1
			indices[p + 5] = c
			p += 6

	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_INDEX] = indices
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	var instance := MeshInstance3D.new()
	instance.mesh = maillage
	instance.material_override = materiau
	add_child(instance)
