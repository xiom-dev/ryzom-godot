extends CharacterBody3D
# Personnage de la demo : marcher, courir, sauter (etape 1), nager (etape 2),
# voler sur l'oiseau (etape 3).
#
# Analogie web : ce script est au noeud "Joueur" ce que le JS est a une page.
# Godot appelle tout seul certaines fonctions, comme le navigateur declenche
# ses evenements :
#   _ready()            -> DOMContentLoaded : une fois, au demarrage
#   _physics_process()  -> requestAnimationFrame, mais a cadence fixe (60/s)
#   _unhandled_input()  -> addEventListener("mousemove", "click"...)
#
# Commandes, facon Ryzom :
#   Z / S              avancer / reculer
#   Q / D              pas chasses a gauche / a droite, face a la camera
#                      (avec Z ou S : en diagonale, le corps tourne de 45
#                      degres) ; sur le dragon, Q / D le font tourner
#   clic droit maintenu + souris : tourner le perso, regarder en haut / en bas
#   clic gauche maintenu + souris : tourner la camera seule autour du perso
#                                  (elle revient derriere lui quand il avance)
#   les deux clics maintenus     : avancer, la souris dirige
#   Maj courir (nager, voler plus vite) ; Espace sauter
#   Verr. Maj : activer/desactiver la marche a pied
#   dans l'eau : Espace monte, C ou Ctrl plonge
#   F : siffler l'oiseau ; pres de lui, monter dessus ; pose, en descendre
#   sur l'oiseau : Espace decolle ; en vol, Espace pres du sol = atterrir

# @export = reglage visible dans l'inspecteur de l'editeur, comme une
# variable CSS (--vitesse) qu'on ajuste sans toucher au code.
# @export_group range ces reglages en rubriques repliables.
@export_group("Marche")
@export var vitesse_marche := 4.0       # m/s : petit trot
@export var vitesse_marche_lente := 1.667 # m/s : marche, Verr. Maj
@export var vitesse_course := 8.0       # m/s, touche Maj
@export var force_saut := 5.5           # m/s vers le haut au decollage
@export var accel_sol := 40.0           # m/s2 : reactivite au sol
@export var accel_air := 8.0            # m/s2 : on se dirige moins bien en l'air
@export var vitesse_virage := 150.0     # degres par seconde, Q / D sur le dragon
@export var vitesse_chasse_max := 2.0   # m/s en pas chasses (Q / D), meme avec Maj

@export_group("Nage")
@export var vitesse_nage := 4.0         # m/s
@export var vitesse_nage_rapide := 5.0  # m/s, touche Maj
@export var vitesse_verticale := 2.5    # m/s : Espace monte, C ou Ctrl plonge
@export var accel_eau := 6.0            # m/s2 : l'eau freine, on glisse
@export var profondeur_nage := 1.3      # eau a la poitrine : on se met a nager
@export var profondeur_pied := 1.0      # moins profond : on reprend pied
@export var ligne_flottaison := 1.2     # pieds sous la surface quand on flotte
@export var zone_remontee := 1.5        # si moins profond que ca, on remonte seul

@export_group("Vol")
@export var oiseau: Oiseau              # la monture (noeud Oiseau du monde)
@export var vitesse_vol := 10.0         # m/s
@export var vitesse_vol_rapide := 20.0  # m/s, touche Maj
@export var accel_vol := 12.0           # m/s2
@export var elan_decollage := 8.0       # m/s vers le haut en decollant
@export var hauteur_atterrissage := 3.0 # Espace n'atterrit que sous ce seuil
@export var distance_monter := 6.0      # F monte sur le dragon s'il est si pres

@export_group("Jauges")
# Facon Ryzom : courir ou nager vite use l'endurance ; vide, on ne peut
# plus courir avant d'en avoir repris un quart. Une grosse chute coute de
# la vie ; a zero, on s'evanouit et on se reveille au point de depart.
@export var endurance_effort := 12.0    # points perdus par seconde (Maj)
@export var endurance_repos := 8.0      # points regagnes par seconde
@export var vie_repos := 2.0            # points de vie regagnes par seconde
@export var chute_sans_mal := 12.0      # m/s : on se recoit sans mal en dessous (~7 m)
@export var mal_par_vitesse := 6.0      # points de vie par m/s au-dela

