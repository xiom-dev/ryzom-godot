extends RefCounted
# Essai 5 du banc d'essai (Winch Gate) : eau et rendu sous l'eau.
# Niveaux : 0 = eteint (eau provisoire du jeu, rien de l'essai en memoire),
# 1 = comme Ryzom, 2 = ameliore. Touche U dans la demo.
# Reproduit NeL (ryzomcore, branche main/atys-live, lu le 18/11) :
# water_shape.cpp (programmes de sommets inline : reflet R = 2(N.V)N - V,
# uv d'envmap centree MAD o[TEX2], R0, c[8], c[8] ; bumpMap0/1 qui defilent),
# water_model.cpp (setupMaterialNVertexShader : bump stage 0/1, envmap stage 2
# jour au-dessus / " dessous " _EnvMap[1] sous l'eau, alpha stage 3, blend
# srcalpha/invsrcalpha), water_height_map.cpp (vagues par carte de hauteur).
const SHADER_RYZOM := preload("res://shaders/eau_ryzom_silan.gdshader")
const SHADER_AMELIOREE := preload("res://shaders/eau_amelioree_silan.gdshader")
const SHADER_SOUS_EAU := preload("res://shaders/sous_eau_silan.gdshader")
const NOMS := ["éteint", "comme Ryzom", "amélioré"]
# Textures extraites par outils/preparer_eau_silan.py (donnees/silan/eau.json).
const TEXTURES := {
	"lac": {"jour": "waterenvmap", "nuit": "water_night_envmap", "dessous": "waterunderenvmap",
		"bump0": "waterbump", "bump1": "waterbump", "deplace": "waterdisplace"},
	"mare": {"jour": "ju_mares_envmap_day", "nuit": "ju_mares_envmap_night", "dessous": "watermaraisunderenvmap",
		"bump0": "ju_mares_bump", "bump1": "ju_mares_bump", "deplace": "waterdisplace"},
}
const SEUIL_LAC := 50000.0  # aire du polygone en m2 : le lac fait 800 x 480 m
var niveau := 0
var materiaux := {}             # Eau -> ShaderMaterial
var materiau_surface: ShaderMaterial = null  # materiau du premier eau, pour les controles
var textures := {}              # nom -> ImageTexture, chargees seulement a l'activation
var ecran_sous_eau: MeshInstance3D = null
var materiau_sous_eau: ShaderMaterial = null
var facteur_nuit := 0.25

func activer(racine: Node3D, valeur: int) -> void:
	niveau = clampi(valeur, 0, 2)
	if niveau == 0:
		for eau in racine.eaux:
			var surface := eau.get_node_or_null("Surface") as MeshInstance3D
			if surface != null:
				surface.material_override = null
		materiaux.clear()
		materiau_surface = null
		_liberer_textures()
		_detruire_ecran()
		return
	_charger_textures()
	for eau in racine.eaux:
		var mat := _materiau_pour(racine, eau)
		materiaux[eau] = mat
		var surface := eau.get_node_or_null("Surface") as MeshInstance3D
		if surface != null:
			surface.material_override = mat
	if not racine.eaux.is_empty():
		materiau_surface = materiaux[racine.eaux[0]]

func suivant(racine: Node3D) -> String:
	activer(racine, (niveau + 1) % 3)
	return NOMS[niveau]

