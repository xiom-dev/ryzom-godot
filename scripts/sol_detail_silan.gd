extends RefCounted
# Les tables sont lues sur le CPU. Le rendu utilise StandardMaterial3D,
# comme le sol d'origine ; aucun shader de decodage des tuiles n'est applique.
const MANIFESTE := "res://donnees/silan/sol_detail.json"
const RAYON_HD := 80.0
const MAX_PATCHES_HD := 24
const TAILLE_TUILE := 128
# Budget maximal d'upload RGBA8 avec mipmaps. Les textures RGB8 occupent
# moins sur le CPU, mais certains pilotes les stockent en RGBA8 sur le GPU.
const MAX_OCTETS_HD := 256 * 1048576
# Essai 1 du banc d'essai (Winch Gate) : relief des tuiles de roche.
# Hauteurs par tuile (outils/preparer_relief_silan.py), assemblees comme les
# diffuses, puis converties en carte de relief du patch. Eteint par defaut ;
# eteint = aucune hauteur ni carte de relief gardee en memoire.
const MANIFESTE_RELIEF := "res://donnees/silan/relief.json"
const FORCE_RELIEF := 12.0
var relief := false
var hauteurs := {}
var cache_relief := {"images": {}, "tuiles": {}, "superpositions": {}}
var plat: Image = null
var mesures_relief := {"cartes": 0, "octets": 0, "usec": 0}
var actif := true
var detaille := true
var surfaces: Array[Dictionary] = []
var problemes: Array[String] = []
var configuration: Dictionary = {}
var images := {}
var tuiles := {}
var masques := {}
var superpositions := {}
var patches_visibles: Array[Dictionary] = []

func appliquer(racine: Node3D) -> int:
	if not surfaces.is_empty() or not FileAccess.file_exists(MANIFESTE):
		return 0
	var document = JSON.parse_string(FileAccess.get_file_as_string(MANIFESTE))
	if not document is Dictionary or document.get("version") != 4:
		_erreur("Sol HD a preparer : python3 outils/preparer_sol_detail_silan.py --convertir")
		return 0
	for paire in [["terrain", "sha256_terrain"], ["binaire", "sha256_binaire"]]:
		var chemin: String = document[paire[0]]
		if FileAccess.file_exists(chemin) and FileAccess.get_sha256(chemin) != document[paire[1]]:
			_erreur("Sol HD obsolete : refaire la preparation du sol")
			return 0
	configuration = document
	if FileAccess.file_exists(MANIFESTE_RELIEF):
		var document_relief = JSON.parse_string(FileAccess.get_file_as_string(MANIFESTE_RELIEF))
		if document_relief is Dictionary and document_relief.get("version") == 1:
			for entree: Dictionary in document_relief.tuiles:
				hauteurs[int(entree.numero)] = entree
	for mesh: MeshInstance3D in racine.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var base := mesh.get_active_material(i) as StandardMaterial3D
			if base == null or base.albedo_texture == null or not configuration.zones.has(base.albedo_texture.resource_path):
				continue
			var zone: Dictionary = configuration.zones[base.albedo_texture.resource_path]
			var texture := load(zone.indices) as Texture2D
			if texture == null:
				_erreur("Table du sol absente : " + str(zone.indices))
				continue
			var table := texture.get_image()
			var texture_lointaine := load(zone.lointain_personnalise) as Texture2D
			if texture_lointaine == null:
				_erreur("Sol lointain personnalise absent : " + str(zone.lointain_personnalise))
				return 0
			var fond := base.duplicate() as StandardMaterial3D
			fond.albedo_texture = texture_lointaine
			var transitions: Array[Image] = []
			for chemin: String in zone.transitions:
				var couche := load(chemin) as Texture2D
				if couche == null:
					_erreur("Table de transition absente : " + chemin)
					return 0
				transitions.append(couche.get_image())
			surfaces.append({"mesh": mesh, "indice": i, "base": base, "base_personnalisee": fond, "zone": zone,
				"override_origine": mesh.get_surface_override_material(i),
				"table": table, "transitions": transitions, "patches": [], "visible": mesh.visible,
				"boite": mesh.global_transform * mesh.get_aabb()})
	racine.tree_exiting.connect(restaurer, CONNECT_ONE_SHOT)
	activer(actif)
	return surfaces.size()