@export_group("Camera")
@export var sensibilite_souris := 0.005 # radians par pixel
@export var distance_min := 2.0         # zoom camera (molette)
@export var distance_max := 12.0

# Hauteurs du cavalier sur la monture (voir oiseau.tscn).
const CENTRE_OISEAU := 1.45             # centre du corps du dragon (pivot de l'assiette)
const SELLE := 1.4                      # de ce centre au cavalier (dos a 1,95 m du sol)
const ASSIS := 0.5                      # du dos du dragon au centre du corps du cavalier

# @onready = lire les noeuds enfants une fois qu'ils existent, comme un
# querySelector lance apres le chargement du DOM.
@onready var corps: Node3D = $Corps
@onready var pivot: Node3D = $PivotCamera
@onready var bras: SpringArm3D = $PivotCamera/Bras
@onready var camera: Camera3D = $PivotCamera/Bras/Camera
@onready var modele: Personnage = $Corps/Modele      # corps visible et animations
@onready var combat: Combat = $Combat                # cible, actions, recolte
@onready var sac: Sac = $Sac                         # l'inventaire
@onready var competences: Competences = $Competences   # niveaux Combat, Magie, Forage, Artisanat

var point_depart: Vector3
var eau: Eau = null       # la zone d'eau ou l'on se trouve (null = au sec)
var nage := false
var monte := false        # sur l'oiseau (au sol ou en vol)
var vol := false          # en l'air sur l'oiseau
var cap_avant := 0.0      # cap a l'image precedente, pour mesurer les virages
var vie := 100.0
var endurance := 100.0
var seve := 100.0         # pour la magie (baton de seve)
var concentration := 100.0  # pour la recolte (cueillir, prospecter, extraire)
var essouffle := false    # endurance videe : pas de course pour l'instant
var marche_active := false
var glisse := 0.0         # pixels parcourus depuis l'appui du clic gauche
var camera_tournee := false   # ce clic gauche a servi a tourner la camera (pas a cibler)

const SEUIL_GLISSE := 6.0     # pixels : en dessous, un clic gauche reste un clic

# Un message pour le joueur (l'interface l'affiche), comme un evenement
# personnalise (CustomEvent) en JS.
signal message(texte: String)
const APPEL_DRAGON := preload("res://scripts/appel_dragon.gd")
var appel_dragon: Node


func _ready() -> void:
	point_depart = global_position
	# Le bras de camera recule la camera devant un obstacle pour ne pas
	# traverser les murs ; il ne doit pas buter sur notre propre capsule.
	bras.add_excluded_object(get_rid())
	bras.rotation.x = deg_to_rad(-20.0)
	appel_dragon = APPEL_DRAGON.new()
	appel_dragon.name = "AppelDragon"
	appel_dragon.joueur = self
	add_child(appel_dragon)


# Appelees par la zone d'eau (voir eau.gd) quand on y entre ou en sort.
func entrer_eau(zone: Eau) -> void:
	eau = zone


func sortir_eau(zone: Eau) -> void:
	if eau == zone:
		eau = null
		nage = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_action_pressed("marcher") and not event.echo:
		marche_active = not marche_active
		message.emit("Marche activée" if marche_active else "Petit trot activé")
		get_viewport().set_input_as_handled()
		return
	# Clic droit maintenu : la souris tourne le perso (et la camera avec).
	# Clic gauche maintenu et glisse : la camera tourne seule autour du perso,
	# qui garde son cap. Un clic gauche bref, sans glisser, reste pour
	# choisir une cible (combat.gd).
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_face_a_la_camera()
			_capturer_souris()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				glisse = 0.0
				camera_tournee = false
			_capturer_souris()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			bras.spring_length = maxf(distance_min, bras.spring_length - 0.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			bras.spring_length = minf(distance_max, bras.spring_length + 0.5)
	elif event is InputEventMouseMotion:
		var droit := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		var gauche := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		if gauche and not droit and not camera_tournee:
			# Quelques pixels de glisse avant de tourner : en dessous, c'est
			# un clic (comme le seuil d'un glisser-deposer en HTML).
			glisse += event.relative.length()
			if glisse < SEUIL_GLISSE:
				return
			camera_tournee = true
			_capturer_souris()
		if droit:
			# Gauche/droite : c'est tout le perso qui tourne, et la camera
			# avec lui puisqu'elle est son enfant (comme un element HTML
			# enfant suit la transformation CSS de son parent).
			rotation.y -= event.relative.x * sensibilite_souris
		elif gauche and camera_tournee:
			# Seul le pivot de la camera tourne, le perso ne bouge pas.
			pivot.rotation.y -= event.relative.x * sensibilite_souris
		else:
			return
		# Haut/bas : seul le bras de camera s'incline, borne pour ne pas
		# passer sous le sol.
		bras.rotation.x = clampf(bras.rotation.x - event.relative.y * sensibilite_souris,
				deg_to_rad(-75.0), _regard_haut_max())


func _capturer_souris() -> void:
	# Pointeur cache et retenu tant que la souris sert a tourner (clic droit,
	# ou clic gauche qui a glisse) ; il revient au relachement.
	var tourne := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) \
			or (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and camera_tournee)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if tourne else Input.MOUSE_MODE_VISIBLE


