extends CharacterBody3D
# Plante de la faune (Slaveni, Cratcha) : un seul clip natif "repos", aucune
# marche. Meme interface que yubo_silan.gd pour les populations et le ciblage.
@export var graine := 1
@export var rayon_promenade := 0.0
@export var nom_affiche := "Plante"
@export var modele: PackedScene
@export var rayon_collision := 0.6
@export var echelle_variante := 1.0
var origine := Vector3.ZERO
var selectionne := false
var en_pause := false
var eaux_interdites: Array[Dictionary] = []
var problemes: Array[String] = []
var apparence: Node3D
var lecteur: AnimationPlayer
var anneau: MeshInstance3D


func _ready() -> void:
	origine = global_position
	collision_layer = 2
	collision_mask = 0
	set_physics_process(false)
	if modele == null:
		_erreur("Modele absent : " + nom_affiche)
		return
	apparence = modele.instantiate()
	apparence.name = "Apparence"
	add_child(apparence)
	apparence.scale = Vector3.ONE*echelle_variante
	rayon_collision *= echelle_variante
	# Orientation et phase du clip tirees de la graine : un groupe ne bouge
	# pas a l'unisson et reapparait identique.
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine
	apparence.rotation.y = hasard.randf()*TAU
	lecteur = apparence.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if lecteur == null or not lecteur.has_animation(&"repos"):
		_erreur("Animation absente : %s / repos" % nom_affiche)
		return
	var clip: Animation = lecteur.get_animation(&"repos")
	clip.loop_mode = Animation.LOOP_LINEAR
	lecteur.play(&"repos")
	lecteur.seek(hasard.randf()*clip.length, true)
	var hauteur := 0.64
	for mesh: MeshInstance3D in apparence.find_children("*", "MeshInstance3D", true, false):
		var boite: AABB = global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		hauteur = maxf(hauteur, boite.end.y)
	var capsule := CapsuleShape3D.new()
	capsule.radius = rayon_collision
	hauteur = maxf(hauteur, rayon_collision*2.0)
	capsule.height = hauteur
	var forme := CollisionShape3D.new()
	forme.name = "Collision"
	forme.shape = capsule
	forme.position.y = hauteur*0.5
	add_child(forme)
	_creer_anneau()


func _creer_anneau() -> void:
	anneau = MeshInstance3D.new()
	anneau.name = "Selection"
	var cercle := TorusMesh.new()
	cercle.inner_radius = rayon_collision+0.16
	cercle.outer_radius = rayon_collision+0.21
	cercle.rings = 24
	cercle.ring_segments = 8
	var materiau := StandardMaterial3D.new()
	materiau.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	materiau.albedo_color = Color(1, 0.8, 0.12)
	cercle.material = materiau
	anneau.mesh = cercle
	anneau.position.y = 0.02
	anneau.scale.y = 0.2
	anneau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anneau.visible = selectionne
	add_child(anneau)


func cibler(valeur: bool) -> void:
	selectionne = valeur
	if anneau != null:
		anneau.visible = valeur


func activite_affichee() -> String:
	return "Immobile"


func reinitialiser() -> void:
	global_position = origine
	velocity = Vector3.ZERO


func pauser(valeur: bool) -> void:
	en_pause = valeur
	if lecteur != null:
		if valeur:
			lecteur.pause()
		else:
			lecteur.play()


func _erreur(texte: String) -> void:
	problemes.append(texte)
	push_error(texte)
