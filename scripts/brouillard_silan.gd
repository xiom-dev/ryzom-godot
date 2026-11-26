extends RefCounted
# Essai 2 du banc d'essai (Winch Gate) : brouillard dynamique et dense.
# Niveaux : 0 = eteint (ni passe ni texture en memoire), 1 = bas (3 pas),
# 2 = haut (6 pas). F1 dans la demo passe au niveau suivant.
const SHADER := preload("res://shaders/brouillard_silan.gdshader")
const PAS := [0, 3, 6]
const NOMS := ["éteint", "bas", "haut"]
const TAILLE_BRUIT := 256
var niveau := 0
var ecran: MeshInstance3D = null
var materiau: ShaderMaterial = null

func activer(racine: Node3D, valeur: int) -> void:
	niveau = clampi(valeur, 0, 2)
	if niveau == 0:
		if ecran != null:
			ecran.queue_free()
		ecran = null
		materiau = null
		return
	if ecran == null:
		_creer(racine)
	materiau.set_shader_parameter("pas", PAS[niveau])

func suivant(racine: Node3D) -> String:
	activer(racine, (niveau + 1) % 3)
	return NOMS[niveau]

func _creer(racine: Node3D) -> void:
	# Bruit raccordable sur ses bords : les nappes se repetent sans couture.
	var source := FastNoiseLite.new()
	source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	source.frequency = 0.012
	source.fractal_octaves = 3
	var image := source.get_seamless_image(TAILLE_BRUIT, TAILLE_BRUIT)
	image.convert(Image.FORMAT_L8)
	image.generate_mipmaps()
	materiau = ShaderMaterial.new()
	materiau.shader = SHADER
	materiau.set_shader_parameter("bruit", ImageTexture.create_from_image(image))
	# Dessine apres les autres objets transparents.
	materiau.render_priority = 100
	var soleil := racine.get_node_or_null("Soleil") as DirectionalLight3D
	if soleil != null:
		materiau.set_shader_parameter("vers_soleil", soleil.global_transform.basis.z.normalized())
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	# Jamais ecarte par la camera : le shader place lui-meme le quad a l'ecran.
	quad.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	ecran = MeshInstance3D.new()
	ecran.name = "Brouillard"
	ecran.mesh = quad
	ecran.material_override = materiau
	ecran.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(ecran)
