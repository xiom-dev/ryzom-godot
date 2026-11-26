extends CharacterBody3D
# Comportement de demonstration, independant des populations/IA serveur.
# Le +Z local du modele est l'avant. Clips natifs ; base validee conservee.
const MODELE := preload("res://modeles/silan/creatures/chdfa1/chdfa1.gltf")
const DEPLACEMENTS := "res://donnees/silan/deplacements_yubo.json"
const SECURITE := preload("res://scripts/securite_faune_silan.gd")
const COMPLEMENTS := preload("res://scripts/animations_yubo_silan.gd")
enum Etat { REPOS, MARCHE, COURSE, ACTION }

@export var autonome := true
@export var graine := 1847
@export var rayon_promenade := 3.5
@export var nom_affiche := "Yubo"
@export var modele: PackedScene = MODELE
@export_file("*.json") var deplacements := DEPLACEMENTS
@export var utiliser_complements_yubo := true
@export var rayon_collision := 0.32
@export var proteger_bords := true
@export var marche_max := 0.3
@export var descente_max := 0.35
# Variante d'une espece (meme modele, autre fiche) : echelle de sa fiche
# divisee par celle de la fiche importee. 1 = l'animal importe.
@export var echelle_variante := 1.0
var etat := Etat.REPOS
var lecteur: AnimationPlayer
var apparence: Node3D
var cible := Vector3.ZERO
var origine := Vector3.ZERO
var vitesse_marche := 0.0
var vitesse_course := 0.0
var vitesse_reelle := 0.0
var acceleration := 8.0
var selectionne := false
var anneau: MeshInstance3D
var raison_arret := ""
var en_pause := false
var eaux_interdites: Array[Dictionary] = []
var _motif_sol := ""
var complement_disponible := false
var complements := COMPLEMENTS.new()
var _repos: StringName = &"repos"
var _action: StringName = &""
var _regard_action := Vector3.INF
var problemes: Array[String] = []
var _hasard := RandomNumberGenerator.new()
var _attente := 1.5
var _blocage := 0.0
var _animation: StringName = &""
var _gravite: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func _ready() -> void:
	var document = JSON.parse_string(FileAccess.get_file_as_string(deplacements))
	if not document is Dictionary or document.get("version") != 1:
		_erreur("Vitesses natives absentes : " + nom_affiche)
		return
	var clips = document.get("animations")
	if not clips is Dictionary:
		_erreur("Structure des vitesses invalide : " + nom_affiche)
		return
	for nom in ["marche", "course"]:
		var clip = clips.get(nom)
		if not clip is Dictionary or typeof(clip.get("vitesse_m_s")) not in [TYPE_FLOAT, TYPE_INT]:
			_erreur("Vitesse absente : %s / %s" % [nom_affiche, nom])
			return
		if not is_finite(float(clip.vitesse_m_s)):
			_erreur("Vitesse non finie : " + nom_affiche)
			return
	vitesse_marche = clips.marche.vitesse_m_s
	vitesse_course = clips.course.vitesse_m_s
	vitesse_marche *= echelle_variante
	vitesse_course *= echelle_variante
	rayon_collision *= echelle_variante
	# Izam, Javing : un seul clip natif pour la marche et la course (egales).
	if vitesse_marche <= 0 or vitesse_course < vitesse_marche:
		_erreur("Vitesses natives invalides : " + nom_affiche)
		return
	if modele == null:
		_erreur("Modele absent : " + nom_affiche)
		return
	_hasard.seed = graine
	origine = global_position
	cible = origine
	collision_layer = 2
	collision_mask = 1 | 2 | 4 | 8
	floor_snap_length = 0.2
	apparence = modele.instantiate()
	apparence.name = "Apparence"
	add_child(apparence)
	apparence.scale = Vector3.ONE*echelle_variante
	lecteur = apparence.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if lecteur == null:
		_erreur("Animations absentes : " + nom_affiche)
		return
	for nom: StringName in [&"repos", &"marche", &"course"]:
		if not lecteur.has_animation(nom):
			_erreur("Animation absente : %s / %s" % [nom_affiche, nom])
			return
		lecteur.get_animation(nom).loop_mode = Animation.LOOP_LINEAR
	if utiliser_complements_yubo:
		complement_disponible = complements.charger(lecteur)
		if not complement_disponible:
			push_warning(complements.erreur)
	lecteur.animation_finished.connect(_fin_action)
	# Capsule d'essai : empreinte de 32 cm et hauteur ajustee au visuel.
	# Elle ne pretend pas reproduire la hauteur PACS serveur de cette fiche.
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
	_animer(&"repos", 1.0)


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


