extends Node3D
# Terrain d'essai separe ; ces obstacles et coordonnees ne sont pas Silan.
var yubo: CharacterBody3D
var pause := false
var repere: MeshInstance3D
var yubos: Array[CharacterBody3D] = []
var selection := 0
var _debut_clic := Vector2.ZERO
var _clic_en_cours := false
var _commande_sol := false
var _temps_aide := 0.0


func _ready() -> void:
	_obstacle("SolPhysique", Vector3(0, -0.1, 0), Vector3(12, 0.2, 12), false)
	_obstacle("Obstacle", Vector3(1.5, 0.4, 0.8), Vector3(0.7, 0.8, 1.8))
	_obstacle("ObstacleBas", Vector3(-1.5, 0.25, -1.2), Vector3(1.2, 0.5, 0.7))
	for cote in [-1, 1]:
		_obstacle("BordX", Vector3(cote*5.8, 0.4, 0), Vector3(0.2, 0.8, 12))
		_obstacle("BordZ", Vector3(0, 0.4, cote*5.8), Vector3(12, 0.8, 0.2))
	var modele := load("res://scenes/yubo_silan.tscn") as PackedScene
	var positions := [Vector3.ZERO, Vector3(-2.2, 0, 1.8), Vector3(2.2, 0, -1.8)]
	for i in positions.size():
		var animal: CharacterBody3D = modele.instantiate()
		animal.name = "Yubo%d" % (i+1)
		animal.nom_affiche = "Yubo %d" % (i+1)
		animal.graine = 1847+i*173
		animal.position = positions[i]
		$IleDepart.add_child(animal)
		yubos.append(animal)
	repere = MeshInstance3D.new()
	var cercle := CylinderMesh.new()
	cercle.top_radius = 0.12
	cercle.bottom_radius = 0.12
	cercle.height = 0.015
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.8, 0.12)
	cercle.material = mat
	repere.mesh = cercle
	add_child(repere)
	selectionner(0)


func _obstacle(nom: String, centre: Vector3, taille: Vector3, visible_ici := true) -> void:
	var corps := StaticBody3D.new()
	corps.name = nom
	corps.position = centre
	if nom == "SolPhysique":
		corps.collision_layer = 1 | 4
	var collision := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	collision.shape = boite
	corps.add_child(collision)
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


func _process(delta: float) -> void:
	if yubo == null:
		return
	$Vue.centre = yubo.global_position+Vector3(0, 0.3, 0)
	$Vue._actualiser()
	repere.position = Vector3(yubo.cible.x, 0.015, yubo.cible.z)
	repere.visible = yubo.etat in [yubo.Etat.MARCHE, yubo.Etat.COURSE]
	_temps_aide -= delta
	if _temps_aide <= 0:
		_temps_aide = 0.15
		_aide()


func selectionner(numero: int) -> void:
	if yubos.is_empty():
		return
	selection = posmod(numero, yubos.size())
	yubo = yubos[selection]
	for animal in yubos:
		animal.cibler(animal == yubo)
	$Vue.cadrer(yubo)
	_aide()


func reinitialiser_groupe() -> void:
	for animal in yubos:
		animal.autonome = true
		animal.reinitialiser()
	selectionner(0)


func _selectionner_a(pixel: Vector2) -> bool:
	var depart: Vector3 = $Vue.project_ray_origin(pixel)
	var direction: Vector3 = $Vue.project_ray_normal(pixel)
	var requete := PhysicsRayQueryParameters3D.create(depart, depart+direction*100.0, 2)
	var contact := get_world_3d().direct_space_state.intersect_ray(requete)
	if contact.is_empty():
		return false
	var numero := yubos.find(contact.collider)
	if numero < 0:
		return false
	selectionner(numero)
	return true


func _pointer_destination(pixel: Vector2) -> bool:
	if pause or yubo == null:
		return false
	var depart: Vector3 = $Vue.project_ray_origin(pixel)
	var direction: Vector3 = $Vue.project_ray_normal(pixel)
	# Le sol est sur la couche 3 ; les boites ne sont pas des destinations.
	var requete := PhysicsRayQueryParameters3D.create(depart, depart+direction*200.0, 4)
	var contact := get_world_3d().direct_space_state.intersect_ray(requete)
	if contact.is_empty():
		return false
	yubo.autonome = false
	yubo.marcher_vers(contact.position)
	_aide()
	return true


func _aide() -> void:
	if yubo == null:
		return
	var etat: String = ["Repos", "Marche", "Course", "Geste"][yubo.etat]
	$Aide/Texte.text = ("%s · %d / %d\n%s · %.2f m/s%s\n%s\n" % [yubo.nom_affiche,
			selection+1, yubos.size(), etat, yubo.vitesse_reelle, " (pause)" if pause else "", yubo.raison_arret]
			+ "Clic sur un Yubo / Tab : sélectionner · Maj + clic au sol : destination\n"
			+ "A : promenade automatique " + ("activée" if yubo.autonome else "désactivée") + "\n"
			+ "1 : arrêt · 2 : marcher · 3 : fuir · G : promenade du groupe\n"
			+ "4 : aboiement animé · 5 : réaction\n"
			+ "Retour arrière : remettre le groupe au départ\n"
			+ "Espace : pause · Clic + souris : tourner · Molette : zoom · R : recadrer\n"
			+ "Le point jaune indique la destination.\n"
			+ "Comportements de démonstration, hors de Silan.\n"
			+ "Assets Ryzom : Nevrax / Winch Gate Properties — CC BY-SA 3.0")


func _unhandled_input(event: InputEvent) -> void:
	if yubo == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_debut_clic = event.position
			_clic_en_cours = true
			_commande_sol = event.shift_pressed
		elif _clic_en_cours:
			_clic_en_cours = false
			if event.position.distance_to(_debut_clic) <= 5.0:
				var utilise := _pointer_destination(event.position) if _commande_sol else _selectionner_a(event.position)
				if utilise:
					get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if pause and event.keycode not in [KEY_SPACE, KEY_TAB]:
		return
	match event.keycode:
		KEY_TAB:
			selectionner(selection+(-1 if event.shift_pressed else 1))
		KEY_BACKSPACE:
			reinitialiser_groupe()
		KEY_G:
			var valeur: bool = not yubo.autonome
			for animal in yubos:
				animal.autonome = valeur
		KEY_A:
			yubo.autonome = not yubo.autonome
		KEY_1, KEY_KP_1:
			yubo.autonome = false
			yubo.arreter()
		KEY_2, KEY_KP_2:
			yubo.autonome = false
			var direction: Vector3 = yubo.origine-yubo.global_position
			if direction.length() < 0.5:
				direction = Vector3(0, 0, 1)
			yubo.marcher_vers(yubo.origine+direction.normalized()*yubo.rayon_promenade)
		KEY_3, KEY_KP_3:
			yubo.autonome = false
			var direction: Vector3 = yubo.origine-yubo.global_position
			if direction.length() < 0.5:
				direction = yubo.apparence.basis.z
			yubo.fuir_depuis(yubo.global_position-direction.normalized())
		KEY_4, KEY_KP_4:
			yubo.jouer_action(&"aboyer")
		KEY_5, KEY_KP_5:
			yubo.jouer_action(&"impact")
		KEY_SPACE:
			pause = not pause
			for animal in yubos:
				animal.pauser(pause)
		_:
			return
	_aide()
	get_viewport().set_input_as_handled()