func _face_a_la_camera() -> void:
	# Clic droit apres avoir tourne la camera au clic gauche : le perso se
	# tourne d'un coup la ou elle regarde ; la camera, elle, ne bouge pas.
	rotation.y += pivot.rotation.y
	cap_avant += pivot.rotation.y      # pas de faux virage pour le dragon
	pivot.rotation.y = 0.0


func _regard_haut_max() -> float:
	# A terre, la camera ne regarde qu'a 25 degres vers le haut (au-dela elle
	# passerait sous le sol). Dans l'eau et en vol il y a de la place sous le
	# perso : 75 degres, pour pouvoir monter en regardant vers le haut.
	return deg_to_rad(75.0 if nage or vol else 25.0)


func _physics_process(delta: float) -> void:
	# Sur le dragon, Q / D le font tourner (get_axis() rend +1 a gauche, 0
	# ou -1) ; a pied et a la nage, ce sont des pas de cote (_lateral).
	if monte:
		rotation.y += Input.get_axis("droite", "gauche") * deg_to_rad(vitesse_virage) * delta

	if Input.is_action_just_pressed("oiseau") and oiseau != null:
		_touche_oiseau()

	var profondeur := _profondeur()
	if not vol:
		# On se met a nager a 1,3 m d'eau, on ne reprend pied qu'en dessous
		# de 1 m. Sans cet ecart, a 1,3 m pile on alternerait nage et marche
		# a chaque image.
		if not nage and profondeur > profondeur_nage:
			nage = true
		elif nage and profondeur < profondeur_pied:
			nage = false
		# L'oiseau ne nage pas : s'il perd pied, il s'envole.
		if monte and nage:
			nage = false
			_decoller()

	if vol:
		_voler(delta)
	elif nage:
		_nager(delta, profondeur)
	else:
		_marcher(delta)
	_incliner_corps(delta)

	# Sorti de l'eau ou pose en regardant tres haut : la camera revient en
	# douceur sous la limite de la terre ferme, au lieu de sauter d'un coup.
	if bras.rotation.x > _regard_haut_max():
		bras.rotation.x = move_toward(bras.rotation.x, _regard_haut_max(), 2.0 * delta)
	# Camera tournee au clic gauche : des qu'on avance ou recule (clic
	# lache), elle revient doucement derriere le perso.
	var tient_camera := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and camera_tournee
	if not tient_camera and _avance() != 0.0 and pivot.rotation.y != 0.0:
		pivot.rotation.y = lerp_angle(pivot.rotation.y, 0.0, minf(1.0, 2.5 * delta))
		if absf(pivot.rotation.y) < 0.002:
			pivot.rotation.y = 0.0
	# Sur l'oiseau, la camera vise plus haut (le cavalier est perche).
	var hauteur_camera := 1.5 + (CENTRE_OISEAU + SELLE - 0.9 if monte else 0.0)
	pivot.position.y = move_toward(pivot.position.y, hauteur_camera, 3.0 * delta)

	# move_and_slide() deplace la capsule et la fait glisser le long des
	# obstacles au lieu de la bloquer net.
	var chute := velocity.y
	var en_l_air := not is_on_floor()
	move_and_slide()
	if en_l_air and is_on_floor() and not monte and chute < -chute_sans_mal:
		blesser((-chute - chute_sans_mal) * mal_par_vitesse)
	_jauges(delta)
	# Le corps visible choisit son animation d'apres ce qui vient de se
	# passer (voir personnage.gd).
	modele.animer(delta, is_on_floor(), nage, monte, velocity, _devant())

	# Filet de securite : tombe du bord du monde -> retour au depart.
	if global_position.y < -30.0:
		global_position = point_depart
		velocity = Vector3.ZERO