func actualiser(racine: Node3D) -> void:
	# Appelee a chaque image par monde_silan.gd ; ne fait rien au niveau 0.
	if niveau == 0:
		return
	var vue := racine.get_viewport().get_camera_3d()
	if vue == null:
		return
	var espace := racine.get_world_3d().direct_space_state
	# Couche 2 : les Area3D Eau (monde_silan.gd pose collision_layer = 2).
	var requete := PhysicsPointQueryParameters3D.new()
	requete.position = vue.global_position
	requete.collision_mask = 2
	requete.collide_with_bodies = false
	requete.collide_with_areas = true
	var touches := espace.intersect_point(requete, 4)
	var sous_eau := not touches.is_empty()
	for eau in racine.eaux:
		var mat: ShaderMaterial = materiaux.get(eau)
		if mat != null:
			mat.set_shader_parameter("camera_sous_eau", sous_eau)
	if sous_eau and ecran_sous_eau == null:
		_creer_ecran(racine, touches[0])
	elif not sous_eau and ecran_sous_eau != null:
		_detruire_ecran()
	if materiau_sous_eau != null:
		materiau_sous_eau.set_shader_parameter("ondulation", 0.0 if niveau == 1 else 0.0016)

func _groupe(eau: Area3D) -> String:
	# Le lac (800 x 480 m) ou la mare (124 x 142 m), d'apres l'aire du polygone.
	var aire := 0.0
	var pts: PackedVector2Array = eau.polygone
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		aire += a.x * b.y - b.x * a.y
	return "lac" if absf(aire) * 0.5 > SEUIL_LAC else "mare"

func _materiau_pour(racine: Node3D, eau: Area3D) -> ShaderMaterial:
	var tex: Dictionary = TEXTURES[_groupe(eau)]
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_RYZOM if niveau == 1 else SHADER_AMELIOREE
	mat.set_shader_parameter("envmap_jour", textures[tex.jour])
	mat.set_shader_parameter("envmap_nuit", textures[tex.nuit])
	mat.set_shader_parameter("envmap_dessous", textures[tex.dessous])
	mat.set_shader_parameter("bump0", textures[tex.bump0])
	mat.set_shader_parameter("bump1", textures[tex.bump1])
	mat.set_shader_parameter("deplace", textures[tex.deplace])
	mat.set_shader_parameter("facteur_nuit", facteur_nuit)
	mat.set_shader_parameter("camera_sous_eau", false)
	var soleil := racine.get_node_or_null("Soleil") as DirectionalLight3D
	if soleil != null:
		mat.set_shader_parameter("vers_soleil", soleil.global_transform.basis.z.normalized())
	return mat

func _charger_textures() -> void:
	if not textures.is_empty():
		return
	for groupe in TEXTURES.values():
		for nom in groupe.values():
			if not textures.has(nom):
				textures[nom] = load("res://modeles/silan/eau/%s.png" % nom)

func _liberer_textures() -> void:
	for mat in materiaux.values():
		for p in ["envmap_jour", "envmap_nuit", "envmap_dessous", "bump0", "bump1", "deplace"]:
			mat.set_shader_parameter(p, null)
	textures.clear()

func _creer_ecran(racine: Node3D, touche: Dictionary) -> void:
	materiau_sous_eau = ShaderMaterial.new()
	materiau_sous_eau.shader = SHADER_SOUS_EAU
	materiau_sous_eau.render_priority = 100
	# Reflet " dessous " de l'eau qui contient la camera.
	var eau := touche.collider as Area3D
	var tex: Dictionary = TEXTURES[_groupe(eau)]
	materiau_sous_eau.set_shader_parameter("reflet_dessous", textures[tex.dessous])
	materiau_sous_eau.set_shader_parameter("hauteur_surface", eau.global_position.y)
	materiau_sous_eau.set_shader_parameter("ondulation", 0.0 if niveau == 1 else 0.0016)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	# Jamais ecarte par la camera : le shader place lui-meme le quad a l'ecran.
	quad.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	ecran_sous_eau = MeshInstance3D.new()
	ecran_sous_eau.name = "SousEau"
	ecran_sous_eau.mesh = quad
	ecran_sous_eau.material_override = materiau_sous_eau
	ecran_sous_eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(ecran_sous_eau)

func _detruire_ecran() -> void:
	if ecran_sous_eau != null:
		ecran_sous_eau.queue_free()
	ecran_sous_eau = null
	materiau_sous_eau = null
