extends SceneTree
# Compare les compositions Python (atlas) et Godot (HD) sous le vrai decor,
# puis quitte le camp et y revient avec le budget normal d'une texture par appel.
var echecs := 0
var images := {}

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func _image(texture: Texture2D) -> Image:
	var cle := texture.get_instance_id()
	if not images.has(cle):
		var image := texture.get_image().duplicate() as Image
		if image.is_compressed():
			image.decompress()
		image.clear_mipmaps()
		images[cle] = image
	return images[cle]

func _points_decor(monde: Node3D) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var comptes := {"g_caissebonus": 0, "g_boisbarriere": 0, "g_maisonbase2": 0}
	for batiment: Node3D in monde.batiments:
		for mesh: MeshInstance3D in batiment.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.mesh.get_surface_count():
				var nom: String = mesh.mesh.surface_get_material(i).resource_name.split("#")[0]
				if not comptes.has(nom):
					continue
				comptes[nom] += 1
				var sommets: PackedVector3Array = mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
				var boite := AABB(mesh.to_global(sommets[0]), Vector3.ZERO)
				for sommet in sommets:
					boite = boite.expand(mesh.to_global(sommet))
				for fraction: Vector2 in [Vector2(0.5,0.5), Vector2(0.25,0.25), Vector2(0.75,0.25), Vector2(0.25,0.75), Vector2(0.75,0.75)]:
					points.append(boite.position + boite.size * Vector3(fraction.x,0,fraction.y))
	verifier(comptes == {"g_caissebonus": 5, "g_boisbarriere": 2, "g_maisonbase2": 3}, "Surfaces du decor de reference incompletes : " + str(comptes))
	return points

func _sol_sous_point(monde: Node3D, point: Vector3) -> Dictionary:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(point.x,1000,point.z),Vector3(point.x,-200,point.z),4)
	var hit := monde.get_world_3d().direct_space_state.intersect_ray(rayon)
	verifier(not hit.is_empty(), "Terrain absent sous le decor : " + str(point))
	if hit.is_empty():
		return {}
	for surface: Dictionary in monde.sol_detail.surfaces:
		if hit.collider.get_parent() != surface.mesh:
			continue
		var arrays: Array = surface.mesh.mesh.surface_get_arrays(surface.indice)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		# Le premier sommet identifie la case du triangle comme dans le glTF.
		var cellule := Vector2i((uv[indices[hit.face_index*3]] * surface.zone.taille_atlas_origine).round() / 130.0)
		for patch: Dictionary in surface.patches:
			if patch.case_patch == cellule:
				return patch
	verifier(false, "Patch absent sous le decor : " + str(point))
	return {}

