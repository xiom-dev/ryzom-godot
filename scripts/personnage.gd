extends Node3D
class_name Personnage
# Le corps visible du joueur : modeles/personnage.gltf (fabrique par
# blender/personnage.py) et ses animations.
#
# Les animations viennent de la "Universal Animation Library" de Quaternius
# (CC0, modeles/animations_ual.glb), faite pour le meme squelette. On les
# copie dans un lecteur d'animations (AnimationPlayer) cree pour le
# personnage, un peu comme on brancherait une feuille de style externe sur
# une page.
#
# joueur.gd appelle animer() a chaque image avec l'etat du joueur ; ce
# script choisit l'animation, sa vitesse de lecture et la place du modele
# (debout, a la surface de l'eau, assis sur le dragon).

const ANIMATIONS := "res://modeles/animations_ual.glb"

# Nom dans le jeu -> nom dans la bibliotheque, et si elle tourne en boucle.
const CHOIX := {
	"repos": ["Idle_Loop", true],
	"marche": ["Walk_Loop", true],
	"trot": ["Jog_Fwd_Loop", true],
	"course": ["Sprint_Loop", true],
	"saut": ["Jump_Loop", true],
	"reception": ["Jump_Land", false],
	"nage": ["Swim_Fwd_Loop", true],
	"surplace": ["Swim_Idle_Loop", true],
	"selle": ["Sitting_Idle_Loop", true],
	"garde": ["Sword_Idle", true],              # epee en main, face a une cible
	"frappe": ["Sword_Attack", false],
	"sort": ["Spell_Simple_Shoot", false],
	"agenouille": ["Fixing_Kneeling", true],    # depecer, cueillir, extraire
	"touche": ["Hit_Chest", false],             # mordu par un rodecroc
	"parle": ["Idle_Talking_Loop", true],       # villageois (habitants.gd)
	"donne": ["Interact", false],               # villageois : tend un objet
}
# Les armes et outils qu'on peut tenir (modeles fabriques par
# blender/armes.py et blender/forage.py).
const ARMES := {"epee": "res://modeles/epee.glb", "baton": "res://modeles/baton.glb",
		"pic": "res://modeles/pic.glb"}
# Vitesse (m/s) a laquelle chaque allure a ete animee : la lecture est
# acceleree ou ralentie pour que les pieds ne glissent pas sur le sol.
const VITESSE := {"marche": 0.97, "trot_court": 5.36 * 0.6, "trot": 5.36, "course": 8.25, "nage": 2.18}
# Le trot de la bibliotheque est fait pour 5,4 m/s : plus lent, il donnait
# de trop grandes enjambees. "trot_court" est le meme mouvement en plus
# petit (60 % du balancement autour de sa pose moyenne) : des pas plus
# courts, a la bonne cadence vers 3 m/s.
const PART_TROT_COURT := 0.6

# Os dont l'animation garde les deplacements ; les autres ne gardent que
# leurs rotations, sinon le personnage prendrait les proportions du
# mannequin qui a servi a animer.
const OS_DEPLACES := ["root", "pelvis"]

