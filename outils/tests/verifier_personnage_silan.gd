extends "res://outils/tests/verifier_creature_silan.gd"
# Controle des pieces importees contre le skin CPU natif independant.


func _suite() -> void:
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/personnage_reference.json"))
	var scene := load(fiche.scene) as PackedScene
	if scene == null:
		verifier(false, "Gabarit humanoide absent")
		quit(echecs)
		return
	var acteur := scene.instantiate()
	root.add_child(acteur)
	var squelettes := acteur.find_children("*", "Skeleton3D", true, false)
	verifier(squelettes.size() == 1, "Les pieces ne partagent pas un unique squelette")
	if squelettes.size() != 1:
		acteur.free()
		quit(echecs)
		return
	var squelette := squelettes[0] as Skeleton3D
	verifier(squelette.get_bone_count() >= fiche.os_exportes, "Os utilises perdus a l'import")
	var lecteur := acteur.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if lecteur == null:
		verifier(false, "Animations humanoides absentes")
		acteur.free()
		quit(echecs)
		return
	for nom: String in fiche.animations:
		verifier(lecteur.has_animation(nom), "Animation native absente : "+nom)
		lecteur.get_animation(nom).loop_mode = Animation.LOOP_NONE
	var oracle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://outils/tests/fixtures/personnage_reference_oracle.json"))
	var meshes := {}
	var surfaces := 0
	for mesh: MeshInstance3D in acteur.find_children("*", "MeshInstance3D", true, false):
		meshes[str(mesh.name)] = mesh
		verifier(mesh.skin != null, "Piece sans skin : "+str(mesh.name))
		for surface in mesh.mesh.get_surface_count():
			surfaces += 1
			var mat := mesh.get_active_material(surface) as StandardMaterial3D
			verifier(mat != null and mat.albedo_texture != null, "Diffuse manquante : "+str(mesh.name))
			verifier(mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "Partie opaque devenue transparente")
	verifier(meshes.size() == 7 and surfaces == 13 and meshes.has("head"), "Pieces ou cuir chevelu natif incomplets")
	var erreur_max := 0.0
	var comparaisons := 0
	for slot: String in oracle.pieces:
		verifier(meshes.has(slot), "Piece importee introuvable : "+slot)
		if not meshes.has(slot):
			continue
		var mesh: MeshInstance3D = meshes[slot]
		var points: Array[Dictionary] = []
		for sommet: Dictionary in oracle.pieces[slot].sommets:
			var trouve := {}
			for surface in mesh.mesh.get_surface_count():
				var a := mesh.mesh.surface_get_arrays(surface)
				for i in a[Mesh.ARRAY_VERTEX].size():
					if a[Mesh.ARRAY_VERTEX][i].distance_to(_v3(sommet.position)) < 0.00001 and a[Mesh.ARRAY_TEX_UV][i].distance_to(Vector2(sommet.uv[0], sommet.uv[1])) < 0.00001:
						trouve = {"mesh": mesh, "arrays": a, "indice": i}
						break
				if not trouve.is_empty():
					break
			verifier(not trouve.is_empty(), "Sommet du skin natif perdu : "+slot)
			points.append(trouve)
		for pose: Dictionary in oracle.pieces[slot].poses:
			lecteur.play(pose.animation)
			lecteur.seek(pose.temps, true)
			squelette.force_update_all_bone_transforms()
			var translation := _v3(pose.translation_instance)
			for i in points.size():
				if not points[i].is_empty():
					erreur_max = maxf(erreur_max, _skinner(squelette, points[i]).distance_to(_v3(pose.positions[i])+translation))
					comparaisons += 1
	verifier(erreur_max < 0.0001, "Skin importe different du natif : %.4f mm" % (erreur_max*1000))
	# Le bassin doit suivre le rebond natif, sans avancer avec la piste pos.
	var bassin := squelette.find_bone("Bip01 Pelvis")
	verifier(bassin >= 0, "Bassin natif absent")
	var minimum_bassin := INF
	var maximum_bassin := -INF
	lecteur.play("course")
	for image in 417:
		lecteur.seek(lecteur.current_animation_length*image/416.0, true)
		squelette.force_update_all_bone_transforms()
		if bassin >= 0:
			var hauteur := (squelette.global_transform*squelette.get_bone_global_pose(bassin)).origin.y
			minimum_bassin = minf(minimum_bassin, hauteur)
			maximum_bassin = maxf(maximum_bassin, hauteur)
		verifier(Vector2(squelette.global_position.x, squelette.global_position.z).length() < 0.00001, "Derive horizontale de la course sur place")
	var rebond := maximum_bassin-minimum_bassin
	verifier(absf(rebond-float(fiche.animations.course.verticale_instance.amplitude_metres)) < 0.001 and rebond > 0.15,
		"Rebond vertical natif perdu : %.3f m" % rebond)
	acteur.free()
	var inspection = load("res://scenes/silan_personnage.tscn").instantiate()
	root.add_child(inspection)
	verifier(inspection.lecteur != null and inspection.animations_disponibles.size() == 11 and inspection.animations_disponibles.has(&"saut") and inspection.animations_disponibles.has(&"nage_rapide"), "Inspection humanoide incorrecte")
	verifier(not inspection.complements_yubo, "Clips du Yubo appliques au personnage")
	verifier(is_equal_approx(inspection.get_node("IleDepart").position.y, fiche.inspection.rehaussement), "Calage du sol absent de l'inspection")
	var sk := inspection.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var pieds := inspection.find_child("feet", true, false) as MeshInstance3D
	var tete := inspection.find_child("head", true, false) as MeshInstance3D
	verifier(tete != null and tete.get_active_material(0).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "Cuir chevelu absent ou transparent")
	var minimum_sol := INF
	for i in inspection.animations_disponibles.size():
		inspection.afficher(i)
		verifier(inspection.lecteur.current_animation == inspection.animations_disponibles[i], "Inspection sans changement de clip")
		verifier(is_equal_approx(inspection.get_node("IleDepart").position.y, fiche.inspection.rehaussements[str(inspection.animations_disponibles[i])]), "Calage incorrect apres changement de clip")
		# Les semelles doivent rester au-dessus du plancher sur tous les clips.
		for image in 13:
			inspection.lecteur.seek(inspection.lecteur.current_animation_length*image/13.0, true)
			sk.force_update_all_bone_transforms()
			for surface in pieds.mesh.get_surface_count():
				var a := pieds.mesh.surface_get_arrays(surface)
				for sommet in a[Mesh.ARRAY_VERTEX].size():
					minimum_sol = minf(minimum_sol, _skinner(sk, {"mesh": pieds, "arrays": a, "indice": sommet}).y)
	verifier(minimum_sol >= inspection.get_node("Sol").global_position.y, "Semelles enfoncees dans le plancher de l'inspection")
	# Reproduire la vraie lecture, pas seulement des seeks vers des poses.
	# L'entree dans l'eau seule finissait repliee, sans la fin du saut adapte.
	inspection.afficher(inspection.animations_disponibles.find(&"saut"))
	var duree: float = inspection.lecteur.current_animation_length
	inspection.lecteur.advance(duree*0.6)
	verifier(not inspection.retour_saut and inspection.lecteur.is_playing(), "Debut du saut d'inspection interrompu")
	inspection.lecteur.advance(duree*0.5)
	verifier(inspection.retour_saut and inspection.lecteur.get_playing_speed() < 0, "Le saut d'inspection reste replie au lieu de revenir")
	inspection.lecteur.advance(duree*0.3)
	var avant_pause: float = inspection.lecteur.current_animation_position
	var espace := InputEventKey.new()
	espace.keycode = KEY_SPACE
	espace.pressed = true
	inspection._unhandled_input(espace)
	await process_frame
	verifier(inspection.pause and not inspection.lecteur.is_playing() and is_equal_approx(avant_pause, inspection.lecteur.current_animation_position), "Pause du retour de saut incorrecte")
	inspection._unhandled_input(espace)
	verifier(not inspection.pause and inspection.lecteur.get_playing_speed() < 0, "La reprise inverse le retour de saut")
	inspection.lecteur.advance(duree*1.1)
	verifier(inspection.saut_termine and not inspection.lecteur.is_playing() and is_zero_approx(inspection.lecteur.current_animation_position), "Fin du saut d'inspection sans retour a la pose de depart")
	inspection._unhandled_input(espace)
	verifier(not inspection.saut_termine and not inspection.retour_saut and inspection.lecteur.is_playing() and inspection.lecteur.get_playing_speed() > 0, "Espace ne rejoue pas le saut complet")
	inspection.lecteur.advance(duree*1.1)
	inspection.afficher(0)
	verifier(not inspection.retour_saut and not inspection.saut_termine and inspection.lecteur.current_animation == "repos" and inspection.lecteur.get_playing_speed() > 0, "Le sens du saut contamine l'animation suivante")
	inspection.free()
	print("ESSAI PERSONNAGE NATIF : 7 pieces, 13 surfaces, cuir chevelu, sol, rebond %.3f m, %d comparaisons, ecart %.4f mm ; %d echecs" % [rebond, comparaisons, erreur_max*1000, echecs])
	quit(echecs)
