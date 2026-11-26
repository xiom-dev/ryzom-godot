extends SceneTree
# Controle des vrais assets convertis et de la navigation dans l'inspection.
var echecs := 0

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	var catalogue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/catalogue_camp.json"))
	var textures := {}
	var convertis := 0
	for nom: String in catalogue.modeles:
		var description: Dictionary = catalogue.modeles[nom]
		if description.etat != "converti":
			continue
		convertis += 1
		verifier(description.textures_absentes.is_empty(), "Textures absentes : " + nom)
		var document: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(description.scene))
		verifier(document.scenes[0].nodes.size() == 1,"Plusieurs LOD superposes : " + nom)
		var instance: Node3D = load(description.scene).instantiate()
		var definitions := {}
		for definition: Dictionary in document.materials:
			definitions[definition.name] = definition.extras.nel_materiau
		for mesh: MeshInstance3D in instance.find_children("*","MeshInstance3D",true,false):
			for i in mesh.mesh.get_surface_count():
				var materiau: StandardMaterial3D = mesh.get_active_material(i)
				var source: Dictionary = definitions[materiau.resource_name]
				var decoupe: bool = (int(source._Flags) & 512) != 0 and source._ShaderType != "Specular"
				var mode := BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR if decoupe else BaseMaterial3D.TRANSPARENCY_DISABLED
				verifier(materiau.transparency == mode,"Transparence incorrecte : " + nom + " / " + materiau.resource_name)
				if decoupe:
					verifier(is_equal_approx(materiau.alpha_scissor_threshold,float(source._AlphaTestThreshold)),"Seuil alpha incorrect")
				var cull := BaseMaterial3D.CULL_DISABLED if (int(source._Flags) & 256) != 0 else BaseMaterial3D.CULL_BACK
				verifier(materiau.cull_mode == cull,"Double face incorrect")
		instance.free()
		for image: Dictionary in document.images:
			var chemin: String = description.scene.get_base_dir().path_join(image.uri)
			var texture = load(chemin)
			verifier(texture is Texture2D and texture.get_width() > 0,"Texture non importee : " + chemin)
			textures[chemin] = true
	verifier(convertis == 10, "Dix modeles attendus : les neuf objets initiaux et la tour")
	verifier(catalogue.modeles["ge_mission_tourgarde.shape"].etat == "converti", "Tour de garde absente")
	verifier(catalogue.modeles["ge_mission_lesson.shape"].etat == "source absente", "La reference absente doit rester explicite")
	var inspection: Node3D = load("res://scenes/silan_objets_camp.tscn").instantiate()
	root.add_child(inspection)
	verifier(inspection.problemes.is_empty(), "Erreur au demarrage de l'inspection")
	for i in inspection.modeles.size():
		inspection.afficher(i)
		var objets: Node3D = inspection.get_node("IleDepart")
		verifier(objets.get_child_count() == 1,"Les modeles precedents ne sont pas retires")
		var meshes := objets.find_children("*","MeshInstance3D",true,false)
		verifier(not meshes.is_empty(),"Geometrie absente")
		for mesh: MeshInstance3D in meshes:
			verifier(mesh.get_aabb().size.length() > 0,"Geometrie vide")
			verifier(not mesh.find_children("*","CollisionShape3D",true,false).is_empty(),"Collision absente")
		var camera: Camera3D = inspection.get_node("Vue")
		verifier(camera.position.is_finite() and camera.distance > 0,"Cadrage invalide")
		if inspection.modeles[i] == "ge_mission_stand.shape":
			# Le scale non uniforme de l'artiste doit survivre a l'import Godot.
			verifier(inspection.dimensions.distance_to(Vector3(4.6319,4.0635,4.4785)) < 0.003,"Le stand a perdu son echelle native a l'import")
	var touche := InputEventKey.new()
	touche.keycode = KEY_RIGHT
	touche.pressed = true
	inspection._unhandled_input(touche)
	verifier(inspection.indice == 0,"La navigation ne reboucle pas")
	touche.keycode = KEY_LEFT
	inspection._unhandled_input(touche)
	verifier(inspection.indice == inspection.modeles.size()-1,"La navigation arriere ne reboucle pas")
	verifier(inspection.problemes.is_empty(),"Erreur pendant l'inspection")
	inspection.free()
	await process_frame
	print("ESSAI MODELES CAMP : %d modeles, %d textures distinctes, collisions et navigation ; %d echecs" % [convertis,textures.size(),echecs])
	quit(echecs)
