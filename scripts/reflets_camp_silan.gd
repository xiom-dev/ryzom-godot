extends RefCounted
# Reflets locaux sur les instances, sans modifier leurs maillages.
const MANIFESTE := "res://donnees/silan/reflets_camp.json"
const SHADER := preload("res://shaders/reflet_nel.gdshader")
var actif := true
var configuration: Dictionary = {}
var problemes: Array[String] = []
var surfaces: Array[Dictionary] = []
var cubes := {}
var racines := {}
var manifeste := MANIFESTE
var variantes := {}

func _init(chemin_manifeste: String = MANIFESTE) -> void:
	manifeste = chemin_manifeste

func appliquer(racine: Node3D, scene: String) -> int:
	if configuration.is_empty():
		if not FileAccess.file_exists(manifeste):
			return 0
		var document = JSON.parse_string(FileAccess.get_file_as_string(manifeste))
		if not document is Dictionary or document.get("version") != 1:
			_erreur("Manifeste des reflets invalide : " + manifeste)
			return 0
		configuration = document
	if not configuration.modeles.has(scene):
		return 0
	var modele: Dictionary = configuration.modeles[scene]
	if FileAccess.file_exists(scene) and FileAccess.get_sha256(scene) != modele.sha256_gltf:
		_erreur("Reflets obsoletes : refaire la preparation de " + manifeste)
		return 0
	var ident := racine.get_instance_id()
	if racines.has(ident):
		return 0
	var nombre := 0
	var meshes := racine.find_children("*", "MeshInstance3D", true, false)
	if racine is MeshInstance3D:
		meshes.append(racine)
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(i) as StandardMaterial3D
			if source == null or not modele.materiaux.has(source.resource_name):
				continue
			var params: Dictionary = modele.materiaux[source.resource_name]
			var cube := _cube(params.faces)
			if cube == null:
				continue
			var shader := _shader_pour_cull(source.cull_mode)
			var materiau := ShaderMaterial.new()
			materiau.resource_name = source.resource_name + "_reflet_nel"
			materiau.shader = shader
			materiau.set_shader_parameter("diffuse",source.albedo_texture)
			materiau.set_shader_parameter("reflet",cube)
			materiau.set_shader_parameter("intensite_reflet",1.0 if actif else 0.0)
			materiau.set_meta("silan_reflet_nel",true)
			surfaces.append({"racine":ident,"mesh":mesh,"indice":i,"materiau":materiau,
				"original":mesh.get_surface_override_material(i)})
			mesh.set_surface_override_material(i,materiau)
			nombre += 1
	if nombre:
		racines[ident] = true
		racine.tree_exiting.connect(_restaurer_racine.bind(ident),CONNECT_ONE_SHOT)
	return nombre

func _shader_pour_cull(mode: int) -> Shader:
	# Garder les faces du materiau deja corrige/valide dans Godot, y compris
	# les variantes du village qui sont affichees sans culling.
	if mode == BaseMaterial3D.CULL_BACK:
		return SHADER
	if not variantes.has(mode):
		var shader := Shader.new()
		shader.code = SHADER.code.replace("cull_back","cull_disabled" if mode == BaseMaterial3D.CULL_DISABLED else "cull_front")
		variantes[mode] = shader
	return variantes[mode]

func _cube(faces: Array) -> Cubemap:
	var cle := "|".join(faces)
	if cubes.has(cle):
		return cubes[cle]
	var images: Array[Image] = []
	for chemin: String in faces:
		var texture := load(chemin) as Texture2D
		if texture == null:
			_erreur("Texture de reflet absente : " + chemin)
			return null
		var image := texture.get_image().duplicate() as Image
		if image.is_compressed() and image.decompress() != OK:
			_erreur("Texture de reflet illisible : " + chemin)
			return null
		image.convert(Image.FORMAT_RGB8)
		image.generate_mipmaps()
		images.append(image)
	var cube := _creer_cube(images)
	if cube == null:
		return null
	cubes[cle] = cube
	return cube

func _creer_cube(images: Array[Image]) -> Cubemap:
	var cube := Cubemap.new()
	if images.size() != 6 or cube.create_from_images(images) != OK:
		_erreur("Creation de la cubemap impossible")
		return null
	return cube

func activer(valeur: bool) -> void:
	actif = valeur
	for s in surfaces:
		s.materiau.set_shader_parameter("intensite_reflet",1.0 if actif else 0.0)

func _restaurer_racine(ident: int) -> void:
	for i in range(surfaces.size()-1,-1,-1):
		var s: Dictionary = surfaces[i]
		if s.racine != ident:
			continue
		if is_instance_valid(s.mesh):
			s.mesh.set_surface_override_material(s.indice,s.original)
		surfaces.remove_at(i)
	racines.erase(ident)

func _erreur(texte: String) -> void:
	problemes.append(texte)
	push_warning(texte)