# Place du modele (ses pieds) par rapport au centre du corps du joueur
# (Corps, a 0,9 m au-dessus des pieds).
const DEBOUT := Vector3(0, -0.9, 0)
# Dans l'eau, l'origine des animations de nage est la ligne d'eau, et le
# joueur flotte les pieds 1,2 m sous la surface (ligne_flottaison dans
# joueur.gd) : 1,2 - 0,9.
const A_L_EAU := Vector3(0, 0.3, 0)
# En selle : le dos du dragon est sous les pieds du joueur (0,9 m sous
# Corps). Assis, le bassin est 0,54 m au-dessus de l'origine et 0,33 m en
# arriere ; on descend de la hauteur d'une chaise (0,42 m) et on avance
# de 0,33 m pour que les fesses tombent sur la selle ; 3 cm de plus pour
# qu'elles touchent l'arete du dos (mesure : a 1 cm pres dans toutes les
# animations du dragon).
const EN_SELLE := Vector3(0, -0.9 - 0.45, -0.33)
# En selle, a califourchon : l'animation d'origine est assise sur une
# chaise (cuisses a plat vers l'avant, tibias droits), ce qui mettait les
# pieds dans les flancs du dragon. On oriente donc la cuisse puis le tibia
# (repere du squelette : +X gauche, +Y haut, +Z avant ; jambe gauche, la
# droite en miroir). Directions trouvees en mesurant le corps du dragon
# sous la selle (dos etroit, ventre plus large) : cuisse vers le bas et le
# cote, tibia qui pend, pied un peu en dehors et en arriere. Le genou plie
# alors dans son axe (a 1 degre pres).
const CUISSE_SELLE := Vector3(0.7, -0.5, 0.3)
const TIBIA_SELLE := Vector3(0.25, -1.0, -0.15)
# Pas chasses (Q / D a pied) : la bibliotheque n'a pas de pas de cote, on
# les fabrique sur la pose de repos (ou de garde). Les jambes s'ouvrent
# puis se referment en cadence ; le pied de tete se leve en s'ouvrant, celui
# de queue en le rejoignant. Angles en degres.
const CHASSE_ECART := 17.0     # ouverture de chaque cuisse, pieds ecartes
const CHASSE_LEVER := 20.0     # la cuisse monte vers l'avant (le genou, du double)
const CHASSE_PAS := 0.55       # metres gagnes par pas (ouvrir + fermer)
const LONGUEUR_JAMBE := 0.9    # de la hanche au sol, pour garder les pieds au sol

var animation: AnimationPlayer
var squelette: Skeleton3D
var en_selle := false
var en_l_air := 0.0        # depuis combien de temps on ne touche plus le sol
var reception := 0.0       # temps restant de l'animation de reception
var action_restante := 0.0 # un geste en cours (frappe, sort...) : on le laisse finir
var garde := false         # epee en main face a une cible vivante (voir combat.gd)
var main: BoneAttachment3D # suit l'os de la main droite ; l'arme y est accrochee
var prise := Transform3D() # place de l'arme dans la main, calculee une fois
var chasse := 0.0          # vitesse de cote (m/s, + vers la droite) ; 0 hors pas chasses
var phase_chasse := 0.0    # ou en est le pas (0 a 1 : ouvrir, puis fermer)
var poids_chasse := 0.0    # 0 a 1 : entree et sortie en douceur


func _ready() -> void:
	var modele: Node3D = get_child(0)
	squelette = modele.find_children("*", "Skeleton3D")[0]
	for visuel: MeshInstance3D in modele.find_children("*", "MeshInstance3D"):
		visuel.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC

	animation = AnimationPlayer.new()
	modele.add_child(animation)
	animation.add_animation_library("", _bibliotheque(modele))
	animation.mixer_applied.connect(_ecarter_jambes)
	animation.mixer_applied.connect(_pas_chasses)
	_calculer_prise()
	animation.play("repos")
	position = DEBOUT


func _calculer_prise() -> void:
	# Ou mettre l'arme dans la main ? On regarde la main fermee de
	# l'animation "garde" (elle serre une epee invisible) : la poignee passe
	# entre les jointures et le bout des doigts replies, le long de la ligne
	# auriculaire -> index ; la lame sort du cote de l'index.
	animation.play("garde")
	animation.seek(0.0, true)
	var os_ := func(nom: String) -> Transform3D:
		return squelette.get_bone_global_pose(squelette.find_bone(nom))
	var paume: Transform3D = os_.call("hand_r")
	var index: Vector3 = os_.call("index_01_r").origin
	var auriculaire: Vector3 = os_.call("pinky_01_r").origin
	var jointures: Vector3 = (index + os_.call("middle_01_r").origin + os_.call("ring_01_r").origin + auriculaire) / 4.0
	var bouts := Vector3.ZERO
	for doigt in ["index", "middle", "ring", "pinky"]:
		bouts += os_.call(doigt + "_03_r").origin / 4.0
	var y := (index - auriculaire).normalized()
	var z: Vector3 = jointures - paume.origin
	z = (z - y * z.dot(y)).normalized()
	prise = paume.affine_inverse() * Transform3D(Basis(y.cross(z), y, z), (jointures + bouts) / 2.0)
	main = BoneAttachment3D.new()
	main.bone_name = "hand_r"
	squelette.add_child(main)


