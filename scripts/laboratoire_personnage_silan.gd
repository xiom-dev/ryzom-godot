extends Node3D
# Scene de validation des deplacements, sans remplacement du joueur de Silan.
var personnage: CharacterBody3D
var pause := false
var _temps_aide := 0.0


func _ready() -> void:
	_boite("SolPhysique", Vector3(0, -0.106, 0), Vector3(36, 0.2, 36), false)
	_boite("Obstacle", Vector3(0, 1, -5), Vector3(3, 2, 0.6))
	for cote in [-1, 1]:
		_boite("BordX", Vector3(cote*17.8, 1, 0), Vector3(0.4, 2, 36))
		_boite("BordZ", Vector3(0, 1, cote*17.8), Vector3(36, 2, 0.4))
	personnage = load("res://scripts/personnage_mobile_silan.gd").new()
	personnage.name = "Zorai"
	personnage.position.y = 0.3
	personnage.camera = $Vue
	$IleDepart.add_child(personnage)
	$Vue.cadrer(personnage)
	$Vue.distance = 6.0
	_actualiser_vue()
	_aide()


func _boite(nom: String, centre: Vector3, taille: Vector3, visible_ici := true) -> void:
	var corps := StaticBody3D.new()
	corps.name = nom
	corps.position = centre
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	if visible_ici:
		var mesh := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = taille
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.48, 0.42, 0.32)
		cube.material = mat
		mesh.mesh = cube
		corps.add_child(mesh)
	add_child(corps)


func _actualiser_vue() -> void:
	$Vue.centre = personnage.global_position+Vector3(0, 1.0, 0)
	$Vue._actualiser()


func _process(delta: float) -> void:
	_actualiser_vue()
	_temps_aide -= delta
	if _temps_aide <= 0:
		_temps_aide = 0.15
		_aide()


func _aide() -> void:
	$Aide/Texte.text = ("Zoraï natif · %s · %.2f m/s%s\n\n" % [personnage.lecteur.current_animation,
			personnage.vitesse_reelle, " (pause)" if pause else ""]
			+ "ZQSD / WASD / flèches : se déplacer · Maj : courir\n"
			+ "Clic + souris : tourner la caméra · Molette : zoom · R : recadrer\n"
			+ "Espace : pause · Retour arrière : revenir au départ\n\n"
			+ "F6 : reflets " + ("activés\n" if personnage.reflets.actif else "désactivés\n")
			+ "Laboratoire : capsule provisoire, déplacements au sol uniquement.\n"
			+ "Assets Ryzom : Nevrax / Winch Gate Properties — CC BY-SA 3.0")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			pause = not pause
			personnage.pauser(pause)
		elif event.keycode == KEY_BACKSPACE:
			personnage.reinitialiser()
		else:
			return
		_aide()
		get_viewport().set_input_as_handled()
