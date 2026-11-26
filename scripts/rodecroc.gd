extends Creature
class_name Rodecroc
# Le rodecroc (modeles/rodecroc.glb, fabrique par blender/rodecroc.py) :
# carnassier qui vit seul dans les collines, chacun sur son territoire.
#
#   - Il rode autour de sa taniere, se repose, repart.
#   - Le joueur s'approche a moins de 12 m : il se tapit et gronde (une
#     seconde pour reagir), puis charge et mord (degats reduits par une
#     armure). Il abandonne si le joueur monte sur le dragon, nage, ou
#     s'enfuit loin de son territoire ; il rentre alors chez lui.
#   - Quand il a faim (toutes les deux minutes environ), il chasse le
#     tarlin le plus proche : le troupeau s'enfuit, il rattrape sa proie,
#     la tue, et reste un moment pres d'elle. Le joueur peut depecer la
#     proie... s'il ose.
#   - Mort, on le depece pour ses crocs et sa peau (artisanat).
# La faune (faune.gd) le cree, le remplace quand il a ete depece, et lui
# sert de carte (sol, terre ferme, points libres) comme aux tarlins.

const MODELE_RODECROC := preload("res://modeles/rodecroc.glb")
# Vitesses d'origine des animations (affichees par blender/rodecroc.py) :
# la lecture est acceleree ou ralentie pour que les pattes ne glissent pas.
const ANIM_MARCHE := 1.08
const ANIM_COURSE := 6.0
const VITESSE_RODE := 1.5                # m/s en se promenant
const VITESSE_CHARGE := 6.5              # plus vite que le trot du joueur, moins que son sprint
const VITESSE_BOND := 7.5                # pendant la morsure
const DISTANCE_ALERTE := 12.0
const DISTANCE_MORSURE := 2.6
const TERRITOIRE := 45.0                 # au-dela (depuis la taniere), il abandonne
const DUREE_MENACE := 1.3
const DUREE_ATTAQUE := 0.8

var maison := Vector3.ZERO               # sa taniere
var mode := "repos"                      # repos, rode, menace, charge, attaque, retour, chasse, mange
var proie: Node3D = null                 # le joueur ou un tarlin
var faim := 0.0                          # secondes avant de chasser
var mordu := false                       # la morsure de cette attaque est deja partie
var en_mode := 0.0                       # temps passe dans le mode actuel


func _init() -> void:
	nom = "Rôdecroc"
	vie_max = 90.0
	agressif = true
	scene_modele = MODELE_RODECROC
	boucles = ["repos", "marche", "course", "menace"]
	zone_capsule = Vector3(0.6, 3.4, 0.95)


func _ready() -> void:
	super()
	faim = hasard.randf_range(40.0, 100.0)


# --- Ce que Creature demande -------------------------------------------

func _choisir_suite() -> void:
	# Fin d'un moment calme : se reposer encore ou roder un peu.
	if hasard.randf() < 0.4:
		_passer("repos", "repos")
		minuterie = hasard.randf_range(4.0, 9.0)
	else:
		cible = troupeau.point_libre(maison, 18.0)
		_passer("rode", "marche")
		minuterie = 25.0


func blesser(points: float, d_ou: Vector3) -> void:
	# Touche : il perd de la vie et s'en prend au joueur, ou qu'il soit.
	if not vivant():
		return
	vie -= points
	if vie <= 0.0:
		vie = 0.0
		etat = Etat.MORT
		mode = "mort"
		animation.speed_scale = 1.0
		animation.play("mort", 0.15)
		cibler(anneau.visible)
		return
	if mode not in ["charge", "attaque"] and etourdi <= 0.0:     # assomme : il chargera au reveil
		proie = troupeau.joueur
		_passer("charge", "course")


func fuir(_d_ou: Vector3, _duree: float) -> void:
	pass                                 # un rodecroc ne fuit pas avec les troupeaux


func depecer() -> Array:
	if vivant() or depece:
		return []
	depece = true
	return [["Croc de rôdecroc", hasard.randi_range(1, 2)], ["Peau de rôdecroc", 1]]


# --- Comportement -------------------------------------------------------

func _passer(nouveau: String, anim: String) -> void:
	mode = nouveau
	en_mode = 0.0
	mordu = false
	animation.speed_scale = allure
	animation.play(anim, 0.2)


func _reveil() -> void:
	# Assomme par le joueur : en se relevant, il lui saute dessus (la charge
	# rentre d'elle-meme si le joueur est hors de portee).
	proie = troupeau.joueur
	_passer("charge", "course")


