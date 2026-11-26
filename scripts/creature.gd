extends Node3D
class_name Creature
# Un tarlin (modeles/tarlin.glb, fabrique par blender/faune.py) : herbivore
# a six pattes qui vit en troupeau (voir faune.gd).
#
# Il broute, se repose, marche vers un nouveau coin d'herbe pres du
# centre de son troupeau. On peut passer au milieu du troupeau sans
# l'effrayer ; mais si l'un d'eux est attaque, tout le troupeau fuit.
# Mort, on peut le depecer (touche E) pour en tirer du cuir, de la
# viande et parfois une corne.
# D'autres betes reprennent ce script en changeant leur modele et leur
# comportement (rodecroc.gd : "extends Creature", comme une classe CSS qui
# en etend une autre et n'en change que quelques regles).

const MODELE := preload("res://modeles/tarlin.glb")
const MATERIAU := preload("res://materiaux/faune.tres")
# Vitesses d'origine des animations (affichees par blender/faune.py) : le
# corps avance a cette vitesse pour que les sabots ne glissent pas.
const VITESSE_MARCHE := 1.23
const VITESSE_FUITE := 4.76
const VIE_MAX := 60.0

enum Etat { BROUTE, REPOS, MARCHE, FUITE, MORT }

var nom := "Tarlin"
var vie_max := VIE_MAX
var vie := VIE_MAX
var agressif := false                 # attaque le joueur (nom en rouge dans l'interface)
var scene_modele: PackedScene = MODELE
var boucles := ["broute", "repos", "marche", "fuite"]   # la premiere joue au depart
var zone_capsule := Vector3(0.75, 3.6, 1.3)            # rayon, longueur, hauteur du centre
var etat := Etat.BROUTE
var troupeau: Node                    # faune.gd (centre du troupeau, sol...)
var cible := Vector3.ZERO             # ou il marche
var minuterie := 0.0                  # temps restant dans l'etat actuel
var danger := Vector3.ZERO            # ce qu'il fuit
var depece := false
var animation: AnimationPlayer
var anneau: MeshInstance3D            # cercle au sol quand il est cible
var hasard := RandomNumberGenerator.new()
var contour := 1.0                    # cote pour longer un obstacle (+1 a gauche, -1 a droite)
# Gestes composes du joueur (gestes.gd) : Givre et Assommer.
var ralenti := 0.0                    # secondes encore sous le givre
var etourdi := 0.0                    # secondes encore assomme
var allure := 1.0                     # 0,5 sous le givre : tout va moitie moins vite
var visuels: Array[MeshInstance3D] = []
static var givre_mat: StandardMaterial3D   # voile bleu ajoute par-dessus le corps


func _ready() -> void:
	hasard.randomize()
	vie = vie_max
	var modele: Node3D = scene_modele.instantiate()
	add_child(modele)
	for visuel: MeshInstance3D in modele.find_children("*", "MeshInstance3D"):
		visuel.set_surface_override_material(0, MATERIAU)
		visuel.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		visuels.append(visuel)
	animation = modele.find_children("*", "AnimationPlayer")[0]
	for n: String in boucles:
		animation.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	animation.play(boucles[0])
	animation.seek(hasard.randf() * 3.0)        # pas tous au meme rythme

	# Zone invisible pour le viser a la souris (couche 2 : "creatures").
	var zone := Area3D.new()
	zone.collision_layer = 2
	zone.collision_mask = 0
	zone.monitoring = false
	var forme := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = zone_capsule.x
	capsule.height = zone_capsule.y
	forme.shape = capsule
	forme.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, zone_capsule.z, 0))
	zone.add_child(forme)
	zone.set_meta("creature", self)
	add_child(zone)

	# Cercle de visee, cache tant qu'il n'est pas cible.
	anneau = MeshInstance3D.new()
	var tore := TorusMesh.new()
	tore.inner_radius = 1.7
	tore.outer_radius = 1.85
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.8, 0.3)
	tore.material = mat
	anneau.mesh = tore
	anneau.position.y = 0.08
	anneau.visible = false
	add_child(anneau)
	_choisir_suite()


func vivant() -> bool:
	return etat != Etat.MORT


func cibler(oui: bool) -> void:
	anneau.visible = oui
	(anneau.mesh.material as StandardMaterial3D).albedo_color = \
			Color(1.0, 0.8, 0.3) if vivant() else Color(0.7, 0.7, 0.7)


func blesser(points: float, d_ou: Vector3) -> void:
	# Touche par le joueur : il perd de la vie ; s'il survit, son troupeau
	# entier s'enfuit.
	if not vivant():
		return
	vie -= points
	if vie <= 0.0:
		vie = 0.0
		etat = Etat.MORT
		animation.play("mort", 0.15)
		cibler(anneau.visible)
		return
	troupeau.alerter(d_ou)


func fuir(d_ou: Vector3, duree: float) -> void:
	if not vivant():
		return
	danger = d_ou
	etat = Etat.FUITE
	minuterie = duree
	if etourdi <= 0.0:                   # assomme, il fuira a son reveil
		animation.play("fuite", 0.25)


# --- Givre et coup assommant (gestes composes du joueur) ---------------

func ralentir(duree: float) -> void:
	# Le givre : il bouge, tourne et s'anime moitie moins vite (son temps
	# a lui passe moitie moins vite), avec un voile bleu sur le corps.
	if not vivant():
		return
	ralenti = maxf(ralenti, duree)
	_givre(true)


