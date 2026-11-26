extends Node3D
# La flore de l'ile (plantes originales, fabriquees par blender/flore.py) :
#   - herbes hautes, fleurs de lune (clochettes), fleurs de soleil
#     (etoiles), fougeres : posees par centaines, en touffes, pour le
#     decor (un MultiMesh par espece, comme dans decors.gd) ;
#   - fleurs de seve : lumineuses, une trentaine ; on les cueille (touche
#     E) pour des petales de seve, et elles repoussent au bout de deux
#     minutes.
# Sa propre graine de hasard : ajouter des plantes ne deplace pas les
# arbres et les rochers de decors.gd.
# Les saisons (saisons.gd) appellent appliquer_saison() : pas de fleurs en
# hiver (ni de seve a cueillir), la seve repousse deux fois plus vite au
# printemps.

@export var terrain: Node3D
@export var graine := 77
@export var nb_touffes := 140            # groupes de plantes (une espece par groupe)
@export var nb_fleurs_seve := 30
@export var repousse := 120.0            # secondes

const ESPECES := ["herbe_haute", "fleur_lune", "fleur_soleil", "fougere"]
const CENTRE_LAGON := Vector2(0, -50)
const VILLAGE := Vector2(40, -50)

var hasard := RandomNumberGenerator.new()
var fleurs: Array[Dictionary] = []       # {noeud, position, attente}
var touffes := {}                        # espece -> son MultiMeshInstance3D
var hiver := false


func _ready() -> void:
	if terrain == null:
		return
	hasard.seed = graine
	var transfos := {}
	for e in ESPECES:
		transfos[e] = [] as Array[Transform3D]
	for t in nb_touffes:
		# Une touffe : une espece, 4 a 12 pieds serres autour d'un point.
		var e: String = ESPECES[t % ESPECES.size()]
		var centre := _point_terre()
		if centre == Vector3.INF:
			continue
		for k in hasard.randi_range(4, 12):
			var p := Vector2(centre.x, centre.z) + Vector2.from_angle(hasard.randf() * TAU) * hasard.randf_range(0.3, 3.0)
			var h: float = terrain.hauteur(p.x, p.y)
			if h < -0.02:
				continue
			var s := hasard.randf_range(0.7, 1.3)
			var b := Basis(Vector3.UP, hasard.randf() * TAU).scaled(Vector3(s, s, s))
			transfos[e].append(Transform3D(b, Vector3(p.x, h - 0.02, p.y)))
	for e in ESPECES:
		touffes[e] = _multimesh(_modele(e), transfos[e])

	var modele := _modele("fleur_seve")
	for i in nb_fleurs_seve:
		var p := _point_terre()
		if p == Vector3.INF:
			continue
		var fleur := MeshInstance3D.new()
		fleur.mesh = modele
		fleur.position = p
		fleur.rotation.y = hasard.randf() * TAU
		# Une petite lumiere verte : on les repere de loin la nuit.
		var lueur := OmniLight3D.new()
		lueur.light_color = Color(0.4, 1.0, 0.6)
		lueur.light_energy = 0.6
		lueur.omni_range = 3.0
		lueur.position.y = 0.95
		fleur.add_child(lueur)
		add_child(fleur)
		fleurs.append({"noeud": fleur, "position": p, "attente": 0.0})


func _process(delta: float) -> void:
	for f in fleurs:
		if f["attente"] > 0.0:
			f["attente"] -= delta
			if f["attente"] <= 0.0:
				f["noeud"].visible = not hiver


func appliquer_saison(saison: int) -> void:
	# 0 printemps, 1 ete, 2 automne, 3 hiver.
	hiver = saison == 3
	for e in ["fleur_lune", "fleur_soleil"]:
		if touffes.has(e):
			touffes[e].visible = not hiver
	repousse = 60.0 if saison == 0 else 120.0
	for f in fleurs:
		f["noeud"].visible = not hiver and f["attente"] <= 0.0


func fleur_proche(p: Vector3, distance: float) -> int:
	# Indice de la fleur de seve fleurie la plus proche, ou -1.
	if hiver:
		return -1
	var meilleure := -1
	var d_min := distance
	for i in fleurs.size():
		var d: float = fleurs[i]["position"].distance_to(p)
		if fleurs[i]["noeud"].visible and d < d_min:
			d_min = d
			meilleure = i
	return meilleure


func cueillir(i: int) -> Array:
	fleurs[i]["noeud"].visible = false
	fleurs[i]["attente"] = repousse
	return [["Pétales de sève", hasard.randi_range(1, 3)]]


# --- Placement et maillages (memes principes que decors.gd) --------------

func _point_terre() -> Vector3:
	for essai in 200:
		var p := Vector2.from_angle(hasard.randf() * TAU) * 125.0 * sqrt(hasard.randf())
		var h: float = terrain.hauteur(p.x, p.y)
		if h < 0.05 or p.length() < 10.0 or p.distance_to(CENTRE_LAGON) < 44.0 \
				or p.distance_to(VILLAGE) < 20.0:
			continue
		return Vector3(p.x, h, p.y)
	return Vector3.INF


func _modele(fichier: String) -> ArrayMesh:
	var scene: Node = load("res://modeles/%s.glb" % fichier).instantiate()
	var visuel: MeshInstance3D = scene.find_children("*", "MeshInstance3D")[0]
	var m: ArrayMesh = visuel.mesh.duplicate()
	scene.free()
	for i in m.get_surface_count():
		var nom := m.surface_get_material(i).resource_name
		m.surface_set_material(i, load("res://materiaux/%s.tres" % nom))
	return m


func _multimesh(maillage: Mesh, transfos: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = maillage
	mm.instance_count = transfos.size()
	for i in transfos.size():
		mm.set_instance_transform(i, transfos[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.set_meta("eclaircir", true)        # moins de plantes aux graphismes bas
	add_child(mmi)
	return mmi