func _suite() -> void:
	var monde: Node3D = load("res://scenes/silan_monde.tscn").instantiate()
	root.add_child(monde)
	monde.set_process(false)
	await monde.get_node("ObjetsCamp").chargement_termine
	await physics_frame
	var points := _points_decor(monde)
	var sol = monde.sol_detail
	var centre := Vector3(17,2,68)
	var controles := 0
	var ecart_max := 0.0
	for personnalise in [false,true]:
		sol.activer(personnalise)
		ecart_max = 0.0
		# Chaque point est approche comme en jeu, sans upload massif.
		for point in points:
			for image in 24:
				sol.actualiser(point)
			var patch := _sol_sous_point(monde, point)
			if patch.is_empty():
				continue
			verifier(patch.materiau_hd != null, "Le sol sous le joueur reste simplifie")
			if patch.materiau_hd == null:
				continue
			var hd := _image(patch.materiau_hd.albedo_texture)
			var atlas := _image(patch.fond.albedo_texture)
			# Comparer les moyennes de chaque tuile : le detail et le lointain
			# n'ont pas les memes resolutions ni la meme compression.
			var reduction := 2 if personnalise else 1
			var origine: Vector2i = (patch.case_patch*130 + Vector2i.ONE) / reduction
			for y in patch.ordres.y:
				for x in patch.ordres.x:
					var proche := hd.get_region(Rect2i(Vector2i(x,y)*128,Vector2i(128,128)))
					var loin := atlas.get_region(Rect2i(origine+Vector2i(x,y)*(8/reduction),Vector2i(8,8)/reduction))
					proche.resize(1,1,Image.INTERPOLATE_LANCZOS)
					loin.resize(1,1,Image.INTERPOLATE_LANCZOS)
					var a := proche.get_pixel(0,0)
					var b := loin.get_pixel(0,0)
					ecart_max = maxf(ecart_max,maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b))))
			controles += 1
			images.clear()
		# Meme tolerance de 8 % que le controle existant apres upload :
		# reduction par tuile, demi-pixel des atlas HD et compression VRAM.
		verifier(ecart_max < 0.08, "Le sol lointain change les couleurs moyennes du detail")
		print("SOL SOUS DECOR : profil ",int(personnalise),", ecart maximal des moyennes ",ecart_max)
	# F9 doit retrouver exactement le fond utilise par les patches lointains.
	sol.afficher_detaille(false)
	for surface: Dictionary in sol.surfaces:
		verifier(surface.mesh.visible == surface.visible, "F9 ne restaure pas une zone")
		verifier(surface.mesh.get_active_material(surface.indice) == surface.base_personnalisee, "F9 change le profil du sol")
		for patch: Dictionary in surface.patches:
			verifier(not patch.visuel.visible, "F9 superpose le detail au terrain")
	sol.afficher_detaille(true)
	# Garder un patch du camp comme temoin de sortie et de retour du detail.
	sol.actualiser(centre,24)
	var temoin: Dictionary = sol.patches_visibles[0]
	var visuel: MeshInstance3D = temoin.visuel
	var fond: Material = temoin.fond
	sol.actualiser(centre+Vector3(110,0,0),0)
	verifier(temoin.materiau_hd == null and visuel.get_active_material(0) == fond, "Le passage au lointain ne restaure pas le fond")
	verifier(visuel.visible, "Le passage au lointain masque le relief")
	# Traverser progressivement les seuils de selection et de liberation,
	# en gardant la fabrication normale d'une seule texture par appel.
	for distance in range(0,401,8):
		verifier(sol.actualiser(centre+Vector3(distance,0,0)) <= 1, "Le budget de fabrication par image est depasse")
		var octets := 0
		for patch: Dictionary in sol.patches_visibles:
			octets += sol._octets_patch(patch.ordres)
		verifier(octets <= sol.MAX_OCTETS_HD, "Le parcours depasse le budget GPU")
		for surface: Dictionary in sol.surfaces:
			verifier(surface.mesh.visible == (surface.visible if surface.patches.is_empty() else false), "Zone masquee ou superposee pendant le parcours")
			for patch: Dictionary in surface.patches:
				verifier(patch.visuel.visible, "Un patch disparait pendant le parcours")
				if patch.materiau_hd == null:
					verifier(patch.visuel.get_active_material(0) == patch.fond, "Un patch en attente ne montre pas le sol lointain")
	verifier(not visuel.visible, "Le patch libere reste superpose au terrain")
	await process_frame
	verifier(not is_instance_valid(visuel), "Le patch eloigne n'est pas libere")
	for image in 24:
		sol.actualiser(centre)
	verifier(sol.actualiser(centre) == 0, "Le retour au camp ne stabilise pas le chargement")
	verifier(controles == 100, "Les 50 sondes doivent etre controlees dans les deux profils")
	verifier(sol.problemes.is_empty(), "Erreur du chargeur de sol")
	print("SOL SOUS DECOR : ",controles," sondes, depart/lointain/retour ; ",echecs," echecs")
	images.clear()
	monde.queue_free()
	await process_frame
	quit(echecs)
