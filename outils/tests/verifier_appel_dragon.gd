extends SceneTree
var echecs := 0
var distance_bouche := INF
var capture := {}
var erreur_longueur := 0.0
var erreur_echelle := 0.0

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

func relever(geste: Node, natif: bool) -> void:
	if not geste.pret:
		return
	var sk: Skeleton3D = geste.sk
	var originales := {}
	for i: int in geste.bras:
		var pose: Array = geste.poses_sans_geste[i]
		var locale := Transform3D(Basis(pose[1]).scaled(pose[2]), pose[0])
		var parent := sk.get_bone_parent(i)
		originales[i] = locale if parent < 0 else (originales.get(parent, sk.get_bone_global_pose(parent))*locale)
		erreur_echelle = maxf(erreur_echelle, sk.get_bone_pose_scale(i).distance_to(pose[2]))
	for paire in [[geste.os.epaule, geste.os.coude], [geste.os.coude, geste.os.main]]:
		var avant: float = originales[paire[0]].origin.distance_to(originales[paire[1]].origin)
		var apres := sk.get_bone_global_pose(paire[0]).origin.distance_to(sk.get_bone_global_pose(paire[1]).origin)
		erreur_longueur = maxf(erreur_longueur, absf(apres-avant))
	if geste.poids < 0.999:
		return
	var bout := (sk.get_bone_global_pose(geste.os.bout_index).origin+sk.get_bone_global_pose(geste.os.bout_majeur).origin)*0.5
	var bouche: Vector3 = sk.get_bone_global_pose(geste.os.tete)*geste.bouche_locale
	distance_bouche = bout.distance_to(bouche)
	if natif:
		for i in sk.get_bone_count():
			var t := sk.global_transform*sk.get_bone_global_pose(i)
			capture[sk.get_bone_name(i)] = [t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x,
				t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
				t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z, 0, 0, 0, 1]

