extends RefCounted
# Change les textures diffuses ; la geometrie, les UV et l'eclairage restent
# ceux de la carte. Le profil d'origine est restaure a la sortie de la scene.
const MANIFESTE := "res://donnees/silan/textures_personnalisees.json"
var actif := true
var problemes: Array[String] = []
var liens: Array[Dictionary] = []
var configuration: Dictionary = {}
var textures := {}
var connus := {}
var racine_surveillee: WeakRef

func appliquer(racine: Node3D, variantes: Array = []) -> int:
	if configuration.is_empty():
		if not FileAccess.file_exists(MANIFESTE):
			return 0
		var document = JSON.parse_string(FileAccess.get_file_as_string(MANIFESTE))
		if not document is Dictionary or document.get("version") != 1:
			_erreur("Profil de textures personnalisees invalide")
			return 0
		configuration = document
	if racine_surveillee == null:
		racine_surveillee = weakref(racine)
		racine.tree_exiting.connect(activer.bind(false), CONNECT_ONE_SHOT)
	var avant := liens.size()
	var noeuds := racine.find_children("*", "GeometryInstance3D", true, false)
	if racine is GeometryInstance3D:
		noeuds.append(racine)
	for noeud: GeometryInstance3D in noeuds:
		var mesh: Mesh
		if noeud is MeshInstance3D:
			mesh = noeud.mesh
		elif noeud is MultiMeshInstance3D and noeud.multimesh != null:
			mesh = noeud.multimesh.mesh
		if mesh == null:
			continue
		_enregistrer(noeud.material_override)
		for i in mesh.get_surface_count():
			_enregistrer(mesh.surface_get_material(i))
			if noeud is MeshInstance3D:
				_enregistrer(noeud.get_surface_override_material(i))
	# F7 peut activer ces materiaux apres le chargement du profil : les
	# enregistrer aussi lorsqu'ils ne sont pas affiches au demarrage.
	for materiau: Material in variantes:
		_enregistrer(materiau)
	return liens.size() - avant

func _enregistrer(materiau: Material) -> void:
	if materiau == null or connus.has(materiau.get_instance_id()):
		return
	if materiau is ShaderMaterial and materiau.has_meta("silan_materiau_base"):
		# La base opaque corrigee est affichee lorsque F7 est desactive.
		_enregistrer(materiau.get_meta("silan_materiau_base"))
	var originale: Texture2D
	var est_shader := materiau is ShaderMaterial
	if materiau is BaseMaterial3D:
		originale = materiau.albedo_texture
	elif est_shader and materiau.shader != null:
		var noms: Array = materiau.shader.get_shader_uniform_list().map(func(x): return x.name)
		if not noms.has("diffuse"):
			return
		originale = materiau.get_shader_parameter("diffuse") as Texture2D
	if originale == null or not configuration.textures.has(originale.resource_path):
		return
	var chemin: String = configuration.textures[originale.resource_path].personnalisee
	if not textures.has(chemin):
		if not ResourceLoader.exists(chemin,"Texture2D"):
			_erreur("Texture personnalisee absente : " + chemin)
			return
		textures[chemin] = load(chemin) as Texture2D
	if textures[chemin] == null:
		_erreur("Texture personnalisee illisible : " + chemin)
		return
	connus[materiau.get_instance_id()] = true
	var lien := {"materiau": materiau, "originale": originale,
		"personnalisee": textures[chemin], "shader": est_shader}
	liens.append(lien)
	_affecter(lien,actif)

func activer(valeur: bool) -> void:
	actif = valeur
	for lien in liens:
		_affecter(lien,valeur)

func _affecter(lien: Dictionary, personnalise: bool) -> void:
	var texture: Texture2D = lien.personnalisee if personnalise else lien.originale
	if lien.shader:
		lien.materiau.set_shader_parameter("diffuse",texture)
	else:
		lien.materiau.albedo_texture = texture

func _erreur(texte: String) -> void:
	problemes.append(texte)
	push_warning(texte)