func tenir(arme: String, teintes := {}) -> void:
	# Change l'objet tenu en main droite ("" : mains nues). "teintes" :
	# materiaux a recolorer (objets fabriques : lame d'ambre, cristal
	# bleu...), nom du materiau -> couleur.
	for enfant in main.get_children():
		enfant.queue_free()
	if arme == "":
		return
	var objet: Node3D = load(ARMES[arme]).instantiate()
	objet.transform = prise
	for m: MeshInstance3D in objet.find_children("*", "MeshInstance3D"):
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i) as BaseMaterial3D
			if mat != null and teintes.has(mat.resource_name):
				var copie: BaseMaterial3D = mat.duplicate()
				copie.albedo_color = teintes[mat.resource_name]
				if copie.emission_enabled:
					copie.emission = teintes[mat.resource_name]
				m.set_surface_override_material(i, copie)
	main.add_child(objet)


func action(nom: String, duree: float, vitesse := 1.0) -> void:
	# Un geste (frappe, sort, recolte) qui passe avant les allures.
	# vitesse : plus vif ou plus lent que d'ordinaire (gestes composes).
	animation.play(nom, 0.12)
	animation.speed_scale = vitesse
	action_restante = duree


func garder(nom: String) -> void:
	# Un geste qui dure (extraire) : prolonge image apres image, tant que
	# combat.gd le demande.
	if animation.current_animation != nom:
		animation.play(nom, 0.2)
		animation.speed_scale = 1.0
	action_restante = maxf(action_restante, 0.25)


func _bibliotheque(modele: Node3D) -> AnimationLibrary:
	# Copie les animations voulues depuis animations_ual.glb, en les
	# adaptant au personnage.
	var source: Node = (load(ANIMATIONS) as PackedScene).instantiate()
	var lecteur: AnimationPlayer = source.find_children("*", "AnimationPlayer")[0]
	var mannequin: Skeleton3D = source.find_children("*", "Skeleton3D")[0]
	# Chemin du squelette vu depuis le modele (la ou le lecteur cherche).
	var chemin := str(modele.get_path_to(squelette))
	# Le bassin du personnage n'est pas a la meme hauteur que celui du
	# mannequin (jambes de longueur differente) : on decale ses positions
	# d'autant, sinon les pieds flotteraient ou s'enfonceraient.
	var b1 := squelette.find_bone("pelvis")
	var b2 := mannequin.find_bone("pelvis")
	var ecart_bassin := squelette.get_bone_rest(b1).origin - mannequin.get_bone_rest(b2).origin

	var biblio := AnimationLibrary.new()
	for nom: String in CHOIX:
		var d: String = CHOIX[nom][0]
		var nom_source := d if lecteur.has_animation(d) else d.trim_suffix("_Loop")
		var anim: Animation = lecteur.get_animation(nom_source).duplicate(true)
		for i in range(anim.get_track_count() - 1, -1, -1):
			var os_ := anim.track_get_path(i).get_concatenated_subnames()
			var genre := anim.track_get_type(i)
			if genre == Animation.TYPE_SCALE_3D \
					or (genre == Animation.TYPE_POSITION_3D and os_ not in OS_DEPLACES):
				anim.remove_track(i)
				continue
			anim.track_set_path(i, NodePath(chemin + ":" + os_))
			if genre == Animation.TYPE_POSITION_3D and os_ == "pelvis":
				for k in anim.track_get_key_count(i):
					anim.track_set_key_value(i, k, anim.track_get_key_value(i, k) + ecart_bassin)
		anim.loop_mode = Animation.LOOP_LINEAR if CHOIX[nom][1] else Animation.LOOP_NONE
		biblio.add_animation(nom, anim)
	source.free()
	biblio.add_animation("trot_court", _adoucir(biblio.get_animation("trot"), PART_TROT_COURT))
	return biblio