func _suite() -> void:
	Engine.set_meta("sons", true)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = Vector3(200, 0.2, 200)
	forme.shape = volume
	sol.position.y = -0.1
	sol.add_child(forme)
	root.add_child(sol)
	var joueur = load("res://scenes/joueur.tscn").instantiate()
	root.add_child(joueur)
	joueur.sac.tenir("")
	var dragon = load("res://scenes/oiseau.tscn").instantiate()
	root.add_child(dragon)
	joueur.oiseau = dragon
	var natif = load("res://scripts/apparence_zorai_silan.gd").new()
	natif.name = "ApparenceZorai"
	natif.joueur = joueur
	joueur.add_child(natif)
	await attendre(10)
	var appel = joueur.appel_dragon
	verifier(appel.son != null and appel.son.stream.get_length() > 0.9, "Sifflement absent ou trop court")
	verifier(appel.son.stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "Le sifflet boucle")
	for utiliser_natif in [false, true]:
		if utiliser_natif:
			natif.basculer()
			await attendre(3)
		dragon.etat = dragon.Etat.ABSENT
		dragon.visible = false
		var nombre: int = appel.appels
		distance_bouche = INF
		joueur._touche_oiseau()
		joueur._touche_oiseau()
		await attendre(2)
		verifier(appel.geste != null and appel.geste.pret, "Le rig du personnage ne permet pas le sifflement")
		if appel.geste != null:
			var geste: Node = appel.geste
			geste.modification_processed.connect(func(): relever(geste, utiliser_natif))
		verifier(dragon.etat == dragon.Etat.ABSENT and not appel.son_joue, "Le dragon reagit avant le geste et le son")
		await attendre(32)
		verifier(appel.son_joue and appel.son.playing and appel.appels == nombre+1, "Sifflement non joue une seule fois au contact de la bouche")
		verifier(distance_bouche < 0.035, "Les doigts n'arrivent pas a la bouche : %.4f m" % distance_bouche)
		verifier(natif.affiche if utiliser_natif else joueur.modele.visible, "Le personnage change pendant le sifflement")
		joueur._touche_oiseau()
		verifier(appel.appels == nombre+1, "F repete double l'appel en cours")
		var images := 34
		while dragon.etat != dragon.Etat.POSE and images < 420:
			await attendre(1)
			images += 1
		print("APPEL DRAGON : avatar natif=%s, arrivee=%.2f s, distance doigts/bouche=%.4f m" % [utiliser_natif, images/60.0, distance_bouche])
		verifier(dragon.est_pose() and images < 330, "Le dragon n'arrive pas plus vite")
		verifier(appel.temps < 0.0 and not appel.geste.active, "Le geste persiste apres l'appel")
		var sk: Skeleton3D = appel.geste.sk
		verifier(sk.get_bone_global_pose(appel.geste.os.main).origin.distance_to(sk.get_bone_global_pose(appel.geste.os.tete).origin) > 0.5, "La main reste a la bouche apres l'appel")
	# F pres du dragon monte/descend sans siffler.
	var nombre: int = appel.appels
	joueur._touche_oiseau()
	await attendre(3)
	verifier(joueur.monte and appel.temps < 0.0 and appel.appels == nombre, "Monter declenche un sifflement")
	joueur._touche_oiseau()
	await attendre(3)
	verifier(not joueur.monte and appel.appels == nombre, "Descendre declenche un sifflement")
	# Dans l'eau aucun appel, et mains occupees : son sans geste sur l'arme.
	joueur.nage = true
	verifier(not appel.appeler(), "Appel autorise en nage")
	joueur.nage = false
	dragon.position = Vector3(20, 0, 0)
	joueur.sac.tenir("Épée de bois-fer")
	joueur._touche_oiseau()
	await attendre(35)
	verifier(appel.appels == nombre+1 and not appel.geste.active, "L'arme est portee a la bouche pendant le sifflement")
	# Un repos en pause n'ecrit plus les poses : le geste doit restaurer
	# lui-meme tous ses os, meme apres plusieurs cycles et interruptions.
	await attendre(90)
	joueur.sac.tenir("")
	await attendre(3)
	joueur.set_physics_process(false)
	natif.set_physics_process(false)
	natif.lecteur.play("repos")
	natif.lecteur.advance(0)
	natif.lecteur.pause()
	await attendre(2)
	var sk: Skeleton3D = natif.squelette
	var reference := []
	for i in sk.get_bone_count():
		reference.append([sk.get_bone_pose_position(i), sk.get_bone_pose_rotation(i), sk.get_bone_pose_scale(i)])
	var geste: Node = appel.geste
	for repetition in 3:
		for poids in [0.05, 0.25, 0.5, 0.75, 1.0, 0.75, 0.5, 0.25, 0.05]:
			geste.poids = poids
			geste.active = true
			await attendre(2)
		geste.arreter()
		await attendre(3)
		for i in sk.get_bone_count():
			verifier(sk.get_bone_pose_position(i).distance_to(reference[i][0]) < 0.00001, "Position d'os non restauree apres sifflement")
			verifier(sk.get_bone_pose_rotation(i).angle_to(reference[i][1]) < 0.001, "Rotation d'os non restauree apres sifflement")
			verifier(sk.get_bone_pose_scale(i).distance_to(reference[i][2]) < 0.00001, "Echelle d'os non restauree apres sifflement")
	verifier(erreur_longueur < 0.001, "Le bras change de longueur pendant le fondu : %.4f m" % erreur_longueur)
	verifier(erreur_echelle < 0.00001, "Le sifflement change les echelles du rig")
	# La fin du geste fonctionne aussi si le joueur passe en vue libre :
	# la pause du controleur ne doit pas suspendre le minuteur du sifflet.
	dragon.etat = dragon.Etat.POSE
	verifier(appel.appeler(), "Nouvel appel impossible pour le controle en pause")
	await attendre(40)
	verifier(appel.son_joue and appel.geste.active, "Le sifflement n'avance pas en vue libre")
	await attendre(75)
	verifier(appel.temps < 0 and not appel.geste.active, "Le bras reste bloque quand le controleur est en pause")
	for i in sk.get_bone_count():
		verifier(sk.get_bone_pose_position(i).distance_to(reference[i][0]) < 0.00001, "Le minuteur ne restaure pas la position des os")
		verifier(sk.get_bone_pose_rotation(i).angle_to(reference[i][1]) < 0.001, "Le minuteur ne restaure pas la rotation des os")
		verifier(sk.get_bone_pose_scale(i).distance_to(reference[i][2]) < 0.00001, "Le minuteur ne restaure pas l'echelle des os")
	if "--capturer-sifflement" in OS.get_cmdline_user_args():
		var f := FileAccess.open("/tmp/ryzom-sifflement-pose.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(capture))
	appel.son.stop()
	if dragon.bruit_ailes != null:
		dragon.bruit_ailes.stop()
	joueur.free()
	if is_instance_valid(dragon):
		dragon.free()
	sol.free()
	await attendre(3)
	print("APPEL DRAGON : son, doigts, deux avatars, longueurs/echelles preservees, retour apres 3 cycles, interruptions et pause ; %d echecs" % echecs)
	quit(echecs)