func reinitialiser() -> void:
	global_position = origine
	velocity = Vector3.ZERO
	_hasard.seed = graine
	if apparence != null:
		apparence.rotation = Vector3.ZERO
	arreter()
	lecteur.seek(0, true)
	if en_pause:
		lecteur.pause()


func pauser(valeur: bool) -> void:
	en_pause = valeur
	set_physics_process(not valeur and problemes.is_empty())
	if lecteur != null:
		if valeur:
			lecteur.pause()
		else:
			lecteur.play()


func _erreur(texte: String) -> void:
	problemes.append(texte)
	push_error(texte)
	set_physics_process(false)


func marcher_vers(destination: Vector3, courir := false) -> void:
	raison_arret = ""
	cible = destination
	# La promenade et la fuite d'essai restent dans le meme petit territoire.
	var ecart := Vector2(cible.x-origine.x, cible.z-origine.z).limit_length(rayon_promenade)
	cible.x = origine.x+ecart.x
	cible.z = origine.z+ecart.y
	etat = Etat.COURSE if courir else Etat.MARCHE
	_blocage = 0.0


func fuir_depuis(danger: Vector3) -> void:
	var direction := global_position-danger
	direction.y = 0
	if direction.length_squared() < 0.0001:
		direction = Vector3.FORWARD
	marcher_vers(global_position+direction.normalized()*rayon_promenade, true)


func arreter() -> void:
	raison_arret = ""
	etat = Etat.REPOS
	velocity.x = 0
	velocity.z = 0
	vitesse_reelle = 0
	_attente = _hasard.randf_range(1.5, 3.5)
	_blocage = 0
	_action = &""
	_regard_action = Vector3.INF
	_repos = &"repos"
	if autonome and complement_disponible:
		_repos = [&"repos", &"natif/repos_1", &"natif/repos_2"][_hasard.randi_range(0, 2)]
	if lecteur != null:
		_animer(_repos, 1.0)


func jouer_action(nom: StringName, regarder := Vector3.INF) -> bool:
	if nom not in [&"aboyer", &"impact"] or not complement_disponible:
		return false
	var chemin := StringName("natif/"+str(nom))
	if etat == Etat.ACTION and _action == chemin:
		return false
	etat = Etat.ACTION
	_action = chemin
	_regard_action = regarder
	raison_arret = ""
	velocity.x = 0
	velocity.z = 0
	vitesse_reelle = 0
	_animer(chemin, 1.0)
	return true


func _fin_action(nom: StringName) -> void:
	if etat == Etat.ACTION and nom == _action:
		arreter()


func activite_affichee() -> String:
	if etat == Etat.ACTION:
		return "Aboiement animé (sans son)" if _action == &"natif/aboyer" else "Réaction"
	return ["Repos", "Marche", "Course"][etat]


func _choisir_destination() -> void:
	var angle := _hasard.randf_range(-PI, PI)
	var distance := sqrt(_hasard.randf())*rayon_promenade
	marcher_vers(origine+Vector3(sin(angle), 0, cos(angle))*distance)