func _fond(surface: Dictionary) -> StandardMaterial3D:
	return surface.base_personnalisee if actif else surface.base

func _distance(boite: AABB, position: Vector3) -> float:
	var x := clampf(position.x, boite.position.x, boite.end.x)
	var z := clampf(position.z, boite.position.z, boite.end.z)
	return Vector2(x - position.x, z - position.z).length()

func actualiser(position: Vector3, budget: int = 1) -> int:
	# Une fabrication par image au maximum : pas de blocage pour toute la carte.
	patches_visibles.clear()
	if not detaille:
		return 0
	var candidates: Array[Dictionary] = []
	for surface in surfaces:
		if not is_instance_valid(surface.mesh):
			continue
		var distance := _distance(surface.boite, position)
		if distance > RAYON_HD + 40.0:
			_liberer(surface)
			continue
		if distance > RAYON_HD:
			continue
		if surface.patches.is_empty():
			_decouper(surface)
		for patch in surface.patches:
			patch.distance = _distance(patch.boite, position)
			if patch.distance <= RAYON_HD and patch.ordres.x > 0:
				candidates.append(patch)
	candidates.sort_custom(func(a, b): return a.distance < b.distance)
	var choisis := {}
	var octets := 0
	for patch in candidates:
		if patches_visibles.size() >= MAX_PATCHES_HD:
			break
		var cout := _octets_patch(patch.ordres) * (2 if relief and _a_roche(patch) else 1)
		if octets+cout > MAX_OCTETS_HD:
			continue
		octets += cout
		choisis[patch.visuel.get_instance_id()] = true
		patches_visibles.append(patch)
	for surface in surfaces:
		for patch in surface.patches:
			if not choisis.has(patch.visuel.get_instance_id()):
				patch.visuel.material_override = patch.fond
				patch.materiau_hd = null
				patch.profil = -1
	var fabriques := 0
	for patch in patches_visibles:
		if patch.profil == _profil(patch):
			continue
		if fabriques >= budget:
			break
		var image := image_patch(patch.table, patch.case_patch, patch.ordres, actif, patch.transitions)
		if image == null:
			continue
		image.generate_mipmaps()
		# Le compresseur BC/S3TC est fourni par l'editeur, pas par les
		# modeles d'export officiels. Un echec relancait la composition a
		# chaque image. L'upload non compresse fonctionne aussi en release,
		# conserve les pixels HD et reste borne par MAX_OCTETS_HD.
		var mat := patch.base.duplicate() as StandardMaterial3D
		mat.resource_name = patch.base.resource_name + "_hd"
		mat.albedo_texture = ImageTexture.create_from_image(image)
		mat.texture_repeat = false
		# Les UV d'origine sont conserves ; cette transformation les cadre
		# sur le patch complet, sans retrouver des numeros dans un shader.
		var dimensions := Vector2(patch.ordres) * 8.0
		var origine := Vector2(patch.case_patch) * 130.0 + Vector2.ONE
		mat.uv1_scale = Vector3(patch.taille_atlas / dimensions.x, patch.taille_atlas / dimensions.y, 1)
		mat.uv1_offset = Vector3(-origine.x / dimensions.x, -origine.y / dimensions.y, 0)
		# Le relief suit les memes UV que la diffuse (uv1_scale / uv1_offset).
		if relief and _a_roche(patch):
			var normale := image_relief(patch.table, patch.case_patch, patch.ordres, actif, patch.transitions)
			if normale != null:
				mat.normal_enabled = true
				mat.normal_texture = ImageTexture.create_from_image(normale)
		patch.materiau_hd = mat
		patch.visuel.material_override = mat
		patch.profil = _profil(patch)
		fabriques += 1
	return fabriques

func _profil(patch: Dictionary) -> int:
	# Un patch sans roche ne change pas avec le relief : pas de reconstruction.
	return int(actif) + 2 * int(relief and _a_roche(patch))

