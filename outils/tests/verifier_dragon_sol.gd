extends SceneTree
var echecs := 0
var poses := {}
var matrices := {}
var phase_pose := 0.0
var poses_locales := {}
var ecart_selle_max := 0.0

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

func relever(dragon: Node3D) -> void:
	phase_pose = dragon.animation_sol.phase
	poses.clear()
	poses_locales.clear()
	matrices.clear()
	for i in dragon.squelette.get_bone_count():
		var nom: String = dragon.squelette.get_bone_name(i)
		var t: Transform3D = dragon.squelette.global_transform*dragon.squelette.get_bone_global_pose(i)
		poses[nom] = t.origin
		poses_locales[nom] = dragon.to_local(t.origin)
		matrices[nom] = [t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x,
			t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
			t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z, 0, 0, 0, 1]
	if dragon.etat == dragon.Etat.MONTE:
		var cible: Vector3 = poses.Bone002_02+dragon.assiette.global_basis*Vector3.UP*(dragon.DOS_SUR_OS+dragon.joueur.ASSIS)
		ecart_selle_max = maxf(ecart_selle_max, cible.distance_to(dragon.joueur.corps.global_position))

func _suite() -> void:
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
	var dragon = load("res://scenes/oiseau.tscn").instantiate()
	root.add_child(dragon)
	dragon.visible = true
	joueur.oiseau = dragon
	dragon.animation_sol.modification_processed.connect(func(): relever(dragon))
	await attendre(6)
	joueur._monter_sur_l_oiseau()
	await attendre(45)
	verifier(dragon.animation_sol.repli > 0.99 and dragon.animation.current_animation == "idle", "Ailes non repliees au repos")
	verifier(not poses.is_empty(), "Le modificateur de squelette ne s'execute pas")
	if poses.is_empty():
		quit(1)
		return
	var largeur: float = absf(poses.Bone058_020.x-poses.Bone097_033.x)
	print("DRAGON SOL : largeur des bouts repliee ", largeur)
	# Repli detendu demande par Ludo : assez ouvert pour decoller les
	# membranes du corps, tout en restant bien plus etroit que le vol.
	verifier(largeur > 2.5 and largeur < 3.2, "Le repli est ecrase ou les ailes restent deployees")
	for noms in [["Bone063_017", "Bone058_020", "Bone059_024", "Bone061_028"],
		["Bone090_00", "Bone097_033", "Bone094_037", "Bone098_041"]]:
		var poignet: Vector3 = poses[noms[0]]
		verifier(absf(poignet.x-poses.Bone003_03.x) > 0.85 and poignet.y-poses.Bone003_03.y > 0.25, "Le poignet replie est plaque contre le thorax")
		var haut: float = maxf(poses[noms[1]].y, maxf(poses[noms[2]].y, poses[noms[3]].y))
		var bas: float = minf(poses[noms[1]].y, minf(poses[noms[2]].y, poses[noms[3]].y))
		verifier(haut-bas > 0.20, "L'eventail de l'aile repliee est aplati")
	var repos: Dictionary = matrices.duplicate(true)
	var coups: int = dragon.coups_d_aile
	# Les poses de marche doivent suivre le trajet reel, meme a reculons.
	Input.action_press("avancer")
	var precedente := Vector3.INF
	var appuis := 0
	var derive := 0.0
	var levee := 0.0
	var minimum := Vector4(INF, INF, INF, INF)
	var maximum := Vector4(-INF, -INF, -INF, -INF)
	var pas_marche_min := INF
	var pas_marche_max := -INF
	for i in 130:
		await attendre(1)
		var phase: float = phase_pose
		var pied: Vector3 = poses.Bone033_068
		levee = maxf(levee, pied.y-0.173)
		if i > 25:
			pas_marche_min = minf(pas_marche_min, poses_locales.Bone033_068.z)
			pas_marche_max = maxf(pas_marche_max, poses_locales.Bone033_068.z)
			var corps := Vector4(poses_locales.Bone001_01.x,
				poses_locales.Bone003_03.x-poses_locales.Bone001_01.x,
				poses_locales.Bone029_044.z-poses_locales.Bone003_03.z,
				poses_locales.Bone026_086.x-poses_locales.Bone001_01.x)
			minimum = minimum.min(corps)
			maximum = maximum.max(corps)
		if i > 25 and phase > 0.08 and phase < 0.54 and precedente.is_finite():
			derive = maxf(derive, absf(pied.z-precedente.z))
			appuis += 1
		precedente = pied if phase > 0.08 and phase < 0.54 else Vector3.INF
	verifier(appuis > 15 and derive < 0.015, "Le pied glisse pendant l'appui : %.4f m" % derive)
	verifier(levee > 0.12, "La patte ne se leve pas pour avancer")
	var amplitudes := maximum-minimum
	print("DRAGON MARCHE : amplitudes bassin / thorax / bras / queue ", amplitudes)
	verifier(amplitudes.x > 0.04 and amplitudes.y > 0.01 and amplitudes.z > 0.07 and amplitudes.w > 0.10, "La marche ne mobilise pas tout le corps")
	verifier(absf(joueur.velocity.z+dragon.vitesse_marche_sol) < 0.05, "Allure au sol du dragon incorrecte")
	var marche: Dictionary = matrices.duplicate(true)
	# Une course distincte : vitesse configuree respectee, foulee plus
	# ample, levee plus haute, suspension et pieds stables pendant l'appui.
	Input.action_press("courir")
	var pas_course_min := INF
	var pas_course_max := -INF
	var levee_course := 0.0
	var derive_course := 0.0
	var precedent_course := Vector3.INF
	var appuis_course := 0
	var suspensions := 0
	var cycles_course := 0.0
	var phase_precedente := -1.0
	var debut_course := 0
	for i in 160:
		await attendre(1)
		if i < 30:
			continue
		if phase_precedente < 0:
			debut_course = Engine.get_physics_frames()
		else:
			cycles_course += fposmod(phase_pose-phase_precedente, 1.0)
		phase_precedente = phase_pose
		var pied: Vector3 = poses.Bone033_068
		pas_course_min = minf(pas_course_min, poses_locales.Bone033_068.z)
		pas_course_max = maxf(pas_course_max, poses_locales.Bone033_068.z)
		levee_course = maxf(levee_course, pied.y-0.173)
		if pied.y > 0.21 and poses.Bone079_073.y > 0.21:
			suspensions += 1
		var appui_course: bool = phase_pose > 0.04 and phase_pose < dragon.animation_sol.APPUI_COURSE-0.04
		if appui_course and precedent_course.is_finite():
			derive_course = maxf(derive_course, absf(pied.z-precedent_course.z))
			appuis_course += 1
		precedent_course = pied if appui_course else Vector3.INF
	verifier(dragon.animation_sol.course > 0.99, "Le dragon ne passe pas a l'animation de course")
	verifier(absf(joueur.velocity.z+dragon.vitesse_course_sol) < 0.05, "La course ne respecte pas la vitesse reglee pour le dragon")
	verifier(pas_course_max-pas_course_min > (pas_marche_max-pas_marche_min)*1.20, "La course n'allonge pas les enjambees")
	verifier(levee_course > levee+0.10 and suspensions > 5, "La course n'a ni levee suffisante ni suspension")
	verifier(appuis_course > 10 and derive_course < 0.02, "La course glisse pendant l'appui : %.4f m" % derive_course)
	var cadence := cycles_course/((Engine.get_physics_frames()-debut_course)/60.0)
	verifier(cadence > dragon.vitesse_course_sol/7.0 and cadence < dragon.vitesse_course_sol/6.0, "La cadence ne correspond pas aux grandes enjambees : %.3f cycles/s" % cadence)
	verifier(levee_course > 0.48, "Les pattes ne se replient pas assez pendant les bonds")
	print("DRAGON COURSE : %.1f m/s, amplitude marche/course %.3f / %.3f m, levee %.3f m, derive appui %.4f m, cadence %.3f cycles/s" % [dragon.vitesse_course_sol, pas_marche_max-pas_marche_min, pas_course_max-pas_course_min, levee_course, derive_course, cadence])
	var course: Dictionary = matrices.duplicate(true)
	Input.action_release("courir")
	await attendre(35)
	verifier(dragon.animation_sol.course < 0.01 and absf(joueur.velocity.z+dragon.vitesse_marche_sol) < 0.05, "La marche n'est pas retablie apres la course")
	Input.action_release("avancer")
	await attendre(35)
	verifier(dragon.animation_sol.marche < 0.01, "La marche continue a l'arret")
	var phase_arret: float = dragon.animation_sol.phase
	await attendre(15)
	verifier(is_equal_approx(phase_arret, dragon.animation_sol.phase), "Le cycle avance sans deplacement")
	Input.action_press("reculer")
	await attendre(20)
	verifier(joueur.velocity.z > 1.5 and dragon.animation_sol.marche > 0.9, "Marche arriere absente : %.3f m/s, poids %.3f" % [joueur.velocity.z, dragon.animation_sol.marche])
	Input.action_release("reculer")
	await attendre(20)
	verifier(dragon.coups_d_aile == coups, "Bruit de battement d'ailes au sol")
	joueur._decoller()
	await attendre(50)
	verifier(dragon.animation_sol.repli < 0.01 and dragon.animation_sol.marche < 0.01, "Les ailes ne se deploient pas au decollage")
	var largeur_vol: float = absf(poses.Bone058_020.x-poses.Bone097_033.x)
	verifier(largeur_vol > largeur+1.0, "Ailes encore repliees en vol")
	var vol: Dictionary = matrices.duplicate(true)
	# L'atterrissage rend le repos replie sans deformer les poses de base.
	joueur.vol = false
	joueur.position = Vector3.ZERO
	joueur.velocity = Vector3.ZERO
	await attendre(90)
	verifier(joueur.is_on_floor() and dragon.animation_sol.repli > 0.99, "Ailes non repliees apres l'atterrissage")
	verifier(dragon.animation_sol.marche < 0.01, "Marche residuelle apres l'atterrissage")
	verifier(ecart_selle_max < 0.001, "Le cavalier ne suit pas le dos pendant la marche : %.4f m" % ecart_selle_max)
	if "--capturer-dragon" in OS.get_cmdline_user_args():
		var f := FileAccess.open("/tmp/ryzom-dragon-sol-poses.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"repos": repos, "marche": marche, "course": course, "vol": vol}))
	joueur.free()
	sol.free()
	print("DRAGON SOL : repli, appuis, levee, arret, recul, decollage et atterrissage ; %d echecs" % echecs)
	quit(echecs)
