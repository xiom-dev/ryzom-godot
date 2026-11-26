extends Node3D
# Petit groupe de demonstration ; placements distincts des populations natives.
const YUBO := preload("res://scenes/yubo_silan.tscn")
# Chemins charges separement : une nouvelle scene invalide ne bloque pas les Yubos.
const ESPECES := [
	{"nom": "Arma", "scene": "res://scenes/arma_silan_mobile.tscn", "empreinte": 1.45},
	{"nom": "Bodoc", "scene": "res://scenes/bodoc_silan_mobile.tscn", "empreinte": 1.65},
	{"nom": "Capryni", "scene": "res://scenes/capryni_silan_mobile.tscn", "empreinte": 1.3},
	{"nom": "Gingo", "scene": "res://scenes/gingo_silan_mobile.tscn", "empreinte": 0.95},
	{"nom": "Ragus", "scene": "res://scenes/ragus_silan_mobile.tscn", "empreinte": 1.0},
	{"nom": "Mektoub", "scene": "res://scenes/mektoub_silan_mobile.tscn", "empreinte": 2.3},
	{"nom": "Izam", "scene": "res://scenes/izam_silan_mobile.tscn", "empreinte": 1.15},
	{"nom": "Yelk", "scene": "res://scenes/yelk_silan_mobile.tscn", "empreinte": 1.7},
	{"nom": "Javing", "scene": "res://scenes/javing_silan_mobile.tscn", "empreinte": 1.35},
	{"nom": "Rendor", "scene": "res://scenes/rendor_silan_mobile.tscn", "empreinte": 1.25},
]
const SECURITE := preload("res://scripts/securite_faune_silan.gd")
const DEPART_VILLAGE := Vector3(24, 0, 48)
# Ecart minimal entre deux animaux du village (les Yubos restent groupes).
const ESPACEMENT := 6.0
var animaux: Array[CharacterBody3D] = []
var eaux: Array[Dictionary] = []
# Distances de demonstration, sans pretendre reproduire l'IA serveur.
const DISTANCE_SALUT := 2.0
const DISTANCE_REARMEMENT := 4.0
var reactions_approche := true
var observateur: CharacterBody3D
var _deja_salues := {}
var _attente_reactions := 0.0


func _physics_process(delta: float) -> void:
	_attente_reactions -= delta
	if _attente_reactions <= 0:
		_attente_reactions = 0.2
		_reagir_aux_approches()