func _court() -> bool:
	# Maj, a pied ou a la nage, tant qu'il reste de l'endurance.
	var marche_a_pied := marche_active and not nage and not monte and not vol
	return Input.is_action_pressed("courir") and not essouffle and not marche_a_pied


func _jauges(delta: float) -> void:
	var effort := _court() and not monte and velocity.length() > 1.0
	if effort:
		endurance = maxf(0.0, endurance - endurance_effort * delta)
	else:
		endurance = minf(100.0, endurance + endurance_repos * delta)
	if endurance <= 0.0 and not essouffle:
		essouffle = true
		message.emit("À bout de souffle !")
	elif essouffle and endurance >= 25.0:
		essouffle = false
	vie = minf(100.0, vie + vie_repos * delta)
	seve = minf(100.0, seve + 3.0 * delta)
	# Pendant une extraction, la concentration ne remonte pas.
	if not combat.en_forage():
		concentration = minf(100.0, concentration + 4.0 * delta)


func blesser(points: float, cause := "Aïe ! Mauvaise réception.") -> void:
	# Une chute, une veine qui eclate... "cause" : le message affiche.
	vie -= points
	if vie > 0.0:
		message.emit(cause)
		return
	# Evanoui : retour au point de depart, jauges pleines.
	global_position = point_depart
	velocity = Vector3.ZERO
	vie = 100.0
	endurance = 100.0
	message.emit("Tu t’es évanoui… et tu te réveilles au point de départ.")


func _profondeur() -> float:
	# De combien les pieds sont sous la surface ; negatif = au sec.
	if eau == null:
		return -1.0
	return eau.surface() - global_position.y


func _avance() -> float:
	# +1 avancer, -1 reculer, 0 rien. Les deux clics maintenus valent Z ;
	# avec S en plus ils s'annulent, on s'arrete.
	var avance := Input.get_axis("reculer", "avancer")
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		avance = clampf(avance + 1.0, -1.0, 1.0)
	return avance


func _lateral() -> float:
	# +1 pas vers la droite (D), -1 vers la gauche (Q), 0 rien ; jamais sur
	# le dragon (Q / D y tournent).
	return 0.0 if monte else Input.get_axis("gauche", "droite")


func _droite() -> Vector3:
	# +x local = la droite du perso (son avant etant -z).
	return global_basis.x


func _devant() -> Vector3:
	# La direction "devant le perso", a plat. global_basis donne les 3 axes
	# du perso ; -z est l'avant dans Godot.
	return -global_basis.z


func _direction_3d() -> Vector3:
	# Nage et vol : avec le clic droit (seul ou avec le gauche), on va la ou
	# regarde la camera, en 3D (regard vers le haut = monter). Sans clic
	# droit, on reste a plat. -z de la camera = la ou elle regarde.
	var avant := -camera.global_basis.z if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) else _devant()
	var d := avant * _avance() + _droite() * _lateral()
	return d.normalized() if d.length() > 1.0 else d


func _vitesse_horizontale(cible: Vector3, pas: float) -> void:
	# On rapproche la vitesse actuelle de la vitesse voulue, sans a-coup
	# (comme une transition CSS sur une valeur).
	var h := Vector2(velocity.x, velocity.z).move_toward(Vector2(cible.x, cible.z), pas)
	velocity.x = h.x
	velocity.z = h.y


