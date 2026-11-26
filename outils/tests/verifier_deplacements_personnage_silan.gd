extends SceneTree
# Entrees reelles et physique du laboratoire, cadence basee sur le trajet natif.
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


func _suite() -> void:
	var labo = load("res://scenes/silan_personnage_deplacements.tscn").instantiate()
	root.add_child(labo)
	var acteur = labo.personnage
	labo.get_node("Vue").cap = 0.0
	await attendre(25)
	verifier(acteur.is_on_floor() and absf(acteur.position.y+0.006) < 0.02, "Zorai non pose sur le plancher")
	verifier(acteur.lecteur.current_animation == "repos", "Repos initial absent")
	verifier(absf(float(acteur.fiche.animations.marche.vitesse_m_s)-1.667) < 0.002, "Vitesse native de marche perdue")
	verifier(absf(float(acteur.fiche.animations.course.vitesse_m_s)-6.0) < 0.002, "Vitesse native de course perdue")
	Input.action_press("avancer")
	await attendre(60)
	verifier(acteur.position.z < -1.4 and acteur.position.z > -1.9, "Marche au clavier sans avance physique attendue")
	verifier(acteur.lecteur.current_animation == "marche", "Animation de marche absente")
	verifier(absf(acteur.vitesse_reelle-1.667) < 0.02, "Vitesse de marche incorrecte")
	verifier(acteur.visuel.basis.z.dot(Vector3(0, 0, -1)) > 0.99, "Personnage oriente a l'envers")
	Input.action_press("courir")
	await attendre(25)
	verifier(acteur.lecteur.current_animation == "course", "Course au clavier absente")
	verifier(absf(acteur.vitesse_reelle-6.0) < 0.02, "Vitesse de course incorrecte")
	verifier(absf(acteur.lecteur.speed_scale-acteur.vitesse_reelle/6.0) < 0.001, "Cadence de course desynchronisee")
	await attendre(90)
	verifier(acteur.position.z > -4.36 and acteur.position.z < -4.30, "Le personnage traverse le mur")
	verifier(acteur.vitesse_reelle < 0.025 and acteur.lecteur.current_animation == "repos", "Pattes qui courent sur place contre le mur")
	Input.action_release("avancer")
	Input.action_release("courir")
	acteur.reinitialiser()
	await attendre(20)
	Input.action_press("avancer")
	Input.action_press("droite")
	await attendre(25)
	verifier(absf(acteur.vitesse_reelle-1.667) < 0.02, "Diagonale plus rapide que la marche")
	verifier(acteur.position.x > 0.2 and acteur.position.z < -0.2, "Entree diagonale ignoree")
	var touche := InputEventKey.new()
	touche.pressed = true
	touche.keycode = KEY_SPACE
	labo._unhandled_input(touche)
	var position: Vector3 = acteur.global_position
	var instant: float = acteur.lecteur.current_animation_position
	await attendre(20)
	verifier(acteur.en_pause and acteur.global_position.is_equal_approx(position), "Pause de la physique incorrecte")
	verifier(is_equal_approx(acteur.lecteur.current_animation_position, instant), "Pause de l'animation incorrecte")
	labo._unhandled_input(touche)
	await attendre(10)
	verifier(not acteur.en_pause and not acteur.global_position.is_equal_approx(position), "Reprise du mouvement incorrecte")
	Input.action_release("avancer")
	Input.action_release("droite")
	await attendre(15)
	verifier(acteur.lecteur.current_animation == "repos", "Pas de retour au repos apres relachement")
	acteur.reinitialiser()
	acteur.position.x = 17.0
	Input.action_press("droite")
	Input.action_press("courir")
	await attendre(90)
	verifier(acteur.position.x < 17.26 and acteur.is_on_floor(), "Sortie du terrain d'essai")
	Input.action_release("droite")
	Input.action_release("courir")
	touche.keycode = KEY_BACKSPACE
	labo._unhandled_input(touche)
	await attendre(20)
	verifier(Vector2(acteur.position.x, acteur.position.z).length() < 0.001 and acteur.lecteur.current_animation == "repos", "Reinitialisation incorrecte")
	labo.free()
	print("ESSAI DEPLACEMENTS ZORAI : clavier, sol, marche, course, cadence, orientation, mur, diagonale, pause, reprise, bord et remise a zero ; %d echecs" % echecs)
	quit(echecs)