func _adoucir(allure: Animation, part: float) -> Animation:
	# Le meme mouvement en plus petit : a chaque instant, chaque os ne fait
	# que "part" du chemin entre sa pose moyenne dans l'allure et sa pose du
	# moment. Jambes et bras balancent moins (pas plus courts), mais gardent
	# la posture du trot : pieds sous le corps, buste penche.
	var a: Animation = allure.duplicate(true)
	for i in a.get_track_count():
		var genre := a.track_get_type(i)
		var nb := a.track_get_key_count(i)
		if nb < 2 or (genre != Animation.TYPE_ROTATION_3D and genre != Animation.TYPE_POSITION_3D):
			continue
		# Pose moyenne sur tout le cycle (moyenne des cles).
		var premiere: Variant = a.track_get_key_value(i, 0)
		var somme := Vector4.ZERO
		for k in nb:
			var v: Variant = a.track_get_key_value(i, k)
			if genre == Animation.TYPE_ROTATION_3D:
				var q: Quaternion = v
				# q et -q sont la meme rotation : on les range du meme cote.
				if q.dot(premiere) < 0.0:
					q = -q
				somme += Vector4(q.x, q.y, q.z, q.w)
			else:
				var p: Vector3 = v
				somme += Vector4(p.x, p.y, p.z, 0.0)
		somme /= nb
		for k in nb:
			var v: Variant = a.track_get_key_value(i, k)
			if genre == Animation.TYPE_ROTATION_3D:
				var moyenne := Quaternion(somme.x, somme.y, somme.z, somme.w).normalized()
				a.track_set_key_value(i, k, moyenne.slerp(v, part))
			else:
				a.track_set_key_value(i, k, Vector3(somme.x, somme.y, somme.z).lerp(v, part))
	return a

func animer(delta: float, au_sol: bool, nage: bool, monte: bool, vitesse: Vector3, devant: Vector3) -> void:
	en_selle = monte
	if action_restante > 0.0 and not monte and not nage:
		action_restante -= delta
		chasse = 0.0
		poids_chasse = move_toward(poids_chasse, 0.0, 6.0 * delta)
		position = position.lerp(DEBOUT, minf(1.0, 10.0 * delta))
		return
	action_restante = 0.0
	var avant := vitesse.dot(devant)         # m/s vers l'avant (negatif : a reculons)
	var plate := Vector2(vitesse.x, vitesse.z).length()
	var voulue := "repos"
	var lecture := 1.0                       # vitesse de lecture (-1 = a l'envers)
	var place := DEBOUT

	# Un petit temps avant de passer en "saut" : sur une bosse ou une pente,
	# le joueur decolle du sol une fraction de seconde sans sauter.
	var vole_avant := en_l_air
	en_l_air = 0.0 if (au_sol or nage or monte) else en_l_air + delta
	if au_sol and vole_avant > 0.5:
		reception = 0.5                      # on retombe d'un vrai saut
	reception = maxf(0.0, reception - delta)

	if monte:
		voulue = "selle"
		place = EN_SELLE
	elif nage:
		place = A_L_EAU
		if vitesse.length() > 0.5 and avant > -0.1:
			voulue = "nage"
			lecture = clampf(vitesse.length() / VITESSE["nage"], 0.6, 2.5)
		else:
			voulue = "surplace"
	elif en_l_air > 0.15:
		voulue = "saut"
	elif plate > 0.3 and absf(vitesse.dot(devant.cross(Vector3.UP))) > 1.5 * absf(avant):
		# Surtout de cote : pas chasses sur la pose de repos (ou de garde).
		voulue = "garde" if garde else "repos"
		chasse = vitesse.dot(devant.cross(Vector3.UP))
		phase_chasse = fmod(phase_chasse + delta * absf(chasse) / CHASSE_PAS, 1.0)
	elif plate > 0.3:
		# Allure selon la vitesse ; a reculons, la meme lue a l'envers.
		if plate < 2.0:
			voulue = "marche"
		elif plate < 4.5:
			voulue = "trot_court"
		elif plate < 6.5:
			voulue = "trot"
		else:
			voulue = "course"
		lecture = clampf(plate / VITESSE[voulue], 0.5, 2.5) * signf(avant if absf(avant) > 0.1 else 1.0)
	elif reception > 0.0:
		voulue = "reception"
	elif garde:
		voulue = "garde"

	if not (voulue in ["repos", "garde"] and plate > 0.3) or nage or monte:
		chasse = 0.0
	poids_chasse = move_toward(poids_chasse, 1.0 if chasse != 0.0 else 0.0, 6.0 * delta)
	if poids_chasse == 0.0:
		phase_chasse = 0.0
	if animation.current_animation != voulue:
		animation.play(voulue, 0.2)
	animation.speed_scale = lecture
	# Changement de place en douceur (un dixieme de seconde environ).
	position = position.lerp(place, minf(1.0, 10.0 * delta))