func _marcher(delta: float) -> void:
	# Gravite : get_gravity() vaut (0, -9.8, 0).
	if not is_on_floor():
		velocity += get_gravity() * 1.7143 * delta
	# Espace : sauter a pied, decoller sur l'oiseau.
	# Pendant un geste (frappe, sort, recolte), on reste sur place.
	var libre := not combat.occupe()
	if Input.is_action_just_pressed("sauter") and is_on_floor() and libre:
		if monte:
			_decoller()
			return
		velocity.y = force_saut
	var vitesse := vitesse_course if _court() else vitesse_marche
	if monte:
		vitesse = oiseau.vitesse_course_sol if _court() else oiseau.vitesse_marche_sol
	if marche_active and not monte:
		vitesse = vitesse_marche_lente
	var accel := accel_sol if is_on_floor() else accel_air
	var avance := _avance() if libre else 0.0
	if monte and avance < 0:
		vitesse = oiseau.vitesse_marche_sol
	var cote := _lateral() if libre else 0.0
	var voulue := _devant() * avance * vitesse
	if cote != 0.0 and avance != 0.0:
		# En diagonale : a la vitesse de l'allure (le corps tourne, voir
		# _incliner_corps).
		voulue = (_devant() * avance + _droite() * cote).normalized() * vitesse
	elif cote != 0.0:
		# Pas chasses : moins vite qu'en marchant devant soi.
		voulue = _droite() * cote * minf(vitesse * 0.5, vitesse_chasse_max)
	var natif := get_node_or_null("ApparenceZorai")
	if natif != null:
		voulue = natif.limiter_deplacement(voulue)
	_vitesse_horizontale(voulue, accel * delta)


func _nager(delta: float, profondeur: float) -> void:
	# Dans l'eau, pas de gravite : on se deplace dans les 3 dimensions.
	var vitesse := vitesse_nage_rapide if _court() else vitesse_nage
	var direction := _direction_3d()
	_vitesse_horizontale(direction * vitesse, accel_eau * delta)

	# Vertical : la part verticale de la direction (clic droit), plus
	# Espace / C : get_axis() rend -1 (plonger), 0 ou +1 (monter).
	var vertical := Input.get_axis("plonger", "sauter")
	var cible_y := direction.y * vitesse + vertical * vitesse_verticale
	# ecart > 0 : on est plus bas que la ligne de flottaison.
	var ecart := profondeur - ligne_flottaison
	if is_zero_approx(cible_y) and ecart < zone_remontee:
		# Pres de la surface, sans toucher a rien : on remonte flotter comme
		# un bouchon. Plus bas, on reste a la profondeur choisie.
		cible_y = ecart * 2.0
	# Jamais au-dessus de la ligne de flottaison : on ne sort pas de l'eau
	# par le haut.
	cible_y = minf(cible_y, ecart * 4.0)
	# L'eau freine plus fort une chute (plongeon) qu'un mouvement de nage.
	velocity.y = move_toward(velocity.y, cible_y, accel_eau * 2.0 * delta)


func _voler(delta: float) -> void:
	# Vol libre : pas de gravite, on peut rester sur place. Monter et
	# descendre se fait a la souris (regard + clic droit ou deux clics).
	var vitesse := vitesse_vol_rapide if Input.is_action_pressed("courir") else vitesse_vol
	velocity = velocity.move_toward(_direction_3d() * vitesse, accel_vol * delta)
	# Au ras de l'eau, l'oiseau ne plonge pas : la surface fait plancher.
	if eau != null:
		velocity.y = maxf(velocity.y, (eau.surface() - global_position.y) * 4.0)
	# Espace : atterrir, seulement pres du sol (pas au-dessus de l'eau).
	if Input.is_action_just_pressed("sauter") and _sol_proche():
		vol = false     # la gravite reprend, l'oiseau se pose


func _decoller() -> void:
	vol = true
	velocity.y = elan_decollage


func _sol_proche() -> bool:
	# Lancer de rayon vers le bas : y a-t-il du sol a moins de 3 m ? Le
	# rayon voit aussi les zones (collide_with_areas) : s'il touche d'abord
	# l'eau, ce n'est pas un endroit ou se poser.
	var depart := global_position + Vector3.UP * 0.1
	var requete := PhysicsRayQueryParameters3D.create(depart,
			depart + Vector3.DOWN * (hauteur_atterrissage + 0.1))
	requete.exclude = [get_rid()]
	requete.collide_with_areas = true
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	return not touche.is_empty() and not (touche.collider is Eau)


