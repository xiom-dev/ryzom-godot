extends RefCounted
# Surfaces remplacees localement sur les instances, jamais dans le maillage
# partage. Les bases sont corrigees d'apres les etats alpha NeL avant F7.
const MANIFESTE := "res://donnees/silan/eclairage_village.json"
const SHADER := preload("res://shaders/lightmap_nel.gdshader")
const SHADER_DOUBLE := preload("res://shaders/lightmap_nel_double.gdshader")
const SHADER_FRONT := preload("res://shaders/lightmap_nel_front.gdshader")
# Eclairage dynamique par defaut, suivant la comparaison visuelle de Ludo.
var actif := false
var surfaces: Array[Dictionary] = []
var problemes: Array[String] = []
var configuration: Dictionary = {}
var textures := {}
var materiaux := {}
var materiaux_base := {}
var surfaces_base: Array[Dictionary] = []

func appliquer(racine: Node3D) -> int:
	if configuration.is_empty():
		if not FileAccess.file_exists(MANIFESTE):
			_erreur("Lightmaps du village non preparees : lancer python3 outils/preparer_lightmaps_village.py")
			return 0
		var document = JSON.parse_string(FileAccess.get_file_as_string(MANIFESTE))
		if not document is Dictionary or document.get("version") != 1:
			_erreur("Manifeste d'eclairage du village invalide")
			return 0
		# Un export contient la scene importee, pas necessairement le glTF source.
		# Controler la provenance quand la source est accessible. L'exporteur
		# verifie egalement cette empreinte avant de construire les paquets.
		var source_gltf: String = document.get("source_gltf", "")
		if FileAccess.file_exists(source_gltf) and FileAccess.get_sha256(source_gltf) != document.get("sha256_gltf", ""):
			_erreur("Lightmaps obsoletes : relancer python3 outils/preparer_lightmaps_village.py")
			return 0
		configuration = document
	if not configuration.has("visibilite_materiaux"):
		_erreur("Visibilite du village non preparee : lancer python3 outils/preparer_lightmaps_village.py")
		return 0
	var meshes := racine.find_children("*", "MeshInstance3D", true, false)
	if racine is MeshInstance3D:
		meshes.append(racine)
	var avant := surfaces.size()
	for m: MeshInstance3D in meshes:
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var source := m.get_active_material(i)
			if source == null:
				continue
			var deja_present := false
			for s in surfaces_base:
				if s.mesh == m and s.indice == i:
					deja_present = true
			if deja_present:
				continue
			if not configuration.visibilite_materiaux.has(source.resource_name):
				continue
			var base := _base(source)
			if base == null:
				continue
			surfaces_base.append({"mesh":m,"indice":i,"source":source,"base":base})
			m.set_surface_override_material(i,base)
			if not configuration.materiaux.has(source.resource_name):
				continue
			var arrays := m.mesh.surface_get_arrays(i)
			if arrays[Mesh.ARRAY_TEX_UV2] == null or arrays[Mesh.ARRAY_TEX_UV2].is_empty():
				_erreur("UV2 Godot absents : " + source.resource_name)
				continue
			var materiau := _materiau(source.resource_name,base)
			if materiau == null:
				continue
			surfaces.append({"mesh":m,"indice":i,"original":base,
				"lightmap":materiau,"nom":source.resource_name})
			if actif:
				m.set_surface_override_material(i,materiau)
	return surfaces.size() - avant

func activer(valeur: bool) -> void:
	actif = valeur
	for s in surfaces:
		if is_instance_valid(s.mesh):
			s.mesh.set_surface_override_material(s.indice,s.lightmap if actif else s.original)

func _base(source: Material) -> StandardMaterial3D:
	if not source is StandardMaterial3D:
		_erreur("Materiau de base du village non pris en charge : " + source.resource_name)
		return null
	var cle := source.get_instance_id()
	if materiaux_base.has(cle):
		return materiaux_base[cle]
	var base := source.duplicate() as StandardMaterial3D
	var params: Dictionary = configuration.visibilite_materiaux[source.resource_name]
	match params.mode_alpha:
		"MASK":
			base.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		"BLEND":
			base.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_:
			base.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	base.alpha_scissor_threshold = params.seuil_alpha
	# Garder les deux faces du modele importe pour ne pas retirer de pans de
	# toiture. Seul l'etat alpha fautif est corrige, sans toucher aux textures.
	materiaux_base[cle] = base
	return base

func _materiau(nom: String, source: Material) -> ShaderMaterial:
	# F7 remplace l'eclairage, pas les regles de visibilite du modele importe.
	# La base fournie a deja retrouve l'opacite indiquee par NeL ; F7 ne doit
	# pas recopier le MASK generalise et incorrect de l'ancien glTF.
	if not source is BaseMaterial3D:
		_erreur("Visibilite du materiau source non prise en charge : " + nom)
		return null
	if source.transparency not in [BaseMaterial3D.TRANSPARENCY_DISABLED,BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR]:
		_erreur("Transparence source non prise en charge : " + nom)
		return null
	var cle := "%s:%d" % [nom,source.get_instance_id()]
	if materiaux.has(cle):
		return materiaux[cle]
	var params: Dictionary = configuration.materiaux[nom]
	var base := _texture(params.diffuse)
	var cartes: Array[Texture2D] = []
	for chemin: String in params.lightmaps:
		var tex := _texture(chemin)
		if tex == null:
			return null
		cartes.append(tex)
	if base == null or cartes.size() != 3:
		_erreur("Textures manquantes : " + nom)
		return null
	var m := ShaderMaterial.new()
	m.resource_name = nom + "_lightmap_nel"
	m.set_meta("silan_materiau_base",source)
	match source.cull_mode:
		BaseMaterial3D.CULL_DISABLED:
			m.shader = SHADER_DOUBLE
		BaseMaterial3D.CULL_FRONT:
			m.shader = SHADER_FRONT
		_:
			m.shader = SHADER
	m.set_shader_parameter("diffuse",base)
	for i in 3:
		m.set_shader_parameter("lightmap_%d" % i,cartes[i])
		m.set_shader_parameter("facteur_%d" % i,_rgb(params.facteurs[i]))
		m.set_shader_parameter("lmc_ambient_%d" % i,_rgb(params.lmc_ambient[i]))
		m.set_shader_parameter("lmc_diffuse_%d" % i,_rgb(params.lmc_diffuse[i]))
	m.set_shader_parameter("gain",params.gain)
	m.set_shader_parameter("alpha_test",source.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR)
	m.set_shader_parameter("seuil_alpha",source.alpha_scissor_threshold)
	m.set_shader_parameter("facteur_alpha",source.albedo_color.a)
	materiaux[cle] = m
	return m

func _texture(chemin: String) -> Texture2D:
	if textures.has(chemin):
		return textures[chemin]
	var resultat: Texture2D
	if ResourceLoader.exists(chemin, "Texture2D"):
		resultat = load(chemin) as Texture2D
	else:
		# Les trois nouveaux PNG restent utilisables avant le premier --import.
		# Ne pas fabriquer de .import ni de chemin de cache a la main.
		var im := Image.load_from_file(chemin)
		if im != null and not im.is_empty():
			im.generate_mipmaps()
			resultat = ImageTexture.create_from_image(im)
	if resultat == null:
		_erreur("Texture d'eclairage illisible : " + chemin)
		return null
	textures[chemin] = resultat
	return resultat

func _rgb(v: Array) -> Vector3:
	return Vector3(v[0],v[1],v[2])

func _erreur(texte: String) -> void:
	problemes.append(texte)
	push_warning(texte)
