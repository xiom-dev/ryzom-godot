extends SceneTree
# Controle physique du groupe, pointage camera et protection d'un vrai bord.
var echecs := 0


func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)


func _initialize() -> void:
	call_deferred("_suite")


func attendre(images: int) -> void:
	for i in images:
		await physics_frame
		await process_frame


func touche(labo: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	labo._unhandled_input(event)


func _suite() -> void:
	var labo = load("res://scenes/silan_yubo_deplacements.tscn").instantiate()
	root.add_child(labo)
	if not labo.has_method("selectionner"):
		verifier(false, "Script du laboratoire invalide")
		labo.free()
		quit(echecs)
		return
	verifier(labo.yubos.size() == 3, "Trois Yubos d'essai attendus")
	for animal in labo.yubos:
		animal.autonome = false
		animal.arreter()
		verifier(animal.problemes.is_empty(), "Yubo incomplet")
	await attendre(5)
	verifier(labo.yubo == labo.yubos[0] and labo.yubo.anneau.visible, "Selection initiale absente")
	labo.selectionner(1)
	verifier(labo.yubo == labo.yubos[1] and not labo.yubos[0].anneau.visible and labo.yubo.anneau.visible, "Selection multiple incorrecte")
	var vue: Camera3D = labo.get_node("Vue")
	await attendre(1)
	verifier(labo._selectionner_a(vue.unproject_position(labo.yubo.global_position+Vector3.UP*0.32)), "Le clic camera ne retrouve pas le Yubo")
	var destination: Vector3 = labo.yubo.global_position+Vector3(-0.2, 0, 0.5)
	verifier(labo._pointer_destination(vue.unproject_position(destination)), "Le pointage du sol echoue")
	verifier(labo.yubo.cible.distance_to(destination) < 0.02 and not labo.yubo.autonome, "Destination pointee incorrecte")
	var avant: Vector3 = labo.yubo.position
	await attendre(25)
	verifier(labo.yubo.position.distance_to(avant) > 0.1, "Le Yubo selectionne ignore sa destination")
	var cible: Vector3 = labo.yubo.cible
	var souris := InputEventMouseButton.new()
	souris.button_index = MOUSE_BUTTON_LEFT
	souris.pressed = true
	souris.shift_pressed = true
	souris.position = Vector2(100, 100)
	labo._unhandled_input(souris)
	souris.position = Vector2(250, 250)
	souris.pressed = false
	labo._unhandled_input(souris)
	verifier(labo.yubo.cible.is_equal_approx(cible), "Un glisser de camera est pris pour un clic")
	for animal in labo.yubos:
		animal.marcher_vers(animal.origine+Vector3(0, 0, 1))
	await attendre(10)
	touche(labo, KEY_SPACE)
	var positions := []
	var temps := []
	for animal in labo.yubos:
		positions.append(animal.position)
		temps.append(animal.lecteur.current_animation_position)
	await attendre(25)
	for i in labo.yubos.size():
		verifier(labo.yubos[i].position.is_equal_approx(positions[i]), "Un Yubo bouge pendant la pause du groupe")
		verifier(is_equal_approx(labo.yubos[i].lecteur.current_animation_position, temps[i]), "Un Yubo reste anime pendant la pause")
	touche(labo, KEY_TAB)
	verifier(labo.selection == 2 and labo.pause, "Tab perturbe la pause")
	touche(labo, KEY_SPACE)
	await attendre(20)
	var deplaces := 0
	for i in labo.yubos.size():
		if labo.yubos[i].position.distance_to(positions[i]) > 0.05:
			deplaces += 1
	verifier(deplaces > 0, "Le groupe ne reprend pas ses mouvements")
	touche(labo, KEY_BACKSPACE)
	verifier(labo.selection == 0, "Remise a zero sans retour au premier Yubo")
	for animal in labo.yubos:
		verifier(animal.global_position.is_equal_approx(animal.origine) and animal.autonome, "Remise a zero du groupe incorrecte")
		verifier(animal.velocity.is_zero_approx(), "Vitesse conservee apres remise a zero")
	labo.free()
	await attendre(2)
	# Plateforme etroite : le Yubo ne doit ni sauter ni tomber vers la cible.
	var plateforme := StaticBody3D.new()
	plateforme.collision_layer = 5
	plateforme.position.y = -0.1
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(1, 0.2, 4)
	forme.shape = boite
	plateforme.add_child(forme)
	root.add_child(plateforme)
	var yubo = load("res://scenes/yubo_silan.tscn").instantiate()
	yubo.autonome = false
	root.add_child(yubo)
	await attendre(10)
	yubo.marcher_vers(Vector3(3, 0, 0))
	await attendre(100)
	verifier(yubo.position.x < 0.4 and absf(yubo.position.y) < 0.03, "Le Yubo tombe de la plateforme")
	verifier(yubo.is_on_floor() and yubo.etat == yubo.Etat.REPOS, "Pas d'arret au bord")
	verifier(yubo.raison_arret == "Bord ou pente trop forte", "Motif d'arret au bord absent")
	verifier(yubo.lecteur.current_animation == "repos", "Le Yubo marche dans le vide")
	yubo.free()
	plateforme.free()
	print("ESSAI INTERACTIONS YUBO : 3 animaux, selection, destination, glisser, pause, reset et bord ; %d echecs" % echecs)
	quit(echecs)
