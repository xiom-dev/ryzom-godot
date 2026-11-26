extends SceneTree
var echecs := 0

class JoueurEssai:
	extends CharacterBody3D
	var camera: Camera3D
	var camera_tournee := false
	signal message(texte: String)

class MondeEssai:
	extends Node3D
	var joueur: CharacterBody3D
	var faune_essai: Node3D

class FauneEssai:
	extends Node3D
	var animaux: Array[CharacterBody3D] = []


func verifier(ok: bool, message: String) -> void:
	if not ok:
		echecs += 1
		push_error(message)


func attendre(n := 3) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _initialize() -> void:
	call_deferred("_suite")


func touche(ciblage: Node, code: Key, inverse := false) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	event.shift_pressed = inverse
	ciblage._unhandled_input(event)


func clic(ciblage: Node, pixel: Vector2, glisser := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = pixel
	event.pressed = true
	ciblage._unhandled_input(event)
	if glisser:
		var mouvement := InputEventMouseMotion.new()
		mouvement.relative = Vector2(20, 0)
		ciblage._unhandled_input(mouvement)
		mouvement.relative = Vector2(-20, 0)
		ciblage._unhandled_input(mouvement)
	event.pressed = false
	ciblage._unhandled_input(event)


func _suite() -> void:
	var monde := MondeEssai.new()
	root.add_child(monde)
	var joueur := JoueurEssai.new()
	monde.joueur = joueur
	monde.add_child(joueur)
	joueur.position = Vector3(0, 0, 6)
	var camera := Camera3D.new()
	monde.add_child(camera)
	camera.position = Vector3(0, 3, 8)
	camera.look_at(Vector3(0, 0.35, 0))
	camera.make_current()
	joueur.camera = camera
	var groupe := FauneEssai.new()
	monde.faune_essai = groupe
	monde.add_child(groupe)
	for position in [Vector3.ZERO, Vector3(-2, 0, -1), Vector3(2, 0, -2)]:
		var animal = load("res://scenes/yubo_silan.tscn").instantiate()
		animal.position = position
		animal.autonome = false
		groupe.add_child(animal)
		animal.set_physics_process(false)
		groupe.animaux.append(animal)
	var ciblage = load("res://scripts/ciblage_silan.gd").new()
	ciblage.monde = monde
	monde.add_child(ciblage)
	await attendre()
	verifier(not ciblage.panneau.visible and ciblage.cible == null, "Une cible est imposee au demarrage")
	touche(ciblage, KEY_TAB)
	verifier(ciblage.cible == groupe.animaux[0] and groupe.animaux[0].anneau.visible, "Tab ne choisit pas le Yubo visible le plus proche")
	verifier(ciblage.panneau.visible and ciblage.texte.text.contains("Repos") and ciblage.texte.text.contains("6.0 m"), "Fiche de cible incomplete")
	touche(ciblage, KEY_TAB)
	verifier(ciblage.cible == groupe.animaux[1] and not groupe.animaux[0].anneau.visible, "Tab ne passe pas au suivant")
	touche(ciblage, KEY_TAB, true)
	verifier(ciblage.cible == groupe.animaux[0], "Maj Tab ne revient pas au precedent")
	var pixel := camera.unproject_position(groupe.animaux[2].global_position+Vector3.UP*0.35)
	clic(ciblage, pixel)
	verifier(ciblage.cible == groupe.animaux[2], "Le clic ne retrouve pas le Yubo")
	var autre := camera.unproject_position(groupe.animaux[0].global_position+Vector3.UP*0.35)
	clic(ciblage, autre, true)
	verifier(ciblage.cible == groupe.animaux[2], "Un aller-retour de souris devient un clic")
	joueur.camera_tournee = true
	clic(ciblage, autre)
	verifier(ciblage.cible == groupe.animaux[2], "La rotation de camera change la cible")
	joueur.camera_tournee = false
	touche(ciblage, KEY_ESCAPE)
	verifier(ciblage.cible == null and not ciblage.panneau.visible and not groupe.animaux[2].anneau.visible, "Echap ne libere pas la cible")
	# Un mur intercepte les clics ET la selection au clavier.
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = Vector3(1, 4, 1)
	forme.shape = volume
	mur.add_child(forme)
	mur.position = Vector3(0, 1.7, 4)
	monde.add_child(mur)
	await attendre()
	ciblage.pointer(autre)
	verifier(ciblage.cible == null, "Le clic traverse un mur")
	touche(ciblage, KEY_TAB)
	verifier(ciblage.cible != groupe.animaux[0], "Tab cible a travers un mur")
	mur.free()
	# Hors portee, vue aerienne et retrait de F10 nettoient la selection.
	ciblage.selectionner(groupe.animaux[0])
	joueur.position.z = 40
	await attendre()
	verifier(ciblage.cible == null and not ciblage.panneau.visible, "Cible conservee hors portee")
	joueur.position.z = 6
	ciblage.selectionner(groupe.animaux[0])
	var aerienne := Camera3D.new()
	monde.add_child(aerienne)
	aerienne.make_current()
	await attendre()
	verifier(ciblage.cible == null, "Cible conservee en vue aerienne")
	touche(ciblage, KEY_TAB)
	verifier(ciblage.cible == null, "Tab intervient en vue aerienne")
	camera.make_current()
	ciblage.selectionner(groupe.animaux[0])
	groupe.animaux[0].free()
	groupe.animaux.remove_at(0)
	await attendre()
	verifier(not is_instance_valid(ciblage.cible) and not ciblage.panneau.visible, "Fiche conservee apres suppression de la creature")
	monde.faune_essai = null
	groupe.free()
	touche(ciblage, KEY_TAB)
	verifier(ciblage.cible == null, "Selection possible sans animaux")
	monde.free()
	print("ESSAI CIBLAGE SILAN : clic, Tab, retour, portee, occultation, glisser et nettoyage ; %d echecs" % echecs)
	quit(echecs)
