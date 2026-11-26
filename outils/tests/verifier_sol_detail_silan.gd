extends SceneTree
const SOL := preload("res://scripts/sol_detail_silan.gd")
var echecs := 0
var sources := {}

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func triangles(mesh: ArrayMesh, surface: int = 0) -> Dictionary:
	var a := mesh.surface_get_arrays(surface)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var resultat := {}
	for i in range(0, indices.size(), 3):
		var p := PackedVector3Array([pos[indices[i]], pos[indices[i+1]], pos[indices[i+2]]])
		var u := PackedVector2Array([uv[indices[i]], uv[indices[i+1]], uv[indices[i+2]]])
		var cle := (p.to_byte_array() + u.to_byte_array()).hex_encode()
		resultat[cle] = resultat.get(cle, 0) + 1
	return resultat

func comparer_tuiles(sol, patch: Dictionary, image: Image, personnalise: bool) -> void:
	verifier(image.get_size() == patch.ordres * 128, "Le detail des tuiles a ete reduit")
	for y in patch.ordres.y:
		for x in patch.ordres.x:
			var adresse: Vector2i = patch.case_patch * 18 + Vector2i(x+1, y+1)
			var transition := false
			for couche: Image in patch.transitions:
				transition = transition or couche.get_pixelv(adresse).r > 0
			if transition:
				continue # Comparaison independante aux DDS avec -- /chemin/oracle.
			var data: Color = patch.table.get_pixelv(patch.case_patch * 18 + Vector2i(x+1, y+1))
			var numero := roundi(data.r * 255) - 1
			var q := roundi(data.g * 255)
			var entree: Dictionary = sol.configuration.textures[numero]
			var chemin: String = entree.image_personnalisee if personnalise else entree.image_origine
			if not sources.has(chemin):
				var texture: Texture2D = load(chemin)
				var source := texture.get_image()
				source.convert(Image.FORMAT_RGB8)
				sources[chemin] = source
			var source: Image = sources[chemin]
			var origine := Vector2i.ZERO
			if q < 4:
				origine = [Vector2i(0,0), Vector2i(0,128), Vector2i(128,128), Vector2i(128,0)][q]
			var attendu := source.get_region(Rect2i(origine, Vector2i(128,128)))
			for i in roundi(data.a * 255):
				attendu.rotate_90(COUNTERCLOCKWISE)
			var obtenu := image.get_region(Rect2i(Vector2i(x,y)*128, Vector2i(128,128)))
			verifier(obtenu.get_data() == attendu.get_data(), "Tuile ou quart mal aligne : " + chemin)

func comparer_oracle(sol) -> void:
	if OS.get_cmdline_user_args().is_empty():
		return
	var controles := 0
	for surface in sol.surfaces:
		if not surface.base.albedo_texture.resource_path.ends_with("/74_cm.png"):
			continue
		for patch in surface.patches:
			var numero: int = patch.case_patch.y * (surface.table.get_width() / 18) + patch.case_patch.x
			if numero not in [28,41,47]:
				continue
			for profil in [false,true]:
				var chemin := "%s/74_cm_%d_%d.png" % [OS.get_cmdline_user_args()[0],numero,int(profil)]
				var attendu := Image.load_from_file(chemin)
				verifier(attendu != null,"Oracle DDS absent : " + chemin)
				if attendu == null:
					continue
				attendu.convert(Image.FORMAT_RGB8)
				var obtenu: Image = sol.image_patch(patch.table, patch.case_patch, patch.ordres, profil, patch.transitions)
				verifier(obtenu.get_size() == attendu.get_size(),"Dimensions de l'oracle differentes")
				var a := attendu.get_data()
				var b := obtenu.get_data()
				var ecart := 0
				for i in range(0,a.size(),37):
					ecart = maxi(ecart,absi(int(a[i])-int(b[i])))
				verifier(ecart <= 3,"Transitions differentes de la composition directe des DDS : %d, ecart %d" % [numero,ecart])
				controles += 1
	verifier(controles == 6,"Trois patches du camp doivent etre compares dans les deux profils")
	print("ORACLE DDS : ",controles," patches compares")

