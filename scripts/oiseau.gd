class_name Oiseau
extends Node3D
# La monture : un dragon. Celui de glace (chengzijieczj, CC BY, prepare par
# blender/dragon_glace.py) ; l'ancien, noir (3DHaupt, CC BY-NC, prepare par
# blender/dragon.py), reste disponible : il suffit de changer le chemin du
# modele dans scenes/oiseau.tscn. Credits : modeles/SOURCES.md. Les deux
# ont les memes animations ("idle", "vol", "plane") et le dos a la meme
# hauteur. Le noeud et la classe gardent leur ancien nom, Oiseau. Absent au debut ; un coup de sifflet
# (touche F, voir joueur.gd) le fait arriver du ciel et se poser a cote du
# joueur.
#
# Ses etats, comme les classes CSS qu'on bascule sur un element
# (.absent, .arrivee...) : un seul a la fois, et le code fait autre chose
# selon l'etat en cours.
enum Etat { ABSENT, ARRIVEE, POSE, MONTE }

@export var vitesse_max := 20.0   # m/s en arrivant de loin
@export var ecart := 5.0          # se pose a 5 m a droite du joueur (ses ailes)
@export var vitesse_marche_sol := 2.0
@export var vitesse_course_sol := 8.0
const SOL := preload("res://scripts/dragon_sol.gd")

# Os du dragon de glace (noms du modele d'origine). Le dos sous la selle
# suit l'os de la colonne Bone002_02, toujours 46 cm plus haut (mesure sur
# le modele, a 1 cm pres, dans les 3 animations) : en vol, le dos monte et
# descend de 50 cm a chaque battement, et le cavalier doit suivre. Le
# dragon noir n'a pas ces os : son dos reste a la hauteur de repos.
const OS_SELLE := "Bone002_02"
const DOS_SUR_OS := 0.46
const DOS_REPOS := 0.5            # hauteur du dos au-dessus de l'assiette, sans os
const BOUTS_AILES := ["Bone058_020", "Bone097_033"]
# Un coup d'aile : le bout des ailes descend plus vite que ca (m/s). En
# battant, il tombe de 2,3 m en 0,4 s (~6 m/s) ; en planant, de 1 m en 2 s.
const VITESSE_COUP := 2.5
const SONS_AILES := ["res://sons/battement_1.wav", "res://sons/battement_2.wav"]

@onready var assiette: Node3D = $Assiette   # tout le corps, pour l'incliner
@onready var dragon: Node3D = $Assiette/Dragon

var etat := Etat.ABSENT
var joueur: CharacterBody3D
var animation: AnimationPlayer   # "idle" (au sol), "vol" (battement), "plane"
var vitesse_propre := Vector3.ZERO   # sa vitesse quand il vole seul (arrivee)
var vitesse_lissee := Vector3.ZERO   # vitesse adoucie, pour choisir l'animation
var depuis_changement := 0.0         # secondes depuis le dernier changement
var squelette: Skeleton3D
var vers_assiette := Transform3D.IDENTITY   # du squelette au repere de l'assiette
var os_selle := -1
var bouts: Array[int] = []
var hauteur_bouts := NAN             # hauteur moyenne des bouts d'ailes, image d'avant
var aile_descend := false
var coups_d_aile := 0                # pour les essais
var bruit_ailes: AudioStreamPlayer3D
var animation_sol: SkeletonModifier3D
var _position_precedente := Vector3.ZERO
var _dos_modifie := Vector3.INF


