extends SceneTree
# Trois allures sur le vrai joueur, sans charger toute la carte.
var echecs := 0

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func attendre(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func verrouillage(presse: bool, repetition := false) -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_CAPSLOCK
	touche.pressed = presse
	touche.echo = repetition
	root.push_input(touche)

func basculer_marche() -> void:
	verrouillage(true)
	verrouillage(false)

func _suite() -> void:
	verifier(InputMap.has_action("marcher"), "Action de marche absente")
	var verrouillage_present := false
	for evenement in InputMap.action_get_events("marcher"):
		if evenement is InputEventKey and evenement.physical_keycode == KEY_CAPSLOCK:
			verrouillage_present = true
	verifier(verrouillage_present, "Verr. Maj n'est pas associe a la marche")
	var sol := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(100, 0.2, 100)
	collision.shape = boite
	sol.position.y = -0.1
	sol.add_child(collision)
	root.add_child(sol)
	var joueur = load("res://scenes/joueur.tscn").instantiate()
	root.add_child(joueur)
	var apparence = load("res://scripts/apparence_zorai_silan.gd").new()
	apparence.name = "ApparenceZorai"
	apparence.joueur = joueur
	joueur.add_child(apparence)
	var vitesse_trot: float = joueur.vitesse_marche
	var vitesse_marche: float = joueur.vitesse_marche_lente
	var vitesse_course: float = joueur.vitesse_course
	await attendre(20)
	verifier(not joueur.marche_active, "Marche imposee au demarrage")
	Input.action_press("avancer")
	await attendre(30)
	verifier(absf(joueur.velocity.length()-vitesse_trot) < 0.02, "Petit trot modifie")
	verrouillage(true)
	verifier(joueur.marche_active, "Appui Verr. Maj sans activation")
	verrouillage(true, true)
	verifier(joueur.marche_active, "La repetition du clavier desactive la marche")
	verrouillage(false)
	verifier(joueur.marche_active, "La marche se desactive au relachement")
	await attendre(30)
	verifier(absf(joueur.velocity.length()-vitesse_marche) < 0.02 and joueur.modele.animation.current_animation == "marche", "Marche absente du prototype")
	verifier(apparence.basculer(), "Activation du zorai impossible")
	await attendre(15)
	verifier(apparence.affiche and apparence.lecteur.current_animation == "marche", "Animation de marche native absente")
	verifier(joueur.marche_active and absf(apparence.vitesse_reelle-vitesse_marche) < 0.02 and absf(apparence.lecteur.speed_scale-vitesse_marche/float(apparence.fiche.animations.marche.vitesse_m_s)) < 0.01, "Vitesse ou cadence native de marche incorrecte")
	Input.action_press("courir")
	var endurance: float = joueur.endurance
	await attendre(20)
	verifier(absf(apparence.vitesse_reelle-vitesse_marche) < 0.02 and not joueur._court(), "Maj prend le dessus sur la marche")
	verifier(joueur.endurance >= endurance, "La marche consomme l'endurance de course")
	basculer_marche()
	verifier(not joueur.marche_active, "Second appui sans retour au petit trot")
	await attendre(30)
	verifier(absf(apparence.vitesse_reelle-vitesse_course) < 0.02 and apparence.lecteur.current_animation == "course", "Course perdue en desactivant la marche")
	Input.action_release("courir")
	await attendre(20)
	verifier(absf(apparence.vitesse_reelle-vitesse_trot) < 0.02, "Petit trot non retabli")
	basculer_marche()
	Input.action_press("droite")
	await attendre(25)
	verifier(absf(apparence.vitesse_reelle-vitesse_marche) < 0.02 and apparence.lecteur.current_animation == "marche", "Diagonale de marche trop rapide ou sans animation")
	Input.action_release("droite")
	await attendre(10)
	var mur := StaticBody3D.new()
	var collision_mur := CollisionShape3D.new()
	var boite_mur := BoxShape3D.new()
	boite_mur.size = Vector3(3, 3, 0.3)
	collision_mur.shape = boite_mur
	mur.add_child(collision_mur)
	mur.position = joueur.position+Vector3(0, 1, -1.5)
	root.add_child(mur)
	await attendre(60)
	verifier(apparence.vitesse_reelle < 0.025 and apparence.lecteur.current_animation == "repos", "La marche continue contre un mur")
	Input.action_press("courir")
	joueur.nage = true
	verifier(joueur._court(), "Le verrouillage de marche ralentit la nage rapide")
	joueur.nage = false
	joueur.monte = true
	verifier(joueur._court(), "Le verrouillage de marche ralentit la monture")
	joueur.monte = false
	joueur.vol = true
	verifier(joueur._court(), "Le verrouillage de marche ralentit le vol")
	for action in ["avancer", "droite", "marcher", "courir"]:
		Input.action_release(action)
	joueur.free()
	mur.free()
	sol.free()
	print("ESSAI MARCHE SILAN : Verr. Maj, appui/relachement/repetition, deux bascules, prototype/zorai, allures conservees, cadence, priorite, endurance, diagonale, mur, nage et monture ; %d echecs" % echecs)
	quit(echecs)
