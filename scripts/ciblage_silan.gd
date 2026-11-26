extends CanvasLayer
# Selection des creatures d'essai, independante du combat du prototype.
const PORTEE := 30.0
var monde: Node3D
var cible: CharacterBody3D
var panneau: PanelContainer
var texte: Label
var _debut := Vector2.ZERO
var _clic := false
var _glisse := 0.0
var _rafraichir := 0.0


func _ready() -> void:
	layer = 6
	panneau = PanelContainer.new()
	panneau.name = "FicheCible"
	panneau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.03, 0.04, 0.05, 0.9)
	fond.set_content_margin_all(10)
	fond.set_corner_radius_all(5)
	panneau.add_theme_stylebox_override("panel", fond)
	texte = Label.new()
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texte.add_theme_font_size_override("font_size", 17)
	panneau.add_child(texte)
	add_child(panneau)
	panneau.hide()


func _animaux() -> Array[CharacterBody3D]:
	var liste: Array[CharacterBody3D] = []
	if is_instance_valid(monde.faune_essai):
		for animal in monde.faune_essai.animaux:
			if is_instance_valid(animal):
				liste.append(animal)
	if is_instance_valid(monde.populations):
		for animal in monde.populations.animaux:
			if is_instance_valid(animal):
				liste.append(animal)
	return liste


func _active() -> bool:
	return is_instance_valid(monde.joueur) and monde.joueur.camera.current


func _visible(animal: CharacterBody3D) -> bool:
	if monde.joueur.global_position.distance_to(animal.global_position) > PORTEE:
		return false
	var camera: Camera3D = monde.joueur.camera
	var collision: CollisionShape3D = animal.get_node("Collision")
	var point := animal.global_position+Vector3.UP*collision.position.y
	if camera.is_position_behind(point):
		return false
	if not get_viewport().get_visible_rect().has_point(camera.unproject_position(point)):
		return false
	var requete := PhysicsRayQueryParameters3D.create(camera.global_position, point, 1 | 2 | 4 | 8)
	requete.exclude = [monde.joueur.get_rid()]
	var contact := monde.get_world_3d().direct_space_state.intersect_ray(requete)
	return not contact.is_empty() and contact.collider == animal


func selectionner(animal: CharacterBody3D) -> void:
	if is_instance_valid(cible):
		cible.cibler(false)
	cible = animal
	if is_instance_valid(cible):
		cible.cibler(true)
	_actualiser()


func suivante(inverse := false) -> void:
	var liste: Array[CharacterBody3D] = []
	for animal in _animaux():
		if _visible(animal):
			liste.append(animal)
	liste.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
		return monde.joueur.global_position.distance_squared_to(a.global_position) < monde.joueur.global_position.distance_squared_to(b.global_position))
	if liste.is_empty():
		selectionner(null)
		monde.joueur.message.emit("Aucun animal d'essai visible à portée · F10 pour les afficher")
		return
	var index := liste.find(cible)
	if index < 0:
		index = liste.size()-1 if inverse else 0
	else:
		index = posmod(index+(-1 if inverse else 1), liste.size())
	selectionner(liste[index])


func pointer(pixel: Vector2) -> void:
	var camera: Camera3D = monde.joueur.camera
	var depart := camera.project_ray_origin(pixel)
	var requete := PhysicsRayQueryParameters3D.create(depart, depart+camera.project_ray_normal(pixel)*100.0, 1 | 2 | 4 | 8)
	requete.exclude = [monde.joueur.get_rid()]
	var contact := monde.get_world_3d().direct_space_state.intersect_ray(requete)
	var animal: CharacterBody3D = null
	if not contact.is_empty() and contact.collider is CharacterBody3D and contact.collider in _animaux():
		var trouve := contact.collider as CharacterBody3D
		if monde.joueur.global_position.distance_to(trouve.global_position) <= PORTEE:
			animal = trouve
	selectionner(animal)


func _actualiser() -> void:
	if not is_instance_valid(cible) or not _active():
		panneau.hide()
		return
	var distance: float = monde.joueur.global_position.distance_to(cible.global_position)
	var activite: String = cible.activite_affichee()
	texte.text = "%s · %.1f m\n%s\nTab / Maj + Tab : changer · Échap : quitter\nAnimal temporaire — position d'essai" % [cible.nom_affiche, distance, activite]
	panneau.reset_size()
	var taille := get_viewport().get_visible_rect().size
	panneau.position = Vector2(maxf(16, (taille.x-panneau.size.x)*0.5), maxf(16, taille.y-panneau.size.y-20))
	panneau.show()


func _process(delta: float) -> void:
	if is_instance_valid(cible):
		if not _active() or cible not in _animaux() or monde.joueur.global_position.distance_to(cible.global_position) > PORTEE:
			selectionner(null)
	else:
		cible = null
		panneau.hide()
	_rafraichir -= delta
	if _rafraichir <= 0:
		_rafraichir = 0.15
		_actualiser()


func _unhandled_input(event: InputEvent) -> void:
	if not _active():
		_clic = false
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			suivante(event.shift_pressed)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			selectionner(null)
		# Echap reste disponible pour fermer l'inventaire.
	elif event is InputEventMouseMotion and _clic:
		_glisse += event.relative.length()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_clic = false
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_clic = not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
				_debut = event.position
				_glisse = 0.0
			else:
				if _clic and _glisse < 6.0 and _debut.distance_to(event.position) < 6.0 and not monde.joueur.camera_tournee and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
					pointer(event.position)
				_clic = false
		# Laisser le joueur liberer la souris et continuer a tourner sa camera.