func _a_roche(patch: Dictionary) -> bool:
	if hauteurs.is_empty():
		return false
	if not patch.has("roche"):
		patch.roche = compter_roche(patch.table, patch.case_patch, patch.ordres, patch.transitions) > 0
	return patch.roche

func compter_roche(table: Image, cellule: Vector2i, ordres: Vector2i, transitions: Array[Image] = []) -> int:
	# Tuiles du patch qui ont une hauteur, en dessous ou en transition.
	var nombre := 0
	for y in ordres.y:
		for x in ordres.x:
			var adresse := cellule*18 + Vector2i(x+1, y+1)
			if hauteurs.has(roundi(table.get_pixelv(adresse).r * 255.0) - 1):
				nombre += 1
				continue
			for couche: Image in transitions:
				var donnees := couche.get_pixelv(adresse)
				if donnees.r > 0 and hauteurs.has(roundi(donnees.r * 255.0) - 1):
					nombre += 1
					break
	return nombre

func image_relief(table: Image, cellule: Vector2i, ordres: Vector2i, personnalise: bool, transitions: Array[Image] = []) -> Image:
	var debut := Time.get_ticks_usec()
	var image := image_patch(table, cellule, ordres, personnalise, transitions, true)
	if image == null:
		return null
	# Convention OpenGL (vert vers le haut de l'image), celle de Godot.
	image.bump_map_to_normal_map(FORCE_RELIEF)
	image.generate_mipmaps()
	mesures_relief.cartes += 1
	mesures_relief.octets += _octets_patch(ordres)
	mesures_relief.usec += Time.get_ticks_usec() - debut
	return image

func activer_relief(valeur: bool) -> void:
	if relief == valeur:
		return
	relief = valeur
	for surface in surfaces:
		for patch in surface.patches:
			if not _a_roche(patch):
				continue
			if relief:
				# Refait au rythme normal ; la diffuse reste affichee en attendant.
				patch.profil = -1
			elif patch.materiau_hd != null:
				patch.materiau_hd.normal_enabled = false
				patch.materiau_hd.normal_texture = null
				patch.profil = _profil(patch)
	if not relief:
		for cache: Dictionary in cache_relief.values():
			cache.clear()
		plat = null

func _plat() -> Image:
	# Tuile sans roche : hauteur constante, donc aucun relief.
	if plat == null:
		plat = Image.create(TAILLE_TUILE, TAILLE_TUILE, false, Image.FORMAT_RGBA8)
		plat.fill(Color(0.5, 0.5, 0.5, 1.0))
	return plat

func _octets_patch(ordres: Vector2i) -> int:
	var dimensions := ordres*TAILLE_TUILE
	var pixels := 0
	while true:
		pixels += dimensions.x*dimensions.y
		if dimensions == Vector2i.ONE:
			break
		dimensions = Vector2i(maxi(1, dimensions.x/2), maxi(1, dimensions.y/2))
	return pixels*4