func _ready() -> void:
	visible = false
	# Le dragon noir arrive avec un materiau vide nomme "dragon" : on lui
	# met le sien (materiaux/dragon.tres). Le dragon de glace garde ses
	# materiaux d'origine. Il bouge sans cesse : "dynamique" pour la
	# lumiere qui rebondit.
	for visuel: MeshInstance3D in dragon.find_children("*", "MeshInstance3D"):
		for i in visuel.mesh.get_surface_count():
			var m := visuel.mesh.surface_get_material(i)
			if m != null and m.resource_name == "dragon":
				visuel.set_surface_override_material(i, load("res://materiaux/dragon.tres"))
		visuel.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	animation = dragon.find_children("*", "AnimationPlayer")[0]
	for nom in ["idle", "vol", "plane"]:
		animation.get_animation(nom).loop_mode = Animation.LOOP_LINEAR
	animation.play("idle")
	# Le squelette, ses os reperes, et le passage de son repere a celui de
	# l'assiette (fixe : le dragon ne bouge que par ses os).
	var squelettes := dragon.find_children("*", "Skeleton3D", true, false)
	if not squelettes.is_empty():
		squelette = squelettes[0]
		vers_assiette = assiette.global_transform.affine_inverse() * squelette.global_transform
		os_selle = squelette.find_bone(OS_SELLE)
		for nom: String in BOUTS_AILES:
			var i := squelette.find_bone(nom)
			if i >= 0:
				bouts.append(i)
		# L'ancien dragon reste utilisable sans cette pose propre au rig glace.
		if squelette.find_bone("Bone053_015") >= 0:
			animation.advance(0)
			animation_sol = SOL.new()
			animation_sol.name = "AnimationSol"
			animation_sol.configurer(squelette, vers_assiette)
			squelette.add_child(animation_sol)
			animation_sol.modification_processed.connect(_apres_modification)
	# Chaque fois que l'animation a pose les os (une fois par image), on
	# recale le cavalier et on ecoute les ailes.
	animation.mixer_applied.connect(_apres_animation)
	_position_precedente = global_position
	# Le bruit des ailes, en 3D (on l'entend de loin quand il arrive). Pas
	# de son dans les essais, comme pour les sons d'ambiance (ambiance.gd).
	if get_tree().get_script() == null or Engine.get_meta("sons", false):
		var hasard := AudioStreamRandomizer.new()
		hasard.random_pitch = 1.08            # chaque coup un peu plus grave ou aigu
		hasard.random_volume_offset_db = 2.0
		for chemin: String in SONS_AILES:
			if ResourceLoader.exists(chemin):
				hasard.add_stream(-1, load(chemin))
		if hasard.streams_count > 0:
			bruit_ailes = AudioStreamPlayer3D.new()
			bruit_ailes.stream = hasard
			bruit_ailes.bus = "Ambiance"
			bruit_ailes.unit_size = 6.0
			bruit_ailes.volume_db = -6.0
			bruit_ailes.max_distance = 120.0
			bruit_ailes.max_polyphony = 2       # un coup peut finir pendant le suivant
			bruit_ailes.position = Vector3(0, 0.5, 0)
			assiette.add_child(bruit_ailes)


func siege(hauteur: float) -> Vector3:
	# Ou placer le cavalier, dans le repere de l'oiseau (celui du joueur
	# quand il est monte) : "hauteur" au-dessus du dos, sous la selle, avec
	# les inclinaisons de l'assiette.
	var dos := Vector3(0, DOS_REPOS, 0)
	if _dos_modifie.is_finite():
		dos = _dos_modifie
	elif os_selle >= 0:
		dos = vers_assiette * squelette.get_bone_global_pose(os_selle).origin + Vector3(0, DOS_SUR_OS, 0)
	return assiette.transform * (dos + Vector3(0, hauteur, 0))


func _apres_animation() -> void:
	if animation_sol == null and etat == Etat.MONTE and joueur != null:
		joueur.caler_sur_le_dos()
	_ecouter_les_ailes()


func _apres_modification() -> void:
	# La pose modifiee n'est disponible que pendant ce signal. Memoriser le
	# dos ici evite de recaler le cavalier sur le repos avant la marche.
	_dos_modifie = vers_assiette*squelette.get_bone_global_pose(os_selle).origin+Vector3(0, DOS_SUR_OS, 0)
	if etat == Etat.MONTE and joueur != null:
		joueur.caler_sur_le_dos()


func _ecouter_les_ailes() -> void:
	# Un coup d'aile commence quand le bout des ailes se met a tomber vite ;
	# il est fini quand il remonte. Un son par coup, au debut de la descente.
	if bouts.is_empty() or not visible or not _en_vol():
		hauteur_bouts = NAN
		aile_descend = false
		return
	var y := 0.0
	for i in bouts:
		y += (vers_assiette * squelette.get_bone_global_pose(i).origin).y
	y /= bouts.size()
	var dt := get_process_delta_time()
	if not is_nan(hauteur_bouts) and dt > 0.0:
		var v := (y - hauteur_bouts) / dt
		if not aile_descend and v < -VITESSE_COUP:
			aile_descend = true
			coups_d_aile += 1
			if bruit_ailes != null:
				bruit_ailes.play()
		elif aile_descend and v > 0.0:
			aile_descend = false
	hauteur_bouts = y


func appeler(qui: CharacterBody3D) -> void:
	joueur = qui
	if etat == Etat.ABSENT:
		# Premier appel : il arrive de loin, de derriere et d'en haut.
		# (global_basis.z = l'arriere du joueur, .x = sa droite)
		global_position = qui.global_position + qui.global_basis.z * 36.0 \
				+ qui.global_basis.x * 8.0 + Vector3.UP * 24.0
		visible = true
	etat = Etat.ARRIVEE
	_position_precedente = global_position


func est_pose() -> bool:
	return etat == Etat.POSE


func chevaucher(qui: CharacterBody3D) -> void:
	# Le joueur monte : l'oiseau devient son enfant, il le suivra partout
	# sans calcul (comme un element HTML deplace dans un autre parent).
	joueur = qui
	etat = Etat.MONTE
	reparent(qui)
	transform = Transform3D.IDENTITY
	_position_precedente = global_position


