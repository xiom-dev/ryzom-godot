extends "res://outils/tests/verifier_creature_silan.gd"
# Oracle natif applique au modele DE BASE, apres copie/remappage des pistes.


func attendre(images: int) -> void:
	for i in images:
		await physics_frame
		await process_frame


func _suite() -> void:
	var base: Node3D = load("res://modeles/silan/creatures/chdfa1/chdfa1.gltf").instantiate()
	root.add_child(base)
	var lecteur := base.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var squelette := base.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var mesh := base.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var materiau := mesh.get_active_material(0)
	var helper = load("res://scripts/animations_yubo_silan.gd").new()
	if not helper.charger(lecteur):
		verifier(false, helper.erreur)
		base.free()
		quit(echecs)
		return
	verifier(helper.definitions.size() == 5, "Cinq complements natifs attendus")
	verifier(mesh.get_active_material(0) == materiau, "Le complement a remplace un materiau valide")
	var oracle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://outils/tests/fixtures/yubo_supplement_oracle.json"))
	var points: Array[Dictionary] = []
	for sommet: Dictionary in oracle.sommets:
		var trouve := {}
		var p := _v3(sommet.position)
		var uv := Vector2(sommet.uv[0], sommet.uv[1])
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			for i in arrays[Mesh.ARRAY_VERTEX].size():
				if arrays[Mesh.ARRAY_VERTEX][i].distance_to(p) < 0.00001 and arrays[Mesh.ARRAY_TEX_UV][i].distance_to(uv) < 0.00001:
					trouve = {"mesh": mesh, "arrays": arrays, "indice": i}
					break
			if not trouve.is_empty():
				break
		verifier(not trouve.is_empty(), "Sommet natif du complement introuvable")
		points.append(trouve)
	var erreur_max := 0.0
	for pose: Dictionary in oracle.poses:
		var nom := "natif/"+str(pose.animation)
		lecteur.get_animation(nom).loop_mode = Animation.LOOP_NONE
		lecteur.play(nom)
		lecteur.seek(pose.temps, true)
		squelette.force_update_all_bone_transforms()
		for i in points.size():
			if not points[i].is_empty():
				erreur_max = maxf(erreur_max, _skinner(squelette, points[i]).distance_to(_v3(pose.positions[i])))
	verifier(erreur_max < 0.0001, "Le remappage des complements deforme le Yubo : %.6f m" % erreur_max)
	base.free()
	# Le controleur interrompt la locomotion pendant une reaction non bouclee.
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(10, 0.2, 10)
	forme.shape = boite
	sol.position.y = -0.1
	sol.add_child(forme)
	root.add_child(sol)
	var animal = load("res://scenes/yubo_silan.tscn").instantiate()
	animal.autonome = false
	root.add_child(animal)
	await attendre(5)
	verifier(animal.complement_disponible, "Complements absents du controleur")
	verifier(not animal.jouer_action(&"mort"), "La mort ne doit pas simuler un combat dans le controleur")
	verifier(animal.jouer_action(&"impact"), "Reaction impossible")
	await attendre(25)
	verifier(animal.etat == animal.Etat.ACTION and animal.lecteur.current_animation == "natif/impact", "Reaction ecrasee par le repos")
	animal.pauser(true)
	var temps: float = animal.lecteur.current_animation_position
	await attendre(70)
	verifier(is_equal_approx(animal.lecteur.current_animation_position, temps), "Reaction non suspendue en pause")
	animal.pauser(false)
	await attendre(40)
	verifier(animal.etat == animal.Etat.REPOS and animal.lecteur.current_animation == "repos", "Pas de retour au repos apres la reaction")
	verifier(animal.jouer_action(&"aboyer"), "Aboiement anime impossible")
	await attendre(250)
	verifier(animal.etat == animal.Etat.REPOS, "Aboiement boucle indefiniment")
	animal.autonome = true
	var variantes := {}
	for i in 20:
		animal.arreter()
		variantes[animal.lecteur.current_animation] = true
	verifier(variantes.size() >= 2, "Les repos autonomes ne varient jamais")
	animal.free()
	sol.free()
	var labo = load("res://scenes/silan_yubo_deplacements.tscn").instantiate()
	root.add_child(labo)
	for touche in [KEY_4, KEY_5]:
		var entree := InputEventKey.new()
		entree.keycode = touche
		entree.pressed = true
		labo._unhandled_input(entree)
		verifier(labo.yubo.etat == labo.yubo.Etat.ACTION, "Commande de geste du laboratoire ignoree")
		verifier(labo.yubo.lecteur.current_animation == ("natif/aboyer" if touche == KEY_4 else "natif/impact"), "Mauvais geste du laboratoire")
		verifier(labo.get_node("Aide/Texte").text.contains("Geste"), "Etat de geste absent de l'aide")
		labo.yubo.arreter()
	var entree := InputEventKey.new()
	entree.keycode = KEY_4
	entree.pressed = true
	labo.yubo.pauser(true)
	labo.pause = true
	labo._unhandled_input(entree)
	verifier(labo.yubo.etat == labo.yubo.Etat.REPOS, "Geste declenche pendant la pause du laboratoire")
	labo.free()
	var inspection = load("res://scenes/silan_creature.tscn").instantiate()
	root.add_child(inspection)
	verifier(inspection.animations_disponibles.size() == 8, "L'inspection n'expose pas les huit clips")
	for i in inspection.animations_disponibles.size():
		inspection.afficher(i)
		verifier(inspection.lecteur.current_animation == inspection.animations_disponibles[i], "Clip supplementaire inaccessible en inspection")
	verifier(inspection.lecteur.get_animation("natif/mort").loop_mode == Animation.LOOP_NONE, "La mort doit rester non bouclee")
	inspection.free()
	print("ESSAI ANIMATIONS YUBO : 5 complements, %d poses x %d points, ecart %.4f mm, actions/pause/inspection ; %d echecs" % [oracle.poses.size(), points.size(), erreur_max*1000, echecs])
	quit(echecs)