func _decouper(surface: Dictionary) -> void:
	var source: MeshInstance3D = surface.mesh
	var arrays := source.mesh.surface_get_arrays(surface.indice)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var taille: float = surface.zone.taille_atlas_origine
	var groupes := {}
	for i in range(0, indices.size(), 3):
		# L'import comprime legerement les UV. Leurs positions en pixels
		# sont entieres dans le terrain source ; les arrondir pour le groupage.
		var cellule := Vector2i(((uv[indices[i]] * taille).round() / 130.0).floor())
		if not groupes.has(cellule):
			groupes[cellule] = PackedInt32Array()
		for j in 3:
			groupes[cellule].append(indices[i+j])
	for cellule: Vector2i in groupes:
		var sommets: Array[int] = []
		var conversion := {}
		var nouveaux_indices := PackedInt32Array()
		for ancien: int in groupes[cellule]:
			if not conversion.has(ancien):
				conversion[ancien] = sommets.size()
				sommets.append(ancien)
			nouveaux_indices.append(conversion[ancien])
		var nouveaux := []
		nouveaux.resize(Mesh.ARRAY_MAX)
		for canal in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT,
				Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if arrays[canal] == null or arrays[canal].is_empty():
				continue
			var destination = arrays[canal].duplicate()
			destination.resize(0)
			for sommet: int in sommets:
				if canal == Mesh.ARRAY_TANGENT:
					for k in 4:
						destination.append(arrays[canal][sommet*4+k])
				else:
					destination.append(arrays[canal][sommet])
			nouveaux[canal] = destination
		nouveaux[Mesh.ARRAY_INDEX] = nouveaux_indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, nouveaux)
		mesh.surface_set_material(0, surface.base)
		var visuel := MeshInstance3D.new()
		visuel.name = "SolPatch_%d_%d" % [cellule.x, cellule.y]
		visuel.mesh = mesh
		visuel.material_override = _fond(surface)
		visuel.transform = source.transform
		visuel.cast_shadow = source.cast_shadow
		source.get_parent().add_child(visuel)
		var adresse := cellule*18 + Vector2i.ONE
		var ordres := Vector2i.ZERO
		if adresse.x < surface.table.get_width() and adresse.y < surface.table.get_height():
			var donnees: Color = surface.table.get_pixelv(adresse)
			var code := roundi(donnees.b * 255.0)
			if donnees.r > 0:
				ordres = Vector2i(code % 16 + 1, code / 16 + 1)
		surface.patches.append({"visuel": visuel, "base": surface.base, "fond": _fond(surface),
			"materiau_hd": null, "profil": -1, "ordres": ordres,
			"case_patch": cellule, "taille_atlas": taille, "table": surface.table,
			"transitions": surface.transitions,
			"boite": visuel.global_transform * visuel.get_aabb(), "distance": INF})
	source.visible = false

func image_patch(table: Image, cellule: Vector2i, ordres: Vector2i, personnalise: bool, transitions: Array[Image] = [], hauteur := false) -> Image:
	# hauteur : memes tuiles, quarts, rotations et transitions, mais avec les
	# cartes de hauteur du relief a la place des diffuses.
	var image := Image.create(ordres.x * TAILLE_TUILE, ordres.y * TAILLE_TUILE, false, Image.FORMAT_RGBA8)
	for y in ordres.y:
		for x in ordres.x:
			var adresse := cellule*18 + Vector2i(x+1, y+1)
			var couleur := table.get_pixelv(adresse)
			var numero := roundi(couleur.r * 255.0) - 1
			var quart := roundi(couleur.g * 255.0)
			var rotation := roundi(couleur.a * 255.0)
			var tuile := _tuile(numero, quart, personnalise, rotation, hauteur)
			if tuile == null:
				return null
			var destination := Vector2i(x, y) * TAILLE_TUILE
			var rectangle := Rect2i(Vector2i.ZERO, tuile.get_size())
			image.blit_rect(tuile, rectangle, destination)
			for couche: Image in transitions:
				var donnees := couche.get_pixelv(adresse)
				if donnees.r == 0:
					continue
				var dessus := _superposition(donnees, personnalise, hauteur)
				if dessus == null:
					return null
				image.blend_rect(dessus, rectangle, destination)
	image.convert(Image.FORMAT_RGB8)
	return image

func _tuile(numero: int, quart: int, personnalise: bool, rotation: int = 0, hauteur := false) -> Image:
	if numero < 0 or numero >= configuration.textures.size() or quart < 0 or quart > 4:
		_erreur("Reference de tuile HD invalide")
		return null
	if hauteur and not hauteurs.has(numero):
		return _plat()
	var cache: Dictionary = cache_relief.tuiles if hauteur else tuiles
	var sources: Dictionary = cache_relief.images if hauteur else images
	var cle := "%d:%d:%d:%d" % [numero, quart, int(personnalise), rotation]
	if cache.has(cle):
		return cache[cle]
	var entree: Dictionary = hauteurs[numero] if hauteur else configuration.textures[numero]
	var chemin: String
	if hauteur:
		chemin = entree.hauteur_personnalisee if personnalise else entree.hauteur_origine
	else:
		chemin = entree.image_personnalisee if personnalise else entree.image_origine
	if not sources.has(chemin):
		var texture := load(chemin) as Texture2D
		if texture == null:
			_erreur(("Hauteur de roche absente : " if hauteur else "Diffuse du sol absente : ") + chemin)
			return null
		var image := texture.get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		sources[chemin] = image
	var image: Image = sources[chemin]
	if quart < 4:
		var taille := image.get_size() / 2
		var origines := [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0)]
		image = image.get_region(Rect2i(origines[quart] * taille, taille))
	if image.get_size() != Vector2i(TAILLE_TUILE, TAILLE_TUILE):
		image = image.duplicate()
		image.resize(TAILLE_TUILE, TAILLE_TUILE, Image.INTERPOLATE_LANCZOS)
	if rotation:
		image = image.duplicate()
		for i in rotation:
			image.rotate_90(COUNTERCLOCKWISE)
	if cache.size() >= 256:
		cache.erase(cache.keys()[0])
	cache[cle] = image
	return image