func _touche_oiseau() -> void:
	# F fait une chose differente selon la situation (comme un bouton dont
	# le libelle change selon l'etat de la page).
	if monte:
		if not vol:
			_descendre_de_l_oiseau()
	elif oiseau.est_pose() and global_position.distance_to(oiseau.global_position) < distance_monter:
		_monter_sur_l_oiseau()
	elif not nage:
		appel_dragon.appeler()


func _monter_sur_l_oiseau() -> void:
	monte = true
	global_position = oiseau.global_position
	rotation.y = oiseau.global_rotation.y
	cap_avant = rotation.y
	velocity = Vector3.ZERO
	oiseau.chevaucher(self)


func caler_sur_le_dos() -> void:
	# Assis sur le dos du dragon, qui monte et descend quand il bat des
	# ailes ou respire : appele aussi par oiseau.gd a chaque image, juste
	# apres que son animation a bouge les os.
	corps.position = oiseau.siege(ASSIS)


func _descendre_de_l_oiseau() -> void:
	monte = false
	oiseau.laisser(get_parent())
	# On met pied a terre a gauche du dragon.
	global_position -= global_basis.x * 3.0


func _incliner_corps(delta: float) -> void:
	if monte:
		# Sur le dragon : il cabre en montant, pique en descendant, penche
		# dans les virages, et le cavalier suit, assis sur son dos (memes
		# angles, meme centre).
		var assiette := 0.0
		var roulis := 0.0
		if vol and velocity.length() > 1.0:
			var en_avant := absf(velocity.dot(_devant()))
			assiette = clampf(atan2(velocity.y, maxf(en_avant, 0.1)), -0.6, 0.6)
			# Virage : vitesse de rotation (radians par seconde) multipliee
			# par la vitesse d'avance, comme un avion : plus il va vite, plus
			# il penche (29 degres au plus). Tourner a gauche (rotation.y qui
			# augmente) = pencher a gauche.
			var tourne := angle_difference(cap_avant, rotation.y) / delta
			var vitesse_plate := Vector2(velocity.x, velocity.z).length()
			roulis = clampf(tourne * vitesse_plate * 0.03, -0.5, 0.5)
		cap_avant = rotation.y
		var a := lerp_angle(oiseau.assiette.rotation.x, assiette, minf(1.0, 4.0 * delta))
		var r := lerp_angle(oiseau.assiette.rotation.z, roulis, minf(1.0, 3.0 * delta))
		oiseau.assiette.rotation = Vector3(a, 0.0, r)
		corps.rotation = Vector3(a, 0.0, r)
		caler_sur_le_dos()
		return

	# A pied : droit a terre, a l'arret dans l'eau et en nageant a
	# reculons. En nageant vers l'avant, l'animation de nage est deja
	# couchee ; le corps penche en plus dans le sens du mouvement (tete vers
	# le fond quand on plonge, vers la surface quand on remonte).
	corps.position = Vector3(0, 0.9, 0)
	corps.rotation.z = 0.0
	# Le corps (pas la camera) se tourne vers ou l'on va : 45 degres en
	# diagonale (a reculons, il garde le dos tourne a la marche) ; a la
	# nage, face a la direction, meme droit sur le cote. Q / D seuls a
	# pied : pas chasses, face a la camera (personnage.gd).
	var f := _avance() if not combat.occupe() else 0.0
	var r := _lateral() if not combat.occupe() else 0.0
	var lacet := 0.0
	if nage and r != 0.0:
		lacet = atan2(-r, maxf(f, 0.0))
	elif f > 0.0 and r != 0.0:
		lacet = atan2(-r, f)
	elif f < 0.0 and r != 0.0:
		lacet = atan2(r, -f)
	corps.rotation.y = lerp_angle(corps.rotation.y, lacet, minf(1.0, 8.0 * delta))
	var inclinaison := 0.0
	# Vitesse vers l'avant du corps (tourne de cote a la nage laterale).
	var en_avant := velocity.dot(_devant().rotated(Vector3.UP, corps.rotation.y))
	if nage and velocity.length() > 0.5 and en_avant > -0.1:
		inclinaison = atan2(velocity.y, maxf(en_avant, 0.0))
	corps.rotation.x = lerp_angle(corps.rotation.x, inclinaison, minf(1.0, 4.0 * delta))
