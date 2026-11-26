extends Node3D
# Populations natives de la faune, lues dans res://donnees/silan/populations_faune.json
# (donnees de population de Ludo). Aucune reference a la source : si le JSON est
# absent (demo exportee), ce script ne fait rien.
const SECURITE := preload("res://scripts/securite_faune_silan.gd")
const CHEMIN_DONNEES := "res://donnees/silan/populations_faune.json"
const DISTANCE_APPARITION := 150.0
const DISTANCE_DISPARITION := 200.0
const MAX_ANIMAUX := 120
const INTERVALLE := 0.5
const ESSAIS_PAR_ANIMAL := 8

var monde: Node3D
var animaux: Array[CharacterBody3D] = []
var groupes: Array = []
var especes: Dictionary = {}
var _par_groupe: Dictionary = {}
var _eaux: Array[Dictionary] = []
var _attente := 0.0


func _ready() -> void:
	if not FileAccess.file_exists(CHEMIN_DONNEES):
		print("SILAN POPULATIONS : aucune (donnees absentes)")
		return
	var texte := FileAccess.get_file_as_string(CHEMIN_DONNEES)
	var donnees: Dictionary = JSON.parse_string(texte)
	if donnees.is_empty():
		push_error("SILAN POPULATIONS : JSON illisible")
		return
	especes = donnees.get("especes", {})
	var total := 0
	for entree in donnees.get("groupes", []):
		var fiches: Array = entree.get("animaux", [])
		var toutes := not fiches.is_empty()
		for a in fiches:
			toutes = toutes and especes.has(a.get("fiche", ""))
		if not toutes:
			continue
		groupes.append(entree)
		_par_groupe[entree] = []
		for a in fiches:
			total += int(a.get("nombre", 0))
	for eau in monde.eaux:
		_eaux.append({"inverse": eau.global_transform.affine_inverse(), "polygone": eau.polygone})
	print("SILAN POPULATIONS : %d groupes, %d animaux" % [groupes.size(), total])


func _physics_process(delta: float) -> void:
	_attente += delta
	if _attente < INTERVALLE:
		return
	_attente = 0.0
	_mettre_a_jour()


func _mettre_a_jour() -> void:
	if groupes.is_empty() or not is_instance_valid(monde.joueur):
		return
	var joueur: Vector3 = monde.joueur.global_position
	var terrain: Node3D = monde.get_node("Terrain")
	# Distances horizontales, groupes les plus proches d'abord.
	var distants: Array = []
	for i in groupes.size():
		var g: Dictionary = groupes[i]
		var spawn: Array = g.get("spawn", [0.0, 0.0])
		var d := Vector2(spawn[0]-joueur.x, spawn[1]-joueur.z).length()
		distants.append({"i": i, "d": d})
	distants.sort_custom(func(a, b): return a.d < b.d)
	for entree in distants:
		var i: int = entree.i
		var g: Dictionary = groupes[i]
		var spawn: Array = g.get("spawn", [0.0, 0.0])
		var d: float = entree.d
		var presents: Array = _par_groupe[g]
		if d > DISTANCE_DISPARITION and not presents.is_empty():
			_retirer_groupe(g)
		elif d < DISTANCE_APPARITION and presents.is_empty() and animaux.size() < MAX_ANIMAUX:
			_faire_apparaitre(i, g, terrain)


func _faire_apparaitre(index: int, groupe: Dictionary, terrain: Node3D) -> void:
	var spawn: Array = groupe.get("spawn", [0.0, 0.0])
	var rayon: float = groupe.get("rayon", 10.0)
	var graine_groupe := index*7919
	var rng := RandomNumberGenerator.new()
	rng.seed = graine_groupe
	var crees: Array[CharacterBody3D] = []
	var numero := 0
	for a in groupe.get("animaux", []):
		var fiche: String = a.get("fiche", "")
		var nombre: int = int(a.get("nombre", 0))
		var espece: Dictionary = especes.get(fiche, {})
		var scene := load(espece.get("scene", "")) as PackedScene
		if scene == null:
			continue
		for k in nombre:
			if animaux.size()+crees.size() >= MAX_ANIMAUX:
				break
			var animal := _placer(scene, rng, spawn, rayon, terrain, graine_groupe+numero, espece)
			numero += 1
			if animal == null:
				continue
			crees.append(animal)
	_par_groupe[groupe] = crees
	animaux.append_array(crees)


func _placer(scene: PackedScene, rng: RandomNumberGenerator, spawn: Array, rayon: float, terrain: Node3D, graine: int, espece: Dictionary) -> CharacterBody3D:
	var sx: float = spawn[0]
	var sz: float = spawn[1]
	for essai in ESSAIS_PAR_ANIMAL:
		var angle := rng.randf()*TAU
		var r := rng.randf()*rayon
		var x := sx+cos(angle)*r
		var z := sz+sin(angle)*r
		var hauteur: float = terrain.hauteur(x, z)
		if is_nan(hauteur):
			continue
		var p := Vector3(x, hauteur+0.08, z)
		if SECURITE.dans_eau(p, _eaux):
			continue
		var animal := scene.instantiate() as CharacterBody3D
		if animal == null:
			return null
		animal.nom_affiche = espece.get("nom", "")
		animal.graine = graine
		animal.echelle_variante = espece.get("variante", 1.0)
		animal.rayon_promenade = clampf(rayon*0.5, 3.0, 12.0)
		animal.eaux_interdites = _eaux
		animal.position = to_local(p)
		add_child(animal)
		if not animal.problemes.is_empty():
			animal.free()
			return null
		return animal
	return null


func _retirer_groupe(groupe: Dictionary) -> void:
	for animal in _par_groupe.get(groupe, []):
		if is_instance_valid(animal):
			animaux.erase(animal)
			animal.free()
	_par_groupe[groupe] = []