func _superposition(donnees: Color, personnalise: bool, hauteur := false) -> Image:
	var numero := roundi(donnees.r * 255.0) - 1
	var masque := roundi(donnees.g * 255.0) - 1
	var rotation := roundi(donnees.b * 255.0)
	var rotation_alpha := roundi(donnees.a * 255.0)
	if masque < 0 or masque >= configuration.masques.size():
		_erreur("Masque de transition invalide")
		return null
	var cle := "%d:%d:%d:%d:%d" % [numero, masque, rotation, rotation_alpha, int(personnalise)]
	var cache: Dictionary = cache_relief.superpositions if hauteur else superpositions
	if cache.has(cle):
		return cache[cle]
	var cle_alpha := "%d:%d" % [masque, rotation_alpha]
	if not masques.has(cle_alpha):
		var texture := load(configuration.masques[masque].image) as Texture2D
		if texture == null:
			_erreur("Image du masque de transition absente")
			return null
		var alpha := texture.get_image().duplicate() as Image
		alpha.convert(Image.FORMAT_L8)
		alpha.resize(TAILLE_TUILE, TAILLE_TUILE, Image.INTERPOLATE_BILINEAR)
		for i in rotation_alpha:
			alpha.rotate_90(COUNTERCLOCKWISE)
		masques[cle_alpha] = alpha.get_data()
	var tuile := _tuile(numero, 4, personnalise, rotation, hauteur)
	if tuile == null:
		return null
	var pixels := tuile.get_data()
	var alphas: PackedByteArray = masques[cle_alpha]
	for i in alphas.size():
		pixels[i*4+3] = alphas[i]
	var image := Image.create_from_data(TAILLE_TUILE, TAILLE_TUILE, false, Image.FORMAT_RGBA8, pixels)
	if cache.size() >= 128:
		cache.erase(cache.keys()[0])
	cache[cle] = image
	return image

func activer(valeur: bool) -> void:
	var changement := actif != valeur
	actif = valeur
	for surface in surfaces:
		var fond := _fond(surface)
		if is_instance_valid(surface.mesh):
			surface.mesh.set_surface_override_material(surface.indice, fond)
		for patch in surface.patches:
			patch.fond = fond
			if changement:
				# La palette change tout de suite ; le detail revient ensuite
				# au rythme normal, sans conserver l'ancien profil au premier plan.
				patch.materiau_hd = null
				patch.profil = -1
			if patch.materiau_hd == null:
				patch.visuel.material_override = fond

func afficher_detaille(valeur: bool) -> void:
	detaille = valeur
	for surface in surfaces:
		if is_instance_valid(surface.mesh):
			surface.mesh.visible = surface.visible if not detaille or surface.patches.is_empty() else false
		for patch in surface.patches:
			patch.visuel.visible = detaille

func _liberer(surface: Dictionary) -> void:
	if surface.patches.is_empty():
		return
	for patch in surface.patches:
		patch.visuel.visible = false
		patch.visuel.queue_free()
	surface.patches.clear()
	surface.mesh.visible = surface.visible

func restaurer() -> void:
	for surface in surfaces:
		if is_instance_valid(surface.mesh):
			_liberer(surface)
			surface.mesh.set_surface_override_material(surface.indice, surface.override_origine)
	patches_visibles.clear()

func _erreur(texte: String) -> void:
	problemes.append(texte)
	push_warning(texte)
