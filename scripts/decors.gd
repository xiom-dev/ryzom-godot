@tool
extends Node3D
# Decors de l'ile, places par le code : arbres, buissons, rochers, algues.
# Arbres, buissons et rochers sont des modeles fabriques par Blender
# (blender/fabrique.py) ; les algues sont de simples rubans faits ici.
#
# Tout est tire au hasard, mais avec une "graine" fixe : le meme hasard a
# chaque lancement, donc la meme ile (comme un Math.random() qu'on pourrait
# rejouer a l'identique). Changer la graine = une autre disposition.

@export var terrain: Node3D               # pour connaitre la hauteur du sol
@export var graine := 2026
@export var nb_arbres := 90
@export var nb_buissons := 160
@export var nb_rochers_terre := 30
@export var nb_rochers_eau := 60
@export var nb_touffes_algues := 700

const CENTRE_LAGON := Vector2(0, -50)
const VILLAGE := Vector2(40, -50)

var hasard := RandomNumberGenerator.new()
var materiaux := {}
var corps: StaticBody3D                   # porte toutes les collisions


func _ready() -> void:
	if terrain == null:
		return
	hasard.seed = graine
	corps = StaticBody3D.new()
	add_child(corps)
	_planter_arbres()
	_planter_buissons()
	_poser_rochers()
	_semer_algues()


# --- Choix des emplacements -------------------------------------------------

func _sol(p: Vector2) -> float:
	return terrain.hauteur(p.x, p.y)


func _dans_disque(rayon: float) -> Vector2:
	# Point au hasard dans un disque ; la racine carree evite d'en mettre
	# trop au centre.
	return Vector2.from_angle(hasard.randf() * TAU) * rayon * sqrt(hasard.randf())


func _reserve(p: Vector2) -> bool:
	# Zones a laisser libres : depart, reperes de saut, lagon, village.
	if p.length() < 12.0:
		return true
	if p.x > 2.0 and p.x < 26.0 and p.y > -9.0 and p.y < -1.0:
		return true
	if p.x > -86.0 and p.x < 0.0 and p.y > -8.0 and p.y < 2.0:
		return true
	if p.distance_to(CENTRE_LAGON) < 46.0:
		return true
	return p.distance_to(VILLAGE) < 22.0


func _pente(p: Vector2) -> float:
	var dx := _sol(p + Vector2(1, 0)) - _sol(p - Vector2(1, 0))
	var dz := _sol(p + Vector2(0, 1)) - _sol(p - Vector2(0, 1))
	return Vector2(dx, dz).length() / 2.0


func _point_terre() -> Vector3:
	# On tire des points jusqu'a en trouver un sur la terre ferme (pas sur
	# la plage), hors des zones reservees et des pentes trop raides.
	for essai in 200:
		var p := _dans_disque(135.0)
		var h := _sol(p)
		if h < -0.02 or _reserve(p) or _pente(p) > 0.5:
			continue
		return Vector3(p.x, h, p.y)
	return Vector3.INF


func _point_eau(h_min: float, h_max: float) -> Vector3:
	for essai in 200:
		var p := _dans_disque(195.0)
		var h := _sol(p)
		if h < h_min or h > h_max or p.distance_to(VILLAGE) < 16.0:
			continue
		return Vector3(p.x, h, p.y)
	return Vector3.INF


# --- Fabrication des maillages ---------------------------------------------

func _materiau(nom: String, teinte := Color.WHITE) -> Material:
	# Les materiaux sont des fichiers a part (dossier materiaux/), comme une
	# feuille de style CSS separee du HTML : on les retouche dans l'editeur
	# sans toucher au code. "teinte" en fait une variante (comme une classe
	# CSS qui en etend une autre) : copie du materiau, couleur changee.
	# Dans chaque materiau, "vertex_color_use_as_albedo" laisse la teinte
	# propre a chaque exemplaire (voir _multimesh) multiplier la couleur.
	var cle := nom + teinte.to_html()
	if not materiaux.has(cle):
		var m: BaseMaterial3D = load("res://materiaux/%s.tres" % nom)
		if teinte != Color.WHITE:
			m = m.duplicate()
			m.albedo_color = teinte
		materiaux[cle] = m
	return materiaux[cle]


func _modele(fichier: String, teinte_feuilles := Color.WHITE) -> ArrayMesh:
	# Modele fabrique par Blender (blender/fabrique.py, range dans modeles/).
	# Le .glb s'ouvre comme une petite scene ; on n'en garde que le maillage,
	# et chaque materiau y est remplace par le fichier du meme nom de
	# materiaux/ (le feuillage prend la teinte de l'espece).
	var scene: Node = load("res://modeles/%s.glb" % fichier).instantiate()
	var visuel: MeshInstance3D = scene.find_children("*", "MeshInstance3D")[0]
	var m: ArrayMesh = visuel.mesh.duplicate()
	scene.free()
	for i in m.get_surface_count():
		var nom := m.surface_get_material(i).resource_name
		m.surface_set_material(i, _materiau(nom, teinte_feuilles if nom == "feuillage" else Color.WHITE))
	return m


func _multimesh(maillage: Mesh, transfos: Array[Transform3D], eclaircir := false) -> void:
	# MultiMesh : un seul objet qui dessine le meme maillage a des centaines
	# d'endroits en un seul appel a la carte graphique (comme une image de
	# fond CSS repetee, au lieu de centaines de balises <img>).
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = maillage
	mm.instance_count = transfos.size()
	for i in transfos.size():
		mm.set_instance_transform(i, transfos[i])
		# Teinte legerement differente pour chaque exemplaire.
		var v := hasard.randf_range(0.85, 1.1)
		mm.set_instance_color(i, Color(v, v * hasard.randf_range(0.95, 1.05), v))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = mm
	# Buissons : les niveaux de graphismes bas en montrent moins
	# (graphismes.gd) ; arbres et rochers restent tous (ils ont une collision).
	instance.set_meta("eclaircir", eclaircir)
	add_child(instance)


