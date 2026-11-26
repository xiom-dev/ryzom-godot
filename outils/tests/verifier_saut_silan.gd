extends SceneTree
# Mesures du vrai controleur sur sol plat, sans charger toute la carte.
const JEU := preload("res://scripts/jeu_silan.gd")
var echecs := 0
var joueur: CharacterBody3D
var apparence: Node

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

func mesurer(avancer: bool, courir: bool, impulsion: float) -> Dictionary:
	Input.action_release("avancer")
	Input.action_release("courir")
	Input.action_release("sauter")
	joueur.position = Vector3(0, 0.02, 0)
	joueur.velocity = Vector3.ZERO
	joueur.force_saut = impulsion
	await attendre(20)
	if avancer:
		Input.action_press("avancer")
	if courir:
		Input.action_press("courir")
	await attendre(30)
	var depart := joueur.position
	var hauteur := depart.y
	var images := 0
	var phase_max := 0.0
	Input.action_press("sauter")
	await attendre(1)
	Input.action_release("sauter")
	while images < 180:
		hauteur = maxf(hauteur, joueur.position.y)
		images += 1
		if apparence.actif:
			verifier(apparence.affiche, "Le zorai disparait pendant le saut")
			if not joueur.is_on_floor():
				verifier(apparence.lecteur.assigned_animation == &"saut", "Clip de saut perdu")
				phase_max = maxf(phase_max, apparence.lecteur.current_animation_position/apparence.lecteur.current_animation_length)
		if joueur.is_on_floor():
			break
		await attendre(1)
	verifier(images < 180, "Saut sans reception")
	if apparence.actif:
		verifier(phase_max > 0.98, "Le saut n'atteint plus sa pose haute")
	var distance := Vector2(joueur.position.x-depart.x, joueur.position.z-depart.z).length()
	return {"duree": images/float(Engine.physics_ticks_per_second), "hauteur": hauteur-depart.y, "distance": distance}

func _suite() -> void:
	var sol := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(100, 0.2, 100)
	collision.shape = boite
	sol.position.y = -0.1
	sol.add_child(collision)
	root.add_child(sol)
	joueur = load("res://scenes/joueur.tscn").instantiate()
	root.add_child(joueur)
	apparence = load("res://scripts/apparence_zorai_silan.gd").new()
	apparence.name = "ApparenceZorai"
	apparence.joueur = joueur
	joueur.add_child(apparence)
	await attendre(20)
	var ancien := await mesurer(true, true, joueur.force_saut)
	Input.action_release("avancer")
	Input.action_release("courir")
	verifier(apparence.basculer(), "Activation native impossible")
	var repos := await mesurer(false, false, JEU.IMPULSION_SAUT)
	var marche := await mesurer(true, false, JEU.IMPULSION_SAUT)
	var course := await mesurer(true, true, JEU.IMPULSION_SAUT)
	verifier(repos.distance < 0.01, "Le saut sur place ajoute une translation")
	verifier(course.duree >= 0.6 and course.duree <= 0.75, "Duree du saut encore trop longue")
	verifier(course.hauteur >= 0.5 and course.hauteur <= 0.65, "Hauteur du saut inattendue")
	verifier(marche.distance > 1.8 and marche.distance < 2.3, "Portee du saut en marche inattendue")
	verifier(course.distance > 4.8 and course.distance < 5.8 and course.distance < ancien.distance*0.7, "Portee du saut en course insuffisamment reduite")
	# Au sommet, les poses voisines doivent rester proches de la pose haute.
	# Le changement lineaire de sens ecarte trop vite les jambes de cette pose.
	Input.action_release("avancer")
	Input.action_release("courir")
	joueur.set_physics_process(false)
	for vitesse in [0.2, -0.2]:
		joueur.velocity.y = vitesse
		apparence._animer_saut()
		verifier(apparence.lecteur.current_animation_position/apparence.lecteur.current_animation_length > 0.99, "Inversion trop brusque des poses au sommet")
	joueur.velocity.y = -10.0
	apparence._animer_saut()
	verifier(is_zero_approx(apparence.lecteur.current_animation_position), "Une chute longue rejoue le saut")
	verifier(joueur.vitesse_marche == 3.0 and joueur.vitesse_course == 8.0 and joueur.vitesse_nage == 3.0, "Les vitesses ont change")
	joueur.free()
	sol.free()
	print("SAUT SILAN : ancien course %.2f s / %.2f m ; nouveau %.2f s / %.2f m de haut ; marche %.2f m, course %.2f m ; %d echecs" % [ancien.duree, ancien.distance, course.duree, course.hauteur, marche.distance, course.distance, echecs])
	quit(echecs)
