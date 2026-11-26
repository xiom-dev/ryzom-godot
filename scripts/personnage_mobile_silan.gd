extends CharacterBody3D
# Controleur de laboratoire : trois clips natifs, capsule provisoire.
# Le rebond reste dans le modele ; la physique deplace seulement la capsule.
const FICHE := "res://donnees/silan/personnage_reference.json"
const REFLETS := preload("res://scripts/reflets_camp_silan.gd")
var reflets := REFLETS.new(FICHE)
var camera: Camera3D
var lecteur: AnimationPlayer
var visuel: Node3D
var fiche: Dictionary
var vitesse_reelle := 0.0
var en_pause := false
var _clip: StringName = &""
var _gravite: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func _ready() -> void:
	fiche = JSON.parse_string(FileAccess.get_file_as_string(FICHE))
	visuel = Node3D.new()
	visuel.name = "PivotVisuel"
	add_child(visuel)
	visuel.add_child((load(fiche.scene) as PackedScene).instantiate())
	lecteur = visuel.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for nom: String in fiche.animations:
		lecteur.get_animation(nom).loop_mode = Animation.LOOP_LINEAR if fiche.animations[nom].get("boucle", true) else Animation.LOOP_NONE
	reflets.configuration = fiche.get("reflets", {})
	reflets.appliquer(visuel, fiche.scene)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 2.0
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = capsule
	collision.position.y = 1.0
	add_child(collision)
	floor_snap_length = 0.2
	_animer(&"repos")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		reflets.activer(not reflets.actif)
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if en_pause or lecteur == null or camera == null:
		return
	var entree := Input.get_vector("gauche", "droite", "avancer", "reculer")
	var avant := -camera.global_basis.z
	avant.y = 0
	avant = avant.normalized()
	var droite := camera.global_basis.x
	droite.y = 0
	var direction := (droite.normalized()*entree.x-avant*entree.y).limit_length()
	var allure := "course" if Input.is_action_pressed("courir") else "marche"
	var vitesse: float = fiche.animations[allure].vitesse_m_s
	velocity.x = move_toward(velocity.x, direction.x*vitesse, 16.0*delta)
	velocity.z = move_toward(velocity.z, direction.z*vitesse, 16.0*delta)
	if not is_on_floor():
		velocity.y -= _gravite*delta
	else:
		velocity.y = 0
	var depart := global_position
	move_and_slide()
	var deplacement := global_position-depart
	deplacement.y = 0
	vitesse_reelle = deplacement.length()/delta
	if vitesse_reelle < 0.025:
		_animer(&"repos")
	else:
		# L'avant des clips natifs est +Z dans Godot. Aucun pas chasse invente.
		visuel.rotation.y = atan2(deplacement.x, deplacement.z)
		var clip := &"course" if vitesse_reelle > float(fiche.animations.marche.vitesse_m_s)*1.25 else &"marche"
		_animer(clip)
		lecteur.speed_scale = vitesse_reelle/float(fiche.animations[str(clip)].vitesse_m_s)


func _animer(nom: StringName) -> void:
	if _clip != nom:
		_clip = nom
		visuel.position.y = float(fiche.inspection.rehaussements[str(nom)])
		lecteur.play(nom, 0.10)
		lecteur.advance(0)
	if nom == &"repos":
		lecteur.speed_scale = 1.0


func pauser(valeur: bool) -> void:
	en_pause = valeur
	if valeur:
		lecteur.pause()
	else:
		lecteur.play()


func reinitialiser() -> void:
	global_position = Vector3(0, 0.3, 0)
	velocity = Vector3.ZERO
	vitesse_reelle = 0
	visuel.rotation = Vector3.ZERO
	_clip = &""
	_animer(&"repos")
	pauser(en_pause)