func _pas_chasses() -> void:
	# Apres chaque mise a jour de l'animation, comme _ecarter_jambes. Dans
	# le repere du squelette : avant +Z, gauche +X, haut +Y. Une cuisse
	# tournee autour de l'axe avant s'ecarte sur le cote ; autour de
	# l'axe gauche-droite, elle monte vers l'avant (angle negatif) ; le
	# genou plie dans l'autre sens. Les pieds gardent leur orientation (a
	# plat sur le sol) et le bassin descend d'autant que les jambes
	# ecartees raccourcissent.
	if poids_chasse <= 0.0 or en_selle:
		return
	var ouvre := (0.5 - 0.5 * cos(TAU * phase_chasse)) * poids_chasse   # 0 joints, 1 ecartes
	var leve := sin(TAU * phase_chasse) * poids_chasse                   # > 0 : pied de tete en l'air
	var ecart := deg_to_rad(CHASSE_ECART) * ouvre
	var bassin := squelette.find_bone("pelvis")
	var pose_bassin := squelette.get_bone_global_pose(bassin)
	pose_bassin.origin.y -= LONGUEUR_JAMBE * (1.0 - cos(ecart))
	var parent_bassin := squelette.get_bone_parent(bassin)
	var bas := pose_bassin.origin if parent_bassin < 0 \
			else squelette.get_bone_global_pose(parent_bassin).affine_inverse() * pose_bassin.origin
	squelette.set_bone_pose_position(bassin, bas)
	# La jambe "de tete" est du cote ou l'on va (chasse > 0 : la droite).
	for cote: Array in [["l", 1.0, chasse < 0.0], ["r", -1.0, chasse > 0.0]]:
		var lever := maxf(0.0, leve if cote[2] else -leve)
		var cuisse := squelette.find_bone("thigh_" + cote[0])
		var mollet := squelette.find_bone("calf_" + cote[0])
		var pied := squelette.find_bone("foot_" + cote[0])
		var pied_avant := squelette.get_bone_global_pose(pied).basis
		var tour := Basis(Vector3(0, 0, 1), ecart * cote[1]) \
				* Basis(Vector3(1, 0, 0), -deg_to_rad(CHASSE_LEVER) * lever)
		_tourner_os(cuisse, tour)
		var genou := (tour * Vector3(1, 0, 0)).normalized()
		_tourner_os(mollet, Basis(genou, deg_to_rad(CHASSE_LEVER * 2.0) * lever))
		# Le pied reprend son orientation d'avant : a plat.
		var locale := squelette.get_bone_global_pose(squelette.get_bone_parent(pied)).basis.inverse() * pied_avant
		squelette.set_bone_pose_rotation(pied, locale.get_rotation_quaternion())


func _tourner_os(os_: int, tour: Basis) -> void:
	# Tourne un os autour de son articulation, d'une rotation exprimee dans
	# le repere du squelette.
	var globale := tour * squelette.get_bone_global_pose(os_).basis
	var locale := squelette.get_bone_global_pose(squelette.get_bone_parent(os_)).basis.inverse() * globale
	squelette.set_bone_pose_rotation(os_, locale.get_rotation_quaternion())


func _ecarter_jambes() -> void:
	# Apres chaque mise a jour de l'animation : en selle, chaque jambe a
	# califourchon (CUISSE_SELLE, TIBIA_SELLE). La cuisse d'abord : le tibia
	# la suit, puis on l'oriente a son tour.
	if not en_selle:
		return
	for cote: Array in [["l", 1.0], ["r", -1.0]]:
		var miroir := Vector3(cote[1], 1.0, 1.0)
		var cuisse := squelette.find_bone("thigh_" + cote[0])
		var genou := squelette.find_bone("calf_" + cote[0])
		var pied := squelette.find_bone("foot_" + cote[0])
		_viser(cuisse, genou, CUISSE_SELLE * miroir)
		_viser(genou, pied, TIBIA_SELLE * miroir)


func _viser(os_: int, enfant: int, direction: Vector3) -> void:
	# Tourne l'os autour de son articulation pour que l'os suivant soit dans
	# "direction" (la rotation la plus courte, comme une cinematique inverse
	# tres simple).
	var vers := squelette.get_bone_global_pose(enfant).origin - squelette.get_bone_global_pose(os_).origin
	_tourner_os(os_, Basis(Quaternion(vers.normalized(), direction.normalized())))