# --- Placement -------------------------------------------------------------

func _planter_arbres() -> void:
	# 2 especes en alternance (un arbre sur deux), 2 variantes de chacune :
	# l'arbre numero i prend le modele numero i % 4 de cette liste.
	var vert := Color(0.3, 0.68, 0.45)
	var jaune := Color(0.6, 0.75, 0.3)
	var especes := [
		_modele("arbre_parasol_1", vert), _modele("arbre_etage_1", jaune),
		_modele("arbre_parasol_2", vert), _modele("arbre_etage_2", jaune),
	]
	var transfos: Array = []
	for e in especes:
		transfos.append([] as Array[Transform3D])
	var forme_tronc := CylinderShape3D.new()
	forme_tronc.radius = 0.35
	forme_tronc.height = 5.0
	for i in nb_arbres:
		var p := _point_terre()
		if p == Vector3.INF:
			continue
		var echelle := hasard.randf_range(0.8, 1.3)
		var b := Basis(Vector3.UP, hasard.randf() * TAU).scaled(Vector3.ONE * echelle)
		transfos[i % 4].append(Transform3D(b, p - Vector3.UP * 0.1))
		# Collision : un cylindre au pied du tronc, pour ne pas le traverser.
		var forme := CollisionShape3D.new()
		forme.shape = forme_tronc
		forme.position = p + Vector3.UP * 2.5
		corps.add_child(forme)
	for e in especes.size():
		_multimesh(especes[e], transfos[e])


func _planter_buissons() -> void:
	# 2 modeles de buisson, en alternance.
	var teinte := Color(0.4, 0.6, 0.35)
	var modeles := [_modele("buisson_1", teinte), _modele("buisson_2", teinte)]
	var transfos: Array = [[] as Array[Transform3D], [] as Array[Transform3D]]
	for i in nb_buissons:
		var p := _point_terre()
		if p == Vector3.INF:
			continue
		var b := Basis(Vector3.UP, hasard.randf() * TAU).scaled(Vector3.ONE * hasard.randf_range(0.6, 1.4))
		transfos[i % 2].append(Transform3D(b, p - Vector3.UP * 0.15))
	for k in 2:
		_multimesh(modeles[k], transfos[k], true)


func _poser_rochers() -> void:
	var modeles: Array[ArrayMesh] = []
	var formes: Array[Shape3D] = []
	for g in 3:
		modeles.append(_modele("rocher_%d" % (g + 1)))
		formes.append(modeles[g].create_convex_shape())
	var transfos: Array = [[] as Array[Transform3D], [] as Array[Transform3D], [] as Array[Transform3D]]
	for i in nb_rochers_terre + nb_rochers_eau:
		var p := _point_terre() if i < nb_rochers_terre else _point_eau(-13.5, -0.3)
		if p == Vector3.INF:
			continue
		var s := hasard.randf_range(0.5, 1.8) if i < nb_rochers_terre else hasard.randf_range(0.6, 2.2)
		var b := Basis(Vector3.UP, hasard.randf() * TAU).scaled(Vector3.ONE * s)
		var t := Transform3D(b, p - Vector3.UP * 0.25 * s)
		transfos[i % 3].append(t)
		# Collision a la forme du rocher (enveloppe convexe), meme echelle.
		var forme := CollisionShape3D.new()
		forme.shape = formes[i % 3]
		forme.transform = t
		corps.add_child(forme)
	for g in 3:
		_multimesh(modeles[g], transfos[g])


func _semer_algues() -> void:
	# Un brin = un rectangle vertical decoupe en 6 tranches (pour pouvoir se
	# courber). Les algues poussent en touffes, la ou l'eau a plus de 1,5 m.
	var brin := PlaneMesh.new()
	brin.orientation = PlaneMesh.FACE_Z
	brin.size = Vector2(0.22, 2.0)
	brin.subdivide_depth = 6
	brin.center_offset = Vector3(0, 1.0, 0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/algue.gdshader")
	brin.material = mat
	var transfos: Array[Transform3D] = []
	for i in nb_touffes_algues:
		# 2 touffes sur 5 dans le lagon, les autres autour de l'ile.
		var centre := CENTRE_LAGON + _dans_disque(28.0) if i % 5 < 2 else _dans_disque(190.0)
		if _sol(centre) > -2.5:
			continue
		for k in hasard.randi_range(6, 14):
			var p := centre + _dans_disque(1.6)
			var h := _sol(p)
			var profondeur := -1.0 - h
			# Pas plus haute que l'eau : la pointe reste 50 cm sous la surface.
			var grandeur := minf(hasard.randf_range(0.6, 1.7), (profondeur - 0.5) / 2.0)
			if grandeur < 0.4:
				continue
			var b := Basis(Vector3.UP, hasard.randf() * TAU).scaled(Vector3(1.0, grandeur, 1.0))
			transfos.append(Transform3D(b, Vector3(p.x, h - 0.05, p.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = brin
	mm.instance_count = transfos.size()
	for i in transfos.size():
		mm.set_instance_transform(i, transfos[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Trop fines pour compter dans la lumiere qui rebondit (voir monde.tscn).
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.set_meta("eclaircir", true)
	add_child(instance)