func _suite() -> void:
	var terrain: Node3D = load("res://modeles/silan/terrain.gltf").instantiate()
	root.add_child(terrain)
	var sol := SOL.new()
	verifier(sol.appliquer(terrain) == 236, "Les 236 zones doivent etre disponibles")
	verifier(sol.configuration.textures.size() == 126, "Lot de textures incomplet")
	var avant: Array[Dictionary] = []
	var memoire_lointaine := 0
	for s in sol.surfaces:
		avant.append({"mesh": s.mesh, "rid": s.mesh.mesh.get_rid(), "base": s.base})
		verifier(s.mesh.get_active_material(s.indice) == s.base_personnalisee,"Profil HD absent du sol lointain")
		verifier(s.base_personnalisee.albedo_texture.get_size() == s.base.albedo_texture.get_size()/2,"Atlas lointain trop grand ou mal dimensionne")
		memoire_lointaine += s.base_personnalisee.albedo_texture.get_image().get_data_size()
	verifier(memoire_lointaine < 92 * 1048576,"Le profil lointain depasse son budget de 92 Mio")
	var centre := Vector3(17,2,68) # Emplacement de la capture ayant signale le defaut.
	sol.actualiser(centre, SOL.MAX_PATCHES_HD)
	verifier(sol.patches_visibles.size() == 24, "Les patches autour du joueur doivent recevoir la HD")
	var memoire := 0
	for s in sol.surfaces:
		if s.patches.is_empty():
			continue
		verifier(not s.mesh.visible, "Le terrain d'origine et sa copie se superposent")
		var attendu := triangles(s.mesh.mesh, s.indice)
		var obtenu := {}
		for patch in s.patches:
			var groupe := triangles(patch.visuel.mesh)
			for cle in groupe:
				obtenu[cle] = obtenu.get(cle, 0) + groupe[cle]
		verifier(attendu == obtenu, "Le decoupage a modifie des triangles ou des UV")
	for personnalise in [false, true]:
		sol.activer(personnalise)
		for s in sol.surfaces:
			var fond: Material = s.base_personnalisee if personnalise else s.base
			verifier(s.mesh.get_active_material(s.indice) == fond,"F8 ne change pas les zones lointaines")
			for p in s.patches:
				verifier(p.visuel.get_active_material(0) == fond,"F8 laisse momentanement l'ancien profil sur un patch")
		sol.actualiser(centre, SOL.MAX_PATCHES_HD)
		for s in sol.surfaces:
			for p in s.patches:
				if p.materiau_hd == null:
					verifier(p.visuel.get_active_material(0) == (s.base_personnalisee if personnalise else s.base),"Palette du sol simplifie differente du detail")
		for patch in sol.patches_visibles:
			var mat: Material = patch.visuel.get_active_material(0)
			verifier(mat is StandardMaterial3D, "Le sol ne doit plus utiliser le shader de decodage")
			verifier(patch.profil == int(personnalise), "F8 ne change pas les textures du sol")
			verifier(mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "Des trous ont ete ajoutes au sol")
			verifier(mat.shading_mode == patch.base.shading_mode, "L'eclairage du sol d'origine a change")
			verifier(mat.albedo_texture.get_size() == Vector2(patch.ordres * 128), "Texture HD incomplete")
			var image := sol.image_patch(patch.table, patch.case_patch, patch.ordres, personnalise, patch.transitions)
			comparer_tuiles(sol, patch, image, personnalise)
			# Controler egalement la vraie texture apres upload, afin
			# qu'une tuile remplie ne puisse devenir un carre noir uniforme.
			var compresse: Image = mat.albedo_texture.get_image().duplicate()
			verifier(not compresse.is_compressed(), "Le sol HD depend encore du compresseur de l'editeur")
			verifier(compresse.has_mipmaps(), "Mipmaps du sol HD absentes")
			var moyennes := image.duplicate() as Image
			moyennes.resize(patch.ordres.x, patch.ordres.y, Image.INTERPOLATE_LANCZOS)
			compresse.resize(patch.ordres.x, patch.ordres.y, Image.INTERPOLATE_LANCZOS)
			for y in patch.ordres.y:
				for x in patch.ordres.x:
					var a := moyennes.get_pixel(x,y)
					var b: Color = compresse.get_pixel(x,y)
					verifier(maxf(absf(a.r-b.r), maxf(absf(a.g-b.g), absf(a.b-b.b))) < 0.08, "La compression a noirci une tuile HD")
			var uv: PackedVector2Array = patch.visuel.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
			for p in uv:
				var cadre := p * Vector2(mat.uv1_scale.x, mat.uv1_scale.y) + Vector2(mat.uv1_offset.x, mat.uv1_offset.y)
				verifier(cadre.x >= -0.01 and cadre.y >= -0.01 and cadre.x <= 1.01 and cadre.y <= 1.01, "UV HD hors du patch")
			if personnalise:
				memoire += mat.albedo_texture.get_image().get_data_size()
	verifier(memoire <= SOL.MAX_OCTETS_HD, "Budget de textures HD depasse")
	var octets_gpu := 0
	var textures_stables := []
	for patch in sol.patches_visibles:
		octets_gpu += sol._octets_patch(patch.ordres)
		textures_stables.append(patch.materiau_hd.albedo_texture.get_rid())
	verifier(octets_gpu <= SOL.MAX_OCTETS_HD, "Budget GPU du sol HD depasse")
	for i in 120:
		verifier(sol.actualiser(centre) == 0, "Le sol HD est reconstruit a l'arret")
	for i in sol.patches_visibles.size():
		verifier(sol.patches_visibles[i].materiau_hd.albedo_texture.get_rid() == textures_stables[i], "La texture HD n'est pas conservee a l'arret")
	comparer_oracle(sol)
	for valeur in [false,true]:
		sol.afficher_detaille(valeur)
		for s in sol.surfaces:
			verifier(s.mesh.visible == (s.visible if not valeur or s.patches.is_empty() else false), "F9 ne restaure pas le terrain")
			for patch in s.patches:
				verifier(patch.visuel.visible == valeur, "F9 ne change pas le rendu du patch")
		# F8 doit aussi fonctionner lorsque tout le sol est simplifie par F9.
		for profil in [false,true]:
			sol.activer(profil)
			for s in sol.surfaces:
				verifier(s.mesh.get_active_material(s.indice) == (s.base_personnalisee if profil else s.base),"F8/F9 ne conservent pas le meme profil")
	# Un deplacement lointain doit liberer tous les patches du camp.
	sol.actualiser(Vector3(-1200,0,-1000), 0)
	for s in sol.surfaces:
		if not s.patches.is_empty():
			for patch in s.patches:
				verifier(patch.materiau_hd == null, "Une texture du camp reste en memoire hors du rayon HD")
	for s in avant:
		verifier(s.mesh.mesh.get_rid() == s.rid and s.mesh.mesh.surface_get_material(0) == s.base, "Le terrain partage a ete modifie")
	verifier(sol.appliquer(terrain) == 0, "Application du sol non idempotente")
	verifier(sol.problemes.is_empty(), "Erreurs de fabrication du sol : " + str(sol.problemes))
	sol.restaurer()
	for s in sol.surfaces:
		verifier(s.mesh.get_surface_override_material(s.indice) == s.override_origine,"La sortie de scene ne restaure pas les materiaux de zone")
	print("ESSAI SOL HD STANDARD : 236 zones, 24 patches HD, tuiles et quarts exacts, triangles et UV conserves, F8/F9 ; ",memoire/1048576.0," Mio HD + ",memoire_lointaine/1048576.0," Mio lointain ; ",echecs," echecs")
	terrain.queue_free()
	await process_frame
	quit(echecs)