func _physics_process(delta: float) -> void:
	if not problemes.is_empty() or lecteur == null:
		return
	if etat == Etat.ACTION:
		if _regard_action.is_finite():
			var regard := _regard_action-global_position
			if Vector2(regard.x, regard.z).length_squared() > 0.0001:
				apparence.rotation.y = rotate_toward(apparence.rotation.y, atan2(regard.x, regard.z), 6.0*delta)
		velocity.y = -0.1 if is_on_floor() else velocity.y-_gravite*delta
		move_and_slide()
		vitesse_reelle = 0
		return
	if etat == Etat.REPOS and autonome:
		_attente -= delta
		if _attente <= 0:
			_choisir_destination()
	var ecart := cible-global_position
	ecart.y = 0
	if etat != Etat.REPOS and ecart.length() <= 0.06:
		arreter()
	var vitesse_voulue := 0.0
	if etat != Etat.REPOS:
		vitesse_voulue = vitesse_course if etat == Etat.COURSE else vitesse_marche
		vitesse_voulue = minf(vitesse_voulue, ecart.length()/delta)
	var horizontal := Vector2(velocity.x, velocity.z).move_toward(
			Vector2(ecart.x, ecart.z).normalized()*vitesse_voulue, acceleration*delta)
	if proteger_bords and is_on_floor() and horizontal.length_squared() > 0.0001:
		var direction := Vector3(horizontal.x, 0, horizontal.y).normalized()
		if not _sol_disponible(direction, horizontal.length()*delta):
			arreter()
			raison_arret = _motif_sol
			horizontal = Vector2.ZERO
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	velocity.y = -0.1 if is_on_floor() else velocity.y-_gravite*delta
	var avant := global_position
	move_and_slide()
	var parcouru := global_position-avant
	parcouru.y = 0
	vitesse_reelle = parcouru.length()/delta
	if etat != Etat.REPOS:
		_blocage = _blocage+delta if vitesse_reelle < 0.03 else 0.0
		if _blocage >= 0.8:
			arreter()
			raison_arret = "Obstacle"
	if vitesse_reelle > 0.03:
		apparence.rotation.y = rotate_toward(apparence.rotation.y, atan2(parcouru.x, parcouru.z), 6.0*delta)
		var course := etat == Etat.COURSE
		_animer(&"course" if course else &"marche", vitesse_reelle/(vitesse_course if course else vitesse_marche))
	else:
		_animer(_repos, 1.0)


func _sol_disponible(direction: Vector3, pas: float) -> bool:
	# Sonder avant le bord de la capsule, sans rencontrer les autres Yubos.
	# Les sols d'essai et le relief Silan utilisent les couches 1 ou 3.
	var point := global_position+direction*(rayon_collision+pas)
	_motif_sol = "Bord ou pente trop forte"
	if SECURITE.dans_eau(point, eaux_interdites):
		_motif_sol = "Eau"
		return false
	var requete := PhysicsRayQueryParameters3D.create(
			point+Vector3.UP*marche_max, point-Vector3.UP*descente_max, 1 | 4)
	requete.exclude = [get_rid()]
	var contact := get_world_3d().direct_space_state.intersect_ray(requete)
	if contact.is_empty():
		# Une sonde verticale partie dans un mur ne rencontre pas le sol.
		# Laisser alors la capsule buter contre ce mur, plutot que signaler
		# une falaise ; le detecteur de blocage arretera le deplacement.
		var lateral := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*0.25,
				point+Vector3.UP*0.25, 1 | 4)
		lateral.exclude = [get_rid()]
		return not get_world_3d().direct_space_state.intersect_ray(lateral).is_empty()
	return contact.normal.dot(Vector3.UP) >= cos(floor_max_angle)


func _animer(nom: StringName, cadence: float) -> void:
	if nom != _animation:
		lecteur.play(nom, 0.12)
		_animation = nom
	lecteur.speed_scale = clampf(cadence, 0.05, 1.5)
	if en_pause:
		lecteur.pause()
