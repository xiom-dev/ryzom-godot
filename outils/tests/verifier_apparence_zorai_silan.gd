extends SceneTree
# Le vrai controleur et la carte gardent leurs etats pendant la bascule F11.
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


func direction_native(apparence: Node, joueur: CharacterBody3D, nom: String) -> void:
	var source: Array = apparence.fiche.animations[nom].deplacement_horizontal_nel
	var direction: Vector3 = apparence.visuel.global_basis*Vector3(source[0], 0, -source[1])
	var trajet := joueur.get_position_delta()
	trajet.y = 0
	verifier(direction.normalized().dot(trajet.normalized()) > 0.99, "Sens natif inverse : " + nom)
	verifier(absf(apparence.lecteur.speed_scale-apparence.vitesse_reelle/float(apparence.fiche.animations[nom].vitesse_m_s)) < 0.001, "Cadence incorrecte : " + nom)


func basculer_marche() -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_CAPSLOCK
	touche.pressed = true
	root.push_input(touche)
	var relachement := touche.duplicate() as InputEventKey
	relachement.pressed = false
	root.push_input(relachement)


func _suite() -> void:
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(50, 0.2, 50)
	forme.shape = boite
	sol.position.y = -0.1
	sol.add_child(forme)
	root.add_child(sol)
	var joueur = load("res://scenes/joueur.tscn").instantiate()
	joueur.force_saut = load("res://scripts/jeu_silan.gd").IMPULSION_SAUT
	root.add_child(joueur)
	var apparence = load("res://scripts/apparence_zorai_silan.gd").new()
	apparence.name = "ApparenceZorai"
	apparence.joueur = joueur
	joueur.add_child(apparence)
	await attendre(30)
	var capsule = joueur.get_node("Collision").shape
	var vitesses_depart := [joueur.vitesse_marche, joueur.vitesse_marche_lente, joueur.vitesse_course, joueur.vitesse_nage, joueur.vitesse_nage_rapide]
	var inventaire: String = JSON.stringify(joueur.sac.cases)
	var arme_depart: String = joueur.sac.en_main
	var qualite_depart: int = joueur.sac.en_main_qualite
	verifier(not apparence.actif and apparence.lecteur == null and joueur.modele.visible, "Chargement natif impose au demarrage")
	verifier(apparence.basculer() and apparence.affiche and not joueur.modele.visible, "Bascule native impossible au repos")
	verifier(joueur.sac.en_main.is_empty() and inventaire == JSON.stringify(joueur.sac.cases), "L'arme de depart n'est pas rangee sans toucher aux objets")
	verifier(apparence.lecteur.current_animation == "repos", "Repos natif absent")
	Input.action_press("avancer")
	basculer_marche()
	await attendre(30)
	verifier(apparence.affiche and apparence.lecteur.current_animation == "marche" and absf(apparence.vitesse_reelle-1.667) < 0.02, "Vraie marche native inaccessible sur Silan")
	direction_native(apparence, joueur, "marche")
	basculer_marche()
	await attendre(30)
	verifier(apparence.affiche and apparence.vitesse_reelle > 2.9, "Le vrai controleur ne deplace pas le zorai")
	verifier(apparence.visuel.global_basis.z.dot(Vector3(0, 0, -1)) > 0.99, "Orientation native inversee")
	verifier(absf(apparence.lecteur.speed_scale-apparence.vitesse_reelle/float(apparence.fiche.animations.course.vitesse_m_s)) < 0.001, "Cadence native non adaptee au controleur")
	Input.action_press("courir")
	await attendre(20)
	verifier(apparence.affiche and apparence.vitesse_reelle > 7.8, "Course du vrai controleur perturbee")
	Input.action_release("courir")
	Input.action_release("avancer")
	await attendre(20)
	Input.action_press("sauter")
	await attendre(5)
	Input.action_release("sauter")
	verifier(not joueur.is_on_floor() and apparence.affiche and not joueur.modele.visible and apparence.lecteur.assigned_animation == "saut", "Le prototype reapparait au saut")
	verifier(is_equal_approx(apparence.visuel.position.y, float(apparence.fiche.inspection.rehaussements.repos)), "Un rehaussement artificiel s'ajoute au saut physique")
	var sk := apparence.visuel.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var pied := sk.find_bone("Bip01 L Foot")
	var hauteur_min := INF
	var hauteur_max := -INF
	var images_vol := 0
	var reception_vue := false
	var phase_precedente := -1.0
	var phase_max := 0.0
	for i in 110:
		await attendre(1)
		verifier(apparence.affiche and not joueur.modele.visible, "Le zorai disparait pendant le saut ou sa reception")
		if not joueur.is_on_floor():
			images_vol += 1
			var phase: float = apparence.lecteur.current_animation_position/apparence.lecteur.current_animation_length
			verifier(phase >= 0.0 and phase <= 1.0, "Pose du saut hors du clip natif")
			if phase_precedente >= 0.0:
				verifier(phase >= phase_precedente-0.025 if joueur.velocity.y > 0.2 else (phase <= phase_precedente+0.025 if joueur.velocity.y < -0.2 else true), "Sens de lecture du saut incoherent avec sa trajectoire")
			phase_precedente = phase
			phase_max = maxf(phase_max, phase)
			sk.force_update_all_bone_transforms()
			hauteur_min = minf(hauteur_min, sk.get_bone_global_pose(pied).origin.y)
			hauteur_max = maxf(hauteur_max, sk.get_bone_global_pose(pied).origin.y)
		elif joueur.modele.reception > 0:
			reception_vue = true
	verifier(images_vol > 20 and phase_max > 0.98 and hauteur_max-hauteur_min > 0.15, "Jambes du zorai non animees en vol")
	verifier(reception_vue and apparence.lecteur.current_animation == "repos", "Reception et retour au repos natifs incorrects")
	# Une chute longue conserve la pose etendue, sans recommencer le saut.
	joueur.position.y += 5.0
	await attendre(45)
	verifier(not joueur.is_on_floor() and apparence.affiche and apparence.lecteur.assigned_animation == "saut", "Chute avec reapparition du prototype")
	verifier(is_zero_approx(apparence.lecteur.current_animation_position), "La pose boucle pendant une chute longue")
	await attendre(90)
	verifier(apparence.affiche and joueur.is_on_floor(), "Zorai perdu apres chute")
	Input.action_press("gauche")
	await attendre(20)
	verifier(apparence.affiche and not joueur.modele.visible and apparence.lecteur.current_animation == "pas_gauche", "Pas gauche sans animation native")
	direction_native(apparence, joueur, "pas_gauche")
	verifier(apparence.visuel.global_basis.z.dot(joueur._devant()) > 0.99, "Le zorai se tourne au lieu de faire un pas chasse")
	Input.action_release("gauche")
	Input.action_press("droite")
	await attendre(20)
	verifier(apparence.affiche and apparence.lecteur.current_animation == "pas_droite", "Pas droit sans animation native")
	direction_native(apparence, joueur, "pas_droite")
	# Un mur lateral doit arreter a la fois le corps et le cycle de pas.
	var mur := StaticBody3D.new()
	var collision_mur := CollisionShape3D.new()
	var volume_mur := BoxShape3D.new()
	volume_mur.size = Vector3(0.3, 2, 3)
	collision_mur.shape = volume_mur
	mur.add_child(collision_mur)
	mur.position = joueur.position+Vector3(1, 1, 0)
	root.add_child(mur)
	await attendre(60)
	verifier(apparence.affiche and apparence.vitesse_reelle < 0.025 and apparence.lecteur.current_animation == "repos", "Pas chasses qui continuent contre un mur")
	Input.action_release("droite")
	mur.free()
	Input.action_press("reculer")
	await attendre(20)
	verifier(apparence.affiche and not joueur.modele.visible and apparence.lecteur.current_animation == "marche_arriere", "Marche arriere sans modele natif")
	direction_native(apparence, joueur, "marche_arriere")
	verifier(apparence.visuel.global_basis.z.dot(joueur._devant()) > 0.99, "Le zorai tourne le dos en reculant")
	Input.action_press("courir")
	await attendre(20)
	verifier(absf(apparence.vitesse_reelle-1.62) < 0.02 and absf(apparence.lecteur.speed_scale-1.0) < 0.01, "Maj accelere artificiellement la marche arriere native")
	Input.action_press("gauche")
	await attendre(20)
	verifier(apparence.lecteur.current_animation == "marche_arriere", "Diagonale arriere sans son clip natif")
	direction_native(apparence, joueur, "marche_arriere")
	Input.action_release("gauche")
	Input.action_release("reculer")
	Input.action_release("courir")
	await attendre(20)
	# Vrai volume d'eau et vraie physique : entree, quatre clips, pause et sortie.
	var zone := Eau.new()
	zone.position.y = 3.0
	var volume_eau := CollisionShape3D.new()
	var boite_eau := BoxShape3D.new()
	boite_eau.size = Vector3(100, 20, 100)
	volume_eau.shape = boite_eau
	volume_eau.position.y = -10.0
	zone.add_child(volume_eau)
	var surface_eau := MeshInstance3D.new()
	surface_eau.name = "Surface"
	zone.add_child(surface_eau)
	root.add_child(zone)
	zone.set_process(false)
	joueur.position = Vector3(0, 1.8, 0)
	joueur.velocity = Vector3.ZERO
	await attendre(30)
	verifier(joueur.eau == zone and joueur.nage and apparence.affiche and not joueur.modele.visible, "Entree dans l'eau sans zorai natif")
	verifier(apparence.lecteur.current_animation == "nage_repos" and is_zero_approx(apparence.visuel.position.y), "Repos dans l'eau avec calage terrestre")
	Input.action_press("avancer")
	await attendre(40)
	verifier(apparence.affiche and apparence.lecteur.current_animation == "nage_avant" and apparence.vitesse_reelle > 2.9, "Nage avant native absente")
	direction_native(apparence, joueur, "nage_avant")
	sk.force_update_all_bone_transforms()
	var position_tete := sk.get_bone_global_pose(sk.find_bone("Bip01 Head")).origin
	var position_bassin := sk.get_bone_global_pose(sk.find_bone("Bip01 Pelvis")).origin
	verifier(absf(position_tete.y-position_bassin.y) < 0.4, "L'inclinaison native de nage est perdue")
	Input.action_press("courir")
	await attendre(30)
	verifier(apparence.lecteur.current_animation == "nage_rapide" and apparence.vitesse_reelle > 4.9, "Nage rapide native absente")
	direction_native(apparence, joueur, "nage_rapide")
	Input.action_release("avancer")
	Input.action_release("courir")
	Input.action_press("reculer")
	# Inverser 5 m/s en -3 m/s prend plus d'une seconde dans l'eau.
	await attendre(120)
	verifier(apparence.lecteur.current_animation == "nage_arriere" and apparence.vitesse_reelle > 2.9, "Nage arriere native absente : %s, %.3f m/s, vitesse %s" % [apparence.lecteur.current_animation, apparence.vitesse_reelle, joueur.velocity])
	direction_native(apparence, joueur, "nage_arriere")
	Input.action_release("reculer")
	Input.action_press("droite")
	await attendre(60)
	verifier(apparence.lecteur.current_animation == "nage_avant", "Nage laterale sans clip avant")
	direction_native(apparence, joueur, "nage_avant")
	Input.action_release("droite")
	await attendre(40)
	verifier(apparence.lecteur.current_animation == "nage_repos", "Arret dans l'eau sans repos natif")
	Input.action_press("plonger")
	await attendre(15)
	verifier(joueur.velocity.y < -1.0 and apparence.affiche and apparence.lecteur.current_animation == "nage_repos", "Plongee verticale avec disparition du zorai")
	Input.action_release("plonger")
	joueur.set_physics_process(false)
	await attendre(2)
	var instant_nage: float = apparence.lecteur.current_animation_position
	await attendre(12)
	verifier(not apparence.lecteur.is_playing() and is_equal_approx(instant_nage, apparence.lecteur.current_animation_position), "Animation de nage non suspendue")
	joueur.set_physics_process(true)
	await attendre(3)
	verifier(apparence.lecteur.is_playing() and apparence.affiche, "Nage native non reprise")
	apparence.basculer()
	verifier(not apparence.affiche and joueur.modele.visible and joueur.nage, "Retour au prototype dans l'eau incorrect")
	apparence.basculer()
	verifier(apparence.affiche and joueur.nage and is_zero_approx(apparence.visuel.position.y), "Reactivation du zorai dans l'eau incorrecte")
	joueur.sortir_eau(zone)
	zone.free()
	joueur.position = Vector3(0, 0.05, 0)
	joueur.velocity = Vector3.ZERO
	await attendre(40)
	verifier(not joueur.nage and joueur.is_on_floor() and apparence.affiche and apparence.lecteur.current_animation == "repos", "Sortie d'eau sans retour au repos terrestre")
	verifier(is_equal_approx(apparence.visuel.position.y, float(apparence.fiche.inspection.rehaussements.repos)), "Calage terrestre perdu apres la nage")
	# Vraie monture : conserver le Zorai sur le dos anime, au sol et en vol.
	joueur.set_physics_process(false)
	var dragon = load("res://scenes/oiseau.tscn").instantiate()
	root.add_child(dragon)
	dragon.set_physics_process(false)
	joueur.oiseau = dragon
	joueur._monter_sur_l_oiseau()
	for animation in ["idle", "vol", "plane"]:
		joueur.vol = animation != "idle"
		for instant in [0.0, 0.37, 1.1]:
			dragon.animation.play(animation)
			dragon.animation.seek(instant, true)
			dragon.assiette.rotation = Vector3(0.2, 0, -0.3)
			joueur.corps.rotation = dragon.assiette.rotation
			joueur.caler_sur_le_dos()
			apparence.actualiser(1.0/60.0)
			apparence.lecteur.seek(instant, true)
			apparence._caler_cavalier()
			verifier(apparence.affiche and not joueur.modele.visible and apparence.lecteur.assigned_animation == "selle", "Le Zorai disparait sur le dragon : "+animation)
			var bassin = sk.to_global(sk.get_bone_global_pose(sk.find_bone("Bip01 Pelvis")).origin)
			verifier(joueur.corps.to_local(bassin).distance_to(apparence.BASSIN_SELLE) < 0.002, "Le bassin quitte la selle : "+animation)
			verifier(joueur.corps.position.distance_to(dragon.siege(joueur.ASSIS)) < 0.002, "Le cavalier ne suit pas le dos anime")
			var pied_gauche = sk.to_global(sk.get_bone_global_pose(sk.find_bone("Bip01 L Foot")).origin)
			var pied_droit = sk.to_global(sk.get_bone_global_pose(sk.find_bone("Bip01 R Foot")).origin)
			verifier(pied_gauche.distance_to(pied_droit) > 0.6 and pied_gauche.y < bassin.y and pied_droit.y < bassin.y, "Les jambes ne sont pas en selle")
	verifier(not apparence.lecteur.is_playing(), "Le cavalier n'est pas suspendu en vue libre")
	apparence.basculer()
	verifier(joueur.modele.visible and not apparence.affiche, "F11 ne montre pas le prototype en vol")
	apparence.basculer()
	verifier(apparence.affiche and not joueur.modele.visible, "F11 ne retablit pas le Zorai en vol")
	joueur.vol = false
	joueur._descendre_de_l_oiseau()
	dragon.free()
	joueur.oiseau = null
	joueur.position = Vector3(0, 0.05, 0)
	joueur.velocity = Vector3.ZERO
	joueur.corps.rotation = Vector3.ZERO
	joueur.set_physics_process(true)
	await attendre(30)
	verifier(apparence.affiche and apparence.visuel.get_parent() == joueur and apparence.lecteur.current_animation == "repos", "La descente ne retablit pas le Zorai a pied")
	verifier(is_equal_approx(apparence.visuel.position.y, float(apparence.fiche.inspection.rehaussements.repos)), "Le calage de selle persiste apres la descente")
	joueur.modele.action("frappe", 0.3)
	await attendre(3)
	verifier(not apparence.affiche and apparence.raison == "action", "Geste du prototype masque")
	await attendre(30)
	joueur.sac.tenir("Épée de bois-fer")
	await attendre(3)
	verifier(not apparence.affiche and apparence.raison == "équipement" and joueur.modele.visible, "Equipement masque par le modele natif")
	joueur.sac.tenir("")
	await attendre(3)
	verifier(apparence.affiche, "Zorai non retabli mains nues")
	joueur.set_physics_process(false)
	await attendre(2)
	var instant: float = apparence.lecteur.current_animation_position
	await attendre(12)
	verifier(not apparence.lecteur.is_playing() and is_equal_approx(instant, apparence.lecteur.current_animation_position), "Animation non suspendue avec le controleur")
	joueur.set_physics_process(true)
	await attendre(4)
	verifier(apparence.lecteur.is_playing(), "Animation non reprise avec le controleur")
	apparence.basculer()
	verifier(not apparence.actif and not apparence.visuel.visible and joueur.modele.visible, "Prototype non restaure")
	verifier(capsule == joueur.get_node("Collision").shape and vitesses_depart == [joueur.vitesse_marche, joueur.vitesse_marche_lente, joueur.vitesse_course, joueur.vitesse_nage, joueur.vitesse_nage_rapide], "Physique ou vitesses modifiees par l'apparence")
	verifier(inventaire == JSON.stringify(joueur.sac.cases) and joueur.sac.en_main == arme_depart and joueur.sac.en_main_qualite == qualite_depart, "Arme et qualite non restaurees apres l'essai")
	Input.action_press("reculer")
	Input.action_press("courir")
	await attendre(20)
	verifier(Vector2(joueur.velocity.x, joueur.velocity.z).length() > 7.8, "La limite native de recul affecte encore le prototype apres F11")
	Input.action_release("reculer")
	Input.action_release("courir")
	await attendre(20)
	# Une nouvelle selection dans le sac reste prioritaire sur l'arme rangee.
	apparence.basculer()
	joueur.sac.tenir("Bâton de sève", 10)
	apparence.basculer()
	verifier(joueur.sac.en_main == "Bâton de sève", "La bascule ecrase une arme choisie pendant l'essai")
	# Ne pas restaurer un objet retire de l'inventaire pendant l'essai.
	apparence.basculer()
	for i in joueur.sac.cases.size():
		if joueur.sac.cases[i] != null and joueur.sac.cases[i].nom == "Bâton de sève":
			joueur.sac.retirer(i)
			break
	apparence.basculer()
	verifier(joueur.sac.en_main.is_empty(), "Une arme retiree du sac est recreee au retour")
	joueur.free()
	sol.free()
	# Integration : evenement F11 dans la vraie carte, et F2 pendant l'essai.
	var monde = load("res://scenes/silan_jeu.tscn").instantiate()
	root.add_child(monde)
	await attendre(35)
	verifier(monde.apparence_zorai != null and monde.apparence_zorai.actif and monde.apparence_zorai.affiche and not monde.joueur.modele.visible, "Le zorai n'est pas le personnage par defaut sur Silan")
	verifier(monde.joueur.sac.en_main.is_empty(), "L'arme de depart n'est pas rangee au lancement du zorai")
	var touche := InputEventKey.new()
	touche.pressed = true
	touche.keycode = KEY_F11
	root.push_input(touche)
	await attendre(2)
	verifier(not monde.apparence_zorai.actif and monde.joueur.modele.visible, "F11 ne quitte pas le zorai initial")
	# F6 sur le prototype doit etre conserve au retour du zorai.
	touche.keycode = KEY_F6
	root.push_input(touche)
	await attendre(2)
	verifier(not monde.reflets_village.actif and not monde.apparence_zorai.reflets.actif, "F6 oublie le zorai avant son chargement")
	touche.keycode = KEY_F11
	root.push_input(touche)
	await attendre(3)
	verifier(monde.joueur.sac.en_main.is_empty(), "F11 ne range pas l'arme de depart")
	verifier(monde.apparence_zorai.affiche and not monde.joueur.modele.visible, "F11 ne montre pas le zorai sur Silan")
	verifier(monde.apparence_zorai.reflets.surfaces.size() == 9, "Reflets du zorai absents sur Silan")
	for s: Dictionary in monde.apparence_zorai.reflets.surfaces:
		verifier(is_zero_approx(s.materiau.get_shader_parameter("intensite_reflet")), "F11 reactive un reflet desactive")
	touche.keycode = KEY_F6
	root.push_input(touche)
	await attendre(2)
	verifier(monde.reflets_village.actif and monde.apparence_zorai.reflets.actif, "F6 ne reactive pas les deux lots")
	for s: Dictionary in monde.apparence_zorai.reflets.surfaces:
		verifier(is_equal_approx(s.materiau.get_shader_parameter("intensite_reflet"), 1.0), "F6 ne reactive pas les surfaces du zorai")
	var camera: Camera3D = monde.joueur.camera
	verifier(camera.current and monde.joueur.is_on_floor(), "Camera ou physique perdues sur Silan")
	touche.keycode = KEY_F2
	root.push_input(touche)
	await attendre(3)
	verifier(monde.camera_libre.current and not monde.apparence_zorai.lecteur.is_playing(), "F2 ne suspend pas le zorai")
	root.push_input(touche)
	await attendre(3)
	verifier(camera.current and monde.apparence_zorai.lecteur.is_playing(), "F2 ne reprend pas le zorai")
	touche.keycode = KEY_F11
	root.push_input(touche)
	await attendre(3)
	verifier(not monde.apparence_zorai.actif and monde.joueur.modele.visible, "F11 ne restaure pas le prototype sur Silan")
	verifier(monde.joueur.sac.en_main == "Épée de bois-fer" and monde.joueur.sac.en_main_qualite == 10, "Arme de depart perdue sur Silan")
	# F11 doit aussi fonctionner quand on selectionne le modele en vue aerienne.
	touche.keycode = KEY_F2
	root.push_input(touche)
	await attendre(3)
	touche.keycode = KEY_F11
	root.push_input(touche)
	await attendre(3)
	verifier(monde.apparence_zorai.affiche and not monde.joueur.modele.visible and not monde.apparence_zorai.lecteur.is_playing(), "Selection du zorai ignoree pendant F2")
	touche.keycode = KEY_F2
	root.push_input(touche)
	await attendre(3)
	verifier(monde.apparence_zorai.lecteur.is_playing(), "Zorai selectionne en vue aerienne non repris")
	verifier(not monde.get_node("RepereExploration").actif, "Le test touche la sauvegarde utilisateur")
	monde.free()
	print("ESSAI APPARENCE ZORAI : F11, controleur reel, cadence, saut, chute, reception, pas gauche/droit, mur lateral, recul et diagonale natifs, nage, monture, geste, equipement, F2, F6 avant/apres chargement, camera et etats conserves ; %d echecs" % echecs)
	quit(echecs)
