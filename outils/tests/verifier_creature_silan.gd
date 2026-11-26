extends SceneTree
# Verifie le skin IMPORTE par Godot contre les sommets animes du lecteur NeL.
var echecs := 0


func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)


func _initialize() -> void:
	call_deferred("_suite")


func _suite() -> void:
	var modele := "res://modeles/silan/creatures/chdfa1/chdfa1.gltf"
	var scene := load(modele) as PackedScene
	if scene == null:
		verifier(false, "Modele chdfa1 absent")
		quit(echecs)
		return
	var creature := scene.instantiate() as Node3D
	root.add_child(creature)
	var squelettes := creature.find_children("*", "Skeleton3D", true, false)
	verifier(squelettes.size() == 1, "Un seul squelette attendu")
	if squelettes.size() != 1:
		creature.free()
		quit(echecs)
		return
	var squelette := squelettes[0] as Skeleton3D
	verifier(squelette.get_bone_count() == 42, "42 os attendus")
	var lecteur := creature.find_child("AnimationPlayer", true, false) as AnimationPlayer
	verifier(lecteur != null, "Lecteur d'animations absent")
	if lecteur == null:
		creature.free()
		quit(echecs)
		return
	for nom: String in ["repos", "marche", "course"]:
		verifier(lecteur.has_animation(nom), "Clip absent : " + nom)
		if lecteur.has_animation(nom):
			var clip := lecteur.get_animation(nom)
			verifier(is_equal_approx(clip.length, 2.0 if nom == "repos" else 0.5), "Duree incorrecte : " + nom)
			clip.loop_mode = Animation.LOOP_NONE
	var oracle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://outils/tests/fixtures/chdfa1_oracle.json"))
	var correspondances: Array[Dictionary] = []
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(modele))
	var culling := {}
	for materiau: Dictionary in source.materials:
		culling[materiau.name] = BaseMaterial3D.CULL_DISABLED if materiau.doubleSided else BaseMaterial3D.CULL_BACK
	var surfaces := 0
	for mesh: MeshInstance3D in creature.find_children("*", "MeshInstance3D", true, false):
		verifier(mesh.skin != null and mesh.skin.get_bind_count() == 42, "Skin natif incomplet")
		for surface in mesh.mesh.get_surface_count():
			surfaces += 1
			var materiau := mesh.get_active_material(surface) as StandardMaterial3D
			verifier(materiau != null and materiau.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,
					"Decoupe alpha native perdue")
			if materiau != null:
				verifier(materiau.cull_mode == culling[materiau.resource_name], "Culling natif modifie")
				verifier(materiau.albedo_texture != null and materiau.albedo_texture.get_width() == 256,
						"Diffuse native absente")
			var arrays := mesh.mesh.surface_get_arrays(surface)
			for i in arrays[Mesh.ARRAY_VERTEX].size():
				correspondances.append({"mesh": mesh, "arrays": arrays, "indice": i})
	verifier(surfaces == 4, "Les quatre surfaces natives doivent etre conservees")
	var points: Array[Dictionary] = []
	for sommet: Dictionary in oracle.sommets:
		var p := _v3(sommet.position)
		var uv := Vector2(sommet.uv[0], sommet.uv[1])
		var trouve := {}
		for candidat in correspondances:
			if candidat.arrays[Mesh.ARRAY_VERTEX][candidat.indice].distance_to(p) < 0.00001 and candidat.arrays[Mesh.ARRAY_TEX_UV][candidat.indice].distance_to(uv) < 0.00001:
				trouve = candidat
				break
		verifier(not trouve.is_empty(), "Sommet de reference perdu a l'import Godot")
		points.append(trouve)
	var erreur_max := 0.0
	for pose: Dictionary in oracle.poses:
		lecteur.play(pose.animation)
		lecteur.seek(pose.temps, true)
		squelette.force_update_all_bone_transforms()
		var erreur_pose := 0.0
		for i in points.size():
			if points[i].is_empty():
				continue
			var p := _skinner(squelette, points[i])
			erreur_pose = maxf(erreur_pose, p.distance_to(_v3(pose.positions[i])))
		erreur_max = maxf(erreur_max, erreur_pose)
		verifier(erreur_pose < 0.0001, "Skin Godot different de NeL : %s %.4f s, ecart %.6f m" % [pose.animation, pose.temps, erreur_pose])
	creature.free()
	var inspection: Node3D = load("res://scenes/silan_creature.tscn").instantiate()
	root.add_child(inspection)
	verifier(inspection.lecteur != null and inspection.lecteur.current_animation == "repos", "Inspection sans animation au demarrage")
	for i in 3:
		inspection.afficher(i)
		verifier(inspection.lecteur.current_animation == inspection.ANIMATIONS[i], "Changement d'animation incorrect")
		verifier(inspection.lecteur.get_animation(inspection.ANIMATIONS[i]).loop_mode == Animation.LOOP_LINEAR, "Boucle absente")
	var espace := InputEventKey.new()
	espace.keycode = KEY_SPACE
	espace.pressed = true
	inspection._unhandled_input(espace)
	verifier(inspection.pause and not inspection.lecteur.is_playing(), "Pause incorrecte")
	inspection._unhandled_input(espace)
	verifier(not inspection.pause and inspection.lecteur.is_playing(), "Reprise incorrecte")
	inspection.free()
	print("ESSAI CREATURE : 42 os, 4 surfaces, 3 clips, %d poses x %d sommets, ecart %.4f mm ; %d echecs" % [oracle.poses.size(), points.size(), erreur_max*1000, echecs])
	quit(echecs)


func _v3(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


func _skinner(squelette: Skeleton3D, point: Dictionary) -> Vector3:
	var mesh := point.mesh as MeshInstance3D
	var a: Array = point.arrays
	var v: Vector3 = a[Mesh.ARRAY_VERTEX][point.indice]
	var resultat := Vector3.ZERO
	for i in 4:
		var poids: float = a[Mesh.ARRAY_WEIGHTS][point.indice*4+i]
		if poids == 0:
			continue
		var joint: int = a[Mesh.ARRAY_BONES][point.indice*4+i]
		var os := mesh.skin.get_bind_bone(joint)
		if os < 0:
			os = squelette.find_bone(mesh.skin.get_bind_name(joint))
		resultat += poids * (squelette.get_bone_global_pose(os) * mesh.skin.get_bind_pose(joint) * v)
	return squelette.global_transform * resultat