func laisser(monde: Node) -> void:
	# Le joueur descend : l'oiseau retourne dans le monde, la ou il est.
	etat = Etat.POSE
	reparent(monde)
	assiette.rotation = Vector3.ZERO
	_position_precedente = global_position


func _physics_process(delta: float) -> void:
	# Le parent joueur vient d'effectuer move_and_slide. Avancer le cycle
	# une fois par pas physique, independamment du nombre d'images rendues.
	if animation_sol != null:
		var distance := (global_position-_position_precedente).dot(-global_basis.z)
		if etat != Etat.MONTE or _en_vol():
			distance = 0.0
		animation_sol.avancer(distance, delta, not _en_vol(), etat == Etat.MONTE and joueur._court())
	_position_precedente = global_position
	if etat != Etat.ARRIVEE:
		return
	# Point de pose : a droite du joueur, au niveau du sol. Recalcule a
	# chaque image, au cas ou le joueur bouge pendant l'arrivee.
	var cible := joueur.global_position + joueur.global_basis.x * ecart
	cible.y = _hauteur_sol(cible)
	var vers := cible - global_position
	var distance_plate := Vector2(vers.x, vers.z).length()

	if distance_plate < 0.3 and absf(vers.y) < 0.2:
		# Pose : il regarde dans le meme sens que le joueur.
		global_position = cible
		rotation.y = joueur.global_rotation.y
		assiette.rotation = Vector3.ZERO
		vitesse_propre = Vector3.ZERO
		etat = Etat.POSE
		return

	# Tant qu'il est loin, il vise un point AU-DESSUS de la cible : il arrive
	# donc en descendant doucement, et finit a la verticale. Il ralentit en
	# approchant (vitesse proportionnelle a la distance).
	var point := cible + Vector3.UP * minf(distance_plate * 0.6, 25.0)
	var trajet := point - global_position
	var vitesse := clampf(distance_plate * 1.5, 4.0, vitesse_max)
	var deplacement := trajet.normalized() * minf(vitesse * delta, trajet.length())
	global_position += deplacement
	vitesse_propre = deplacement / delta

	# Il regarde la ou il va, pique du nez en descendant, et penche dans
	# les virages (meme regle que monte, voir joueur.gd).
	var cap_avant := rotation.y
	if distance_plate > 0.5:
		rotation.y = lerp_angle(rotation.y, atan2(-trajet.x, -trajet.z), minf(1.0, 5.0 * delta))
	var roulis := clampf(angle_difference(cap_avant, rotation.y) / delta * vitesse * 0.03, -0.5, 0.5)
	assiette.rotation.z = lerp_angle(assiette.rotation.z, roulis, minf(1.0, 3.0 * delta))
	var pique := clampf(atan2(trajet.y, maxf(Vector2(trajet.x, trajet.z).length(), 0.1)), -0.5, 0.3)
	assiette.rotation.x = lerp_angle(assiette.rotation.x, pique, minf(1.0, 4.0 * delta))


func _en_vol() -> bool:
	return etat == Etat.ARRIVEE or (etat == Etat.MONTE and (joueur.vol or not joueur.is_on_floor()))


func _process(delta: float) -> void:
	# Au sol : animation de repos. En vol : il bat des ailes pour monter ou
	# faire du sur-place (moins de 3 m/s a l'horizontale), il plane quand il
	# descend ou file droit. Passage de l'une a l'autre en fondu d'une
	# seconde (comme une transition CSS), et en vol au plus un changement
	# par seconde, pour qu'il n'hesite pas sans cesse entre les deux.
	depuis_changement += delta
	var voulue := "idle"
	var en_vol := _en_vol()
	if en_vol:
		var v: Vector3 = joueur.velocity if etat == Etat.MONTE else vitesse_propre
		vitesse_lissee = vitesse_lissee.lerp(v, minf(1.0, 3.0 * delta))
		var plate := Vector2(vitesse_lissee.x, vitesse_lissee.z).length()
		voulue = "vol" if vitesse_lissee.y > 0.5 or plate < 3.0 else "plane"
	var actuelle := animation.current_animation
	if voulue != actuelle and (voulue == "idle" or actuelle == "idle" or depuis_changement > 1.0):
		animation.play(voulue, 1.0)
		depuis_changement = 0.0


func _hauteur_sol(p: Vector3) -> float:
	# Lancer de rayon vertical : "qu'y a-t-il sous ce point ?". Comme
	# document.elementFromPoint(), mais en 3D et vers le bas.
	var requete := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 50.0, p + Vector3.DOWN * 50.0)
	requete.exclude = [joueur.get_rid()]
	# Les zones comptent aussi : appele au bord du lagon, il se pose sur
	# l'eau plutot qu'au fond.
	requete.collide_with_areas = true
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	return touche.position.y if touche else p.y
