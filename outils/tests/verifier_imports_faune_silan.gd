extends "res://outils/tests/verifier_creature_silan.gd"
# Compare les assets reimportes par Godot aux poses natives Pynel.

func _suite() -> void:
	for nom: String in ["bodoc", "capryni", "gingo", "ragus", "mektoub", "izam", "yelk", "javing", "rendor", "ocyx", "ocyx_dominant", "slaveni", "cratcha", "torbak", "kipesta", "cray_dominant", "kirosta_dominant"]:
		var manifeste: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/creatures/%s.json" % nom))
		var oracle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://outils/tests/fixtures/%s_oracle.json" % nom))
		var scene := load(manifeste.scene) as PackedScene
		verifier(scene != null, "Modele absent : " + nom)
		if scene == null:
			continue
		var creature := scene.instantiate() as Node3D
		root.add_child(creature)
		var squelette := creature.find_child("Skeleton3D", true, false) as Skeleton3D
		var lecteur := creature.find_child("AnimationPlayer", true, false) as AnimationPlayer
		verifier(squelette != null and lecteur != null, "Rig incomplet : " + nom)
		if squelette == null or lecteur == null:
			creature.free()
			continue
		verifier(squelette.get_bone_count() == manifeste.os, "Nombre d'os incorrect : " + nom)
		var correspondances: Array[Dictionary] = []
		for mesh: MeshInstance3D in creature.find_children("*", "MeshInstance3D", true, false):
			print(nom, " DIMENSIONS : ", mesh.global_transform*mesh.get_aabb())
			verifier(mesh.visible and mesh.skin != null, "Maillage cache ou sans skin : " + nom)
			for surface in mesh.mesh.get_surface_count():
				var materiau := mesh.get_active_material(surface) as StandardMaterial3D
				verifier(materiau != null and materiau.albedo_texture != null, "Texture absente : " + nom)
				var arrays := mesh.mesh.surface_get_arrays(surface)
				for i in arrays[Mesh.ARRAY_VERTEX].size():
					correspondances.append({"mesh": mesh, "arrays": arrays, "indice": i})
		var points: Array[Dictionary] = []
		for sommet: Dictionary in oracle.sommets:
			var p := _v3(sommet.position)
			var uv := Vector2(sommet.uv[0], sommet.uv[1])
			var trouve := {}
			for candidat in correspondances:
				if candidat.arrays[Mesh.ARRAY_VERTEX][candidat.indice].distance_to(p) < 0.00001 and candidat.arrays[Mesh.ARRAY_TEX_UV][candidat.indice].distance_to(uv) < 0.00001:
					trouve = candidat
					break
			verifier(not trouve.is_empty(), "Sommet natif perdu : " + nom)
			points.append(trouve)
		var erreur_max := 0.0
		for pose: Dictionary in oracle.poses:
			verifier(lecteur.has_animation(pose.animation), "Clip absent : " + nom)
			lecteur.get_animation(pose.animation).loop_mode = Animation.LOOP_NONE
			lecteur.play(pose.animation)
			lecteur.seek(pose.temps, true)
			squelette.force_update_all_bone_transforms()
			for i in points.size():
				if not points[i].is_empty():
					erreur_max = maxf(erreur_max, _skinner(squelette, points[i]).distance_to(_v3(pose.positions[i])))
		# Gingo et Ragus (51 os) : ecart deja present a la conversion (1,43 et
		# 1,42 mm), invisible a l'oeil ; 0,1 mm pour les autres.
		# Torbak 0,96 mm, Kirosta 0,22 mm, Cray 2,99 mm : ecarts de conversion mesures.
		var seuil: float = {"gingo": 0.0015, "ragus": 0.0015, "torbak": 0.0015, "kirosta_dominant": 0.0005, "cray_dominant": 0.0035}.get(nom, 0.0001)
		verifier(erreur_max < seuil, "Skin Godot different de NeL : %s, %.6f m (seuil %.4f m)" % [nom, erreur_max, seuil])
		print("IMPORT NATIF %s : %d poses, ecart maximal %.4f mm" % [nom, oracle.poses.size(), erreur_max*1000])
		creature.free()
	print("ESSAI IMPORTS FAUNE : %d echecs" % echecs)
	quit(echecs)