func _reagir_aux_approches() -> int:
	if not reactions_approche or not is_instance_valid(observateur):
		return 0
	# Pas de reaction au joueur en vol, en nage ou en vue aerienne.
	if not observateur.is_physics_processing() or not observateur.is_on_floor():
		return 0
	if observateur.get("nage") == true or observateur.get("monte") == true:
		return 0
	var nombre := 0
	for animal in animaux:
		if not is_instance_valid(animal):
			continue
		var id := animal.get_instance_id()
		var distance := observateur.global_position.distance_to(animal.global_position)
		if distance >= DISTANCE_REARMEMENT:
			_deja_salues.erase(id)
		if distance > DISTANCE_SALUT or _deja_salues.has(id):
			continue
		# Laisser finir la marche validee et les gestes deja en cours.
		if not animal.autonome or animal.en_pause or animal.etat != animal.Etat.REPOS or not animal.is_on_floor():
			continue
		var rayon := PhysicsRayQueryParameters3D.create(animal.global_position+Vector3.UP*0.4,
				observateur.global_position+Vector3.UP*0.6, 1 | 2 | 4 | 8)
		rayon.exclude = [animal.get_rid(), observateur.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(rayon).is_empty():
			continue
		if animal.jouer_action(&"aboyer", observateur.global_position):
			_deja_salues[id] = true
			nombre += 1
	return nombre


func ajouter_autour(joueur: CharacterBody3D, terrain: Node3D, direction: Vector3, zones_eau: Array) -> int:
	return _ajouter(joueur, terrain, direction, zones_eau, joueur.global_position, "Yubo d'essai")


func ajouter_au_village(joueur: CharacterBody3D, terrain: Node3D, zones_eau: Array) -> int:
	_ajouter(joueur, terrain, Vector3.FORWARD, zones_eau, DEPART_VILLAGE, "Yubo")
	for espece in ESPECES:
		_ajouter_espece(espece, joueur, terrain)
	return animaux.size()


func _ajouter_espece(espece: Dictionary, joueur: CharacterBody3D, terrain: Node3D) -> bool:
	var scene := load(espece.scene) as PackedScene
	if scene == null or not scene.can_instantiate():
		push_warning("Scene indisponible : " + str(espece.nom))
		return false
	var instance := scene.instantiate()
	if not instance is CharacterBody3D or instance.get_script() != preload("res://scripts/yubo_silan.gd"):
		instance.free()
		push_warning("Scene sans creature mobile : " + str(espece.nom))
		return false
	var animal := instance as CharacterBody3D
	var espace := get_world_3d().direct_space_state
	var empreinte: float = espece.empreinte
	var capsule := CapsuleShape3D.new()
	capsule.radius = empreinte
	capsule.height = empreinte*2.0
	# Places naturelles autour du village, dans le camp et en foret : 20 cercles
	# de 12 a 88 m, 20 directions chacun, le plus proche d'abord ; F10
	# conserve ces places meme si le joueur s'eloigne.
	for cercle in 20:
		for direction in 20:
			var distance_village := 12.0+cercle*4.0
			var angle := TAU*direction/20.0+distance_village*0.37
			var p := DEPART_VILLAGE+Vector3(cos(angle), 0, sin(angle))*distance_village
			var hauteur: float = terrain.hauteur(p.x, p.z)
			if is_nan(hauteur):
				continue
			p.y = hauteur+0.08
			var libre := not SECURITE.dans_eau(p, eaux)
			for bord in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
				var point: Vector3 = p+bord*empreinte
				var h: float = terrain.hauteur(point.x, point.z)
				libre = libre and not is_nan(h) and absf(h-hauteur) <= 0.3 and not SECURITE.dans_eau(point, eaux)
			for autre in animaux:
				libre = libre and autre.global_position.distance_to(p) >= maxf(ESPACEMENT, empreinte+autre.rayon_collision+0.5)
			if not libre:
				continue
			var test := PhysicsShapeQueryParameters3D.new()
			test.shape = capsule
			test.transform = Transform3D(Basis(), p+Vector3.UP*empreinte)
			test.collision_mask = 1 | 2 | 8
			test.exclude = [joueur.get_rid()]
			if not espace.intersect_shape(test, 1).is_empty():
				continue
			animal.name = str(espece.nom)+"Village"
			animal.eaux_interdites = eaux
			animal.position = to_local(p)
			add_child(animal)
			if not animal.problemes.is_empty():
				animal.free()
				return false
			animaux.append(animal)
			return true
	animal.free()
	push_warning("Aucun emplacement libre pour : " + str(espece.nom))
	return false


func _ajouter(joueur: CharacterBody3D, terrain: Node3D, direction: Vector3, zones_eau: Array, centre: Vector3, nom: String) -> int:
	retirer()
	observateur = joueur
	eaux.clear()
	for eau in zones_eau:
		eaux.append({"inverse": eau.global_transform.affine_inverse(), "polygone": eau.polygone})
	var exclus: Array[RID] = [joueur.get_rid()]
	for corps: StaticBody3D in terrain.find_children("*", "StaticBody3D", true, false):
		if corps.collision_layer & 4:
			exclus.append(corps.get_rid())
	var avant := Vector3(direction.x, 0, direction.z).normalized()
	if avant.is_zero_approx():
		avant = Vector3.FORWARD
	var droite := Vector3(-avant.z, 0, avant.x)
	var espace := get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 0.68
	for rang in 4:
		for cote in [0, -1, 1, -2, 2]:
			var p: Vector3 = centre+avant*(4.0+rang*1.5)+droite*cote*1.5
			var hauteur: float = terrain.hauteur(p.x, p.z)
			if is_nan(hauteur):
				continue
			p.y = hauteur+0.08
			if SECURITE.dans_eau(p, eaux):
				continue
			var test := PhysicsShapeQueryParameters3D.new()
			test.shape = capsule
			test.transform = Transform3D(Basis(), p+Vector3.UP*0.34)
			test.collision_mask = 1 | 2 | 8
			test.exclude = exclus
			if not espace.intersect_shape(test, 1).is_empty():
				continue
			var trop_proche := false
			for autre in animaux:
				trop_proche = trop_proche or autre.global_position.distance_to(p) < 1.2
			if trop_proche:
				continue
			var animal: CharacterBody3D = YUBO.instantiate()
			animal.name = "YuboEssai%d" % (animaux.size()+1)
			animal.nom_affiche = nom
			animal.graine = 1937+animaux.size()*173
			animal.rayon_promenade = 3.0
			animal.eaux_interdites = eaux
			animal.position = to_local(p)
			add_child(animal)
			animaux.append(animal)
			if animaux.size() == 3:
				return animaux.size()
	return animaux.size()


func retirer() -> void:
	for animal in animaux:
		if is_instance_valid(animal):
			animal.free()
	animaux.clear()
	_deja_salues.clear()
	observateur = null
	_attente_reactions = 0.0