func _vivre(delta: float) -> void:
	# Appele par Creature._physics_process, deja ralenti par le givre.
	if not vivant():
		return
	minuterie -= delta
	en_mode += delta
	faim -= delta * (2.0 if troupeau.nuit() else 1.0)      # chasseur de nuit
	var joueur: Node3D = troupeau.joueur
	var vers_joueur := _plat(joueur.global_position - global_position)
	var joueur_hors_de_portee: bool = joueur.monte or joueur.nage \
			or _plat(joueur.global_position - maison) > TERRITOIRE

	# Le joueur entre sur son territoire : il gronde, puis charge.
	if mode in ["repos", "rode", "retour", "chasse", "mange"] and vers_joueur < DISTANCE_ALERTE \
			and not joueur_hors_de_portee:
		proie = joueur
		_passer("menace", "menace")
		joueur.message.emit("Un rôdecroc gronde !")

	match mode:
		"repos":
			if minuterie <= 0.0:
				_choisir_suite()
			elif faim <= 0.0:
				_chercher_proie()
		"rode":
			if _aller_vers(cible, VITESSE_RODE, delta):
				_choisir_suite()
			elif faim <= 0.0:
				_chercher_proie()
			elif minuterie <= 0.0:
				_choisir_suite()
			animation.speed_scale = VITESSE_RODE / ANIM_MARCHE * allure
		"menace":
			_tourner_vers(joueur.global_position, delta)
			if joueur_hors_de_portee:
				_rentrer()
			elif en_mode >= DUREE_MENACE:
				_passer("charge", "course")
		"charge", "chasse":
			if not _proie_valide() or (proie == joueur and joueur_hors_de_portee) \
					or en_mode > 20.0 or _plat(global_position - maison) > TERRITOIRE + 15.0:
				_rentrer()
			elif _plat(proie.global_position - global_position) < DISTANCE_MORSURE + _rayon_proie():
				_passer("attaque", "attaque")
			else:
				_aller_vers(proie.global_position, VITESSE_CHARGE, delta, 6.0)
				animation.speed_scale = VITESSE_CHARGE / ANIM_COURSE * allure
		"attaque":
			if proie == joueur and joueur_hors_de_portee:
				_rentrer()                   # monte sur le dragon, ou parti a l'eau
			else:
				_attaquer(delta)
		"retour":
			if _aller_vers(maison, VITESSE_RODE * 1.6, delta):
				_choisir_suite()
			animation.speed_scale = VITESSE_RODE * 1.6 / ANIM_MARCHE * allure
		"mange":
			if minuterie <= 0.0:
				_choisir_suite()


func _attaquer(delta: float) -> void:
	# Le bond (DUREE_ATTAQUE), la morsure au milieu, puis une petite pause
	# gueule ouverte avant de recommencer, ou de reprendre la poursuite.
	if not _proie_valide():
		_apres_la_proie()
		return
	_tourner_vers(proie.global_position, delta)
	var distance := _plat(proie.global_position - global_position) - _rayon_proie()
	var tarlin: bool = proie != troupeau.joueur
	# Le bond le jette en avant jusqu'a la morsure. Un tarlin qui fuit, il
	# continue de lui courir apres pendant toute l'attaque, sans pause :
	# arrete, il laisserait la proie reprendre 5 m a chaque morsure.
	if (tarlin or en_mode < DUREE_ATTAQUE * 0.5) and distance > DISTANCE_MORSURE - 0.6:
		_aller_vers(proie.global_position, VITESSE_BOND, delta, 8.0)
	if not mordu and en_mode >= DUREE_ATTAQUE * 0.5:
		mordu = true
		if distance < DISTANCE_MORSURE + 0.6:
			_mordre()
	# La pause : une animation qui ne boucle pas s'arrete a sa fin (son nom
	# n'est alors plus "attaque"), d'ou ce test plutot que l'inverse.
	if not tarlin and en_mode >= DUREE_ATTAQUE and animation.current_animation != "menace":
		animation.play("menace", 0.15)
	if en_mode >= DUREE_ATTAQUE + (0.0 if tarlin else 0.6):
		if not _proie_valide():
			_apres_la_proie()
		elif distance < DISTANCE_MORSURE:
			_passer("attaque", "attaque")
		else:
			_passer("charge" if proie == troupeau.joueur else "chasse", "course")


func _mordre() -> void:
	var joueur: Node3D = troupeau.joueur
	if proie == joueur:
		var degats: float = hasard.randf_range(7.0, 11.0) * (1.0 - joueur.sac.protection())
		# Mordu, on lache ce qu'on extrayait ; les degats montent au-dessus
		# de sa tete (memes fonctions que le combat du joueur).
		if joueur.combat.en_forage():
			joueur.combat._arreter_forage("")
		joueur.combat._chiffre(joueur.global_position + Vector3.UP * 2.1, "-%d" % roundi(degats), Color(1.0, 0.35, 0.3))
		if not joueur.combat.occupe():
			joueur.modele.action("touche", 0.45)
		joueur.blesser(degats, "Le rôdecroc te mord ! -%d vie" % roundi(degats))
		if joueur.vie >= 100.0:
			_rentrer()                       # il s'est evanoui et repart de loin
	else:
		proie.blesser(hasard.randf_range(25.0, 35.0), global_position)


func _apres_la_proie() -> void:
	# La proie est morte (tarlin) : il reste aupres d'elle un moment.
	if proie != null and is_instance_valid(proie) and proie != troupeau.joueur:
		faim = hasard.randf_range(100.0, 160.0)
		proie = null
		_passer("mange", "repos")
		minuterie = 25.0
	else:
		_rentrer()


func _chercher_proie() -> void:
	# Le tarlin vivant le plus proche, a moins de 35 m de la taniere.
	var meilleur: Creature = null
	var d_min := 35.0
	for c in troupeau.get_children():
		if c is Creature and not (c is Rodecroc) and c.vivant():
			var d := _plat(c.global_position - maison)
			if d < d_min:
				d_min = d
				meilleur = c
	if meilleur == null:
		faim = hasard.randf_range(30.0, 60.0)
		_choisir_suite()
		return
	proie = meilleur
	_passer("chasse", "course")


func _rentrer() -> void:
	proie = null
	_passer("retour", "marche")


func _proie_valide() -> bool:
	if proie == null or not is_instance_valid(proie):
		return false
	if proie is Creature:
		return proie.vivant()
	return true


func _rayon_proie() -> float:
	# Un tarlin est gros : on mord son flanc, pas son centre.
	return 0.9 if proie is Creature else 0.0


func _tourner_vers(p: Vector3, delta: float) -> void:
	var v := p - global_position
	rotation.y = lerp_angle(rotation.y, atan2(-v.x, -v.z), minf(1.0, 8.0 * delta))


func _plat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
