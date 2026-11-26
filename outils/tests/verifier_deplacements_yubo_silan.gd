extends SceneTree
# Simulation physique reelle : vitesses, arrivee, obstacle, promenade et pause.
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


func sol() -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.position.y = -0.1
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(20, 0.2, 20)
	forme.shape = boite
	corps.add_child(forme)
	root.add_child(corps)
	return corps


func _suite() -> void:
	var terrain := sol()
	var scene := load("res://scenes/yubo_silan.tscn") as PackedScene
	if scene == null:
		verifier(false, "Scene du Yubo mobile absente")
		quit(echecs)
		return
	var yubo = scene.instantiate()
	yubo.autonome = false
	root.add_child(yubo)
	verifier(yubo.problemes.is_empty(), "Initialisation du Yubo incorrecte")
	await attendre(20)
	verifier(yubo.is_on_floor() and absf(yubo.position.y) < 0.02, "Yubo non pose sur le sol")
	verifier(yubo.lecteur.current_animation == "repos", "Repos initial incorrect")
	verifier(absf(yubo.vitesse_marche-1.43) < 0.001, "Vitesse native de marche perdue")
	verifier(absf(yubo.vitesse_course-4.597993) < 0.001, "Vitesse native de course perdue")
	yubo.marcher_vers(Vector3(0, 0, 2))
	await attendre(30)
	verifier(yubo.position.z > 0.35 and yubo.position.z < 1.0, "Marche sans deplacement attendu")
	verifier(yubo.lecteur.current_animation == "marche", "Animation de marche absente")
	verifier(absf(yubo.vitesse_reelle-yubo.vitesse_marche) < 0.01, "Vitesse de marche incorrecte")
	verifier(absf(yubo.lecteur.speed_scale-yubo.vitesse_reelle/yubo.vitesse_marche) < 0.001, "Cadence de marche desynchronisee")
	await attendre(120)
	verifier(yubo.position.distance_to(Vector3(0, 0, 2)) < 0.08, "Destination de marche depassee")
	verifier(yubo.etat == yubo.Etat.REPOS and yubo.lecteur.current_animation == "repos", "Pas de repos a l'arrivee")
	yubo.marcher_vers(Vector3(0, 0, -3), true)
	await attendre(45)
	verifier(yubo.lecteur.current_animation == "course", "Animation de course absente")
	verifier(absf(yubo.vitesse_reelle-yubo.vitesse_course) < 0.02, "Vitesse de course incorrecte")
	verifier(yubo.apparence.basis.z.dot(Vector3(0, 0, -1)) > 0.99, "Yubo tourne a l'envers")
	await attendre(120)
	verifier(yubo.position.distance_to(Vector3(0, 0, -3)) < 0.08, "Destination de course depassee")
	verifier(yubo.etat == yubo.Etat.REPOS, "Course non terminee")
	yubo.position = Vector3.ZERO
	yubo.arreter()
	await attendre(3)
	yubo.fuir_depuis(Vector3(0, 0, -1))
	verifier(yubo.etat == yubo.Etat.COURSE and yubo.cible.z > 0, "Fuite dirigee vers le danger")
	verifier(Vector2(yubo.cible.x, yubo.cible.z).length() <= yubo.rayon_promenade+0.001, "Cible de fuite hors territoire")
	yubo.arreter()
	# Un mur bloque effectivement le CharacterBody et provoque l'arret.
	var mur := StaticBody3D.new()
	mur.position = Vector3(1, 0.75, 0)
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(0.2, 1.5, 3)
	forme.shape = boite
	mur.add_child(forme)
	root.add_child(mur)
	await attendre(3)
	yubo.marcher_vers(Vector3(3, 0, 0))
	await attendre(150)
	verifier(yubo.position.x < 0.65 and yubo.position.x > 0.3, "Yubo traverse le mur")
	verifier(yubo.etat == yubo.Etat.REPOS and yubo.lecteur.current_animation == "repos", "Yubo pousse indefiniment contre le mur")
	mur.free()
	yubo.free()
	# Promenade autonome : alternance et maintien dans le territoire.
	var promeneur = scene.instantiate()
	root.add_child(promeneur)
	var observe := {}
	for i in 900:
		await attendre(1)
		observe[promeneur.etat] = true
		if Vector2(promeneur.position.x, promeneur.position.z).length() > promeneur.rayon_promenade+0.08:
			verifier(false, "Promenade sortie du territoire")
			break
	verifier(observe.has(promeneur.Etat.REPOS) and observe.has(promeneur.Etat.MARCHE), "Promenade autonome inactive")
	verifier(promeneur.is_on_floor(), "Yubo tombe a travers le sol pendant la promenade")
	promeneur.free()
	terrain.free()
	# Scene visible : commandes et pause complete (physique + animations).
	var labo = load("res://scenes/silan_yubo_deplacements.tscn").instantiate()
	root.add_child(labo)
	if not labo.has_method("_unhandled_input"):
		verifier(false, "Script du laboratoire invalide")
		labo.free()
		quit(echecs)
		return
	await attendre(3)
	var touche := InputEventKey.new()
	touche.pressed = true
	touche.keycode = KEY_2
	labo._unhandled_input(touche)
	await attendre(20)
	verifier(not labo.yubo.autonome and labo.yubo.lecteur.current_animation == "marche", "Commande de marche incorrecte")
	touche.keycode = KEY_SPACE
	labo._unhandled_input(touche)
	var position: Vector3 = labo.yubo.position
	var temps: float = labo.yubo.lecteur.current_animation_position
	await attendre(20)
	verifier(labo.pause and labo.yubo.position.is_equal_approx(position), "Pause de la physique incorrecte")
	verifier(is_equal_approx(labo.yubo.lecteur.current_animation_position, temps), "Pause des animations incorrecte")
	labo._unhandled_input(touche)
	await attendre(10)
	verifier(not labo.pause and not labo.yubo.position.is_equal_approx(position), "Reprise du mouvement incorrecte")
	touche.keycode = KEY_3
	labo._unhandled_input(touche)
	await attendre(10)
	verifier(labo.yubo.etat == labo.yubo.Etat.COURSE, "Commande de fuite incorrecte")
	labo.free()
	print("ESSAI DEPLACEMENTS YUBO : sol, marche, course, arrivees, fuite, obstacle, promenade, pause ; %d echecs" % echecs)
	quit(echecs)