func etourdir(duree: float) -> void:
	# Assomme : il ne fait plus rien, tete basse, puis reprend ou il en etait.
	if not vivant():
		return
	etourdi = maxf(etourdi, duree)
	animation.play("repos", 0.2)
	animation.speed_scale = 0.35


func _givre(oui: bool) -> void:
	if givre_mat == null:
		givre_mat = StandardMaterial3D.new()
		givre_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		givre_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		givre_mat.albedo_color = Color(0.2, 0.42, 0.75)
	for v in visuels:
		v.material_overlay = givre_mat if oui else null


func _reveil() -> void:
	# Fin de l'etourdissement : il reprend l'animation de ce qu'il faisait.
	const ANIMS := {Etat.BROUTE: "broute", Etat.REPOS: "repos", Etat.MARCHE: "marche", Etat.FUITE: "fuite"}
	animation.play(ANIMS.get(etat, "repos"), 0.3)


func depecer() -> Array:
	# Ce qu'on en tire (nom de l'objet, nombre). Une seule fois.
	if vivant() or depece:
		return []
	depece = true
	var butin := [["Cuir de tarlin", hasard.randi_range(1, 2)], ["Viande de tarlin", 1]]
	if hasard.randf() < 0.35:
		butin.append(["Corne de tarlin", 1])
	return butin


func _choisir_suite() -> void:
	# Fin d'un etat calme : brouter encore, se reposer, ou aller brouter
	# ailleurs pres du centre du troupeau. Le troupeau est loin (il change
	# de paturage, ou on l'a fui) : on le rejoint sans flaner. La nuit, on
	# broute peu, on se repose longtemps, serres les uns contre les autres.
	var centre: Vector3 = troupeau.centre_de(self)
	var nuit: bool = troupeau.nuit()
	if Vector2(centre.x - global_position.x, centre.z - global_position.z).length() > 20.0:
		cible = troupeau.point_libre(centre, 9.0)
		etat = Etat.MARCHE
		minuterie = 30.0
		animation.play("marche", 0.3)
		return
	var d := hasard.randf()
	if d < (0.15 if nuit else 0.45):
		etat = Etat.BROUTE
		minuterie = hasard.randf_range(4.0, 10.0)
		animation.play("broute", 0.4)
	elif d < (0.85 if nuit else 0.65):
		etat = Etat.REPOS
		minuterie = hasard.randf_range(8.0, 16.0) if nuit else hasard.randf_range(3.0, 6.0)
		animation.play("repos", 0.4)
	else:
		cible = troupeau.point_libre(centre, 5.0 if nuit else 9.0)
		etat = Etat.MARCHE
		minuterie = 20.0
		animation.play("marche", 0.3)


func _physics_process(delta: float) -> void:
	# Commun a toutes les betes : le givre et l'etourdissement, puis ce que
	# fait la bete (_vivre, que rodecroc.gd remplace) a son allure.
	if not vivant():
		if ralenti > 0.0:
			ralenti = 0.0
			_givre(false)
		return
	if ralenti > 0.0:
		ralenti -= delta
		if ralenti <= 0.0:
			_givre(false)
	allure = 0.5 if ralenti > 0.0 else 1.0
	if etourdi > 0.0:
		etourdi -= delta
		if etourdi <= 0.0:
			animation.speed_scale = allure
			_reveil()
		return
	animation.speed_scale = allure
	_vivre(delta * allure)


func _vivre(delta: float) -> void:
	minuterie -= delta
	match etat:
		Etat.BROUTE, Etat.REPOS:
			if minuterie <= 0.0:
				_choisir_suite()
		Etat.MARCHE:
			if _aller_vers(cible, VITESSE_MARCHE * scale.x, delta) or minuterie <= 0.0:
				_choisir_suite()
		Etat.FUITE:
			# Il court a l'oppose du danger, en restant sur la terre ferme.
			var loin := global_position + (global_position - danger).normalized() * 10.0
			_aller_vers(troupeau.point_libre(loin, 0.0), VITESSE_FUITE * scale.x, delta)
			if minuterie <= 0.0:
				_choisir_suite()


func _aller_vers(but: Vector3, vitesse: float, delta: float, virage := 3.0) -> bool:
	# Avance vers "but" en tournant doucement ; rend true une fois arrive.
	var vers := but - global_position
	vers.y = 0.0
	if vers.length() < 0.8:
		return true
	# Le modele regarde vers -z (l'avant dans Godot).
	var cap := atan2(-vers.x, -vers.z)
	rotation.y = lerp_angle(rotation.y, cap, minf(1.0, virage * delta))
	var pas := -global_basis.z.normalized() * vitesse * delta
	var suivant := global_position + pas
	if troupeau.terre(suivant):
		global_position = Vector3(suivant.x, troupeau.sol(suivant), suivant.z)
		return false
	# Bord de l'eau ou des reperes de saut : il le longe, en s'ecartant de
	# plus en plus du droit chemin, du meme cote tant que ca passe (changer
	# de cote a chaque pas le ferait pietiner sur place).
	for ecart: float in [0.5, 1.0, 1.5, 2.0]:
		for s: float in [contour, -contour]:
			var d := pas.rotated(Vector3.UP, ecart * s)
			var p := global_position + d
			if troupeau.terre(p) and troupeau.terre(global_position + d.normalized() * 1.5):
				contour = s
				rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), minf(1.0, 2.0 * virage * delta))
				global_position = Vector3(p.x, troupeau.sol(p), p.z)
				return false
	rotation.y += 2.0 * delta              # coince : il tourne sur place
	return false
