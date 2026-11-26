extends SkeletonModifier3D
# Pose de demonstration ajoutee au rig du dragon de glace. Le modificateur
# travaille apres les clips et Godot restaure leur pose avant l'image suivante.
const PAS := 1.4
const APPUI := 0.62
# Un cycle couvre deux enjambees : moins d'appuis et davantage de bond.
const PAS_COURSE := 6.4
const APPUI_COURSE := 0.22
const LEVEE_COURSE := 0.52
# Pose repliee avec du volume : coude decolle, poignet releve et doigts
# en eventail. Un simple relachement du poids de repli restait trop plat.
const FERMETURE_AILES := 1.0
const DOIGTS_REPLIES := [Vector3(0.26, -0.15, 1.0),
	Vector3(0.08, -0.48, 1.0), Vector3(0.18, -0.30, 1.0)]
var squelette: Skeleton3D
var vers_assiette := Transform3D.IDENTITY
var ailes: Array[Array] = []
var jambes: Array[Array] = []
var pieds_repos: Array[Vector3] = []
var orientations_pieds: Array[Basis] = []
var os_corps := {}
var queue: Array[int] = []
var repli := 1.0
var marche := 0.0
var phase := 0.0
var course := 0.0


func configurer(sk: Skeleton3D, repere: Transform3D) -> void:
	squelette = sk
	vers_assiette = repere
	for nom: String in ["Bone001_01", "Bone002_02", "Bone004_04", "Bone027_042", "Bone102_053"]:
		os_corps[nom] = sk.find_bone(nom)
	for nom: String in ["Bone015_075", "Bone017_077", "Bone019_079", "Bone021_081", "Bone023_083", "Bone025_085"]:
		queue.append(sk.find_bone(nom))
	for noms in [
		["Bone053_015", "Bone062_016", "Bone063_017", "Bone058_020", "Bone064_021", "Bone059_024", "Bone065_025", "Bone061_028"],
		["Bone100_029", "Bone089_030", "Bone090_00", "Bone097_033", "Bone091_034", "Bone094_037", "Bone092_038", "Bone098_041"],
		["Bone030_065", "Bone031_066", "Bone032_067", "Bone033_068"],
		["Bone076_070", "Bone077_071", "Bone078_072", "Bone079_073"]]:
		var indices: Array[int] = []
		for nom: String in noms:
			var indice := sk.find_bone(nom)
			if indice < 0:
				return
			indices.append(indice)
		if indices.size() == 8:
			ailes.append(indices)
		else:
			jambes.append(indices)
			pieds_repos.append(vers_assiette*sk.get_bone_global_pose(indices[-1]).origin)
			orientations_pieds.append(sk.get_bone_global_pose(indices[-1]).basis)


func avancer(distance_signee: float, delta: float, au_sol: bool, courir := false) -> void:
	repli = move_toward(repli, 1.0 if au_sol else 0.0, delta*2.5)
	var avance := au_sol and absf(distance_signee) > 0.0001
	marche = move_toward(marche, 1.0 if avance else 0.0, delta*5.0)
	course = move_toward(course, 1.0 if courir and avance and distance_signee > 0 else 0.0, delta*4.0)
	if avance:
		phase = fposmod(phase+distance_signee/lerpf(PAS, PAS_COURSE, smoothstep(0, 1, course)), 1.0)


func _process_modification() -> void:
	if ailes.size() != 2 or jambes.size() != 2:
		return
	var poids := smoothstep(0.0, 1.0, repli)
	var poids_ailes := poids*FERMETURE_AILES
	if poids > 0.0:
		for i in 2:
			var a: Array = ailes[i]
			var cote := 1.0 if i == 0 else -1.0
			# Garder de l'air sous le coude et le poignet. Les doigts ont
			# trois directions distinctes pour ne pas ecraser les membranes
			# dans un seul plan parallele au dos.
			_viser(a[0], a[1], Vector3(cote*0.60, 0.34, 0.52), poids_ailes)
			_viser(a[1], a[2], Vector3(cote*0.25, 0.06, 0.95), poids_ailes)
			for j in 3:
				var direction: Vector3 = DOIGTS_REPLIES[j]*Vector3(cote, 1, 1)
				var doigt := 2+j*2
				_viser(a[doigt], a[doigt+1], direction, poids_ailes)
		_animer_corps(poids*marche)
	if poids > 0.0:
		for i in 2:
			var j: Array = jambes[i]
			var pas := trajectoire_pied(fposmod(phase+i*0.5, 1.0), smoothstep(0, 1, course))
			var actuelle := squelette.get_bone_global_pose(j[-1])
			var cible := vers_assiette.affine_inverse()*(pieds_repos[i]+pas*marche)
			_placer_patte(j, actuelle.origin.lerp(cible, poids),
				Basis(actuelle.basis.get_rotation_quaternion().slerp(orientations_pieds[i].get_rotation_quaternion(), poids)))


func _animer_corps(poids: float) -> void:
	if poids <= 0.0:
		return
	var cycle := phase*TAU
	var rapide := smoothstep(0, 1, course)
	var appui_actuel := lerpf(APPUI, APPUI_COURSE, rapide)
	# Transfert du poids vers la patte d'appui ; le bassin descend entre
	# deux appuis, puis remonte au milieu du pas. Les pieds sont resolus
	# ensuite pour garder leur contact malgre ce mouvement du corps.
	var appui := cos((phase-appui_actuel*0.5)*TAU)
	var vertical := -0.025+0.025*cos((phase-APPUI*0.5)*TAU*2.0)
	# A la course : bassin plus bas pendant la poussee et breve suspension
	# entre les appuis. Les deux pattes se soulevent alors ensemble.
	var demi_cycle := fposmod(phase, 0.5)
	var suspension := sin(clampf((demi_cycle-APPUI_COURSE)/(0.5-APPUI_COURSE), 0, 1)*PI)
	suspension *= suspension
	vertical = lerpf(vertical, -0.16+0.32*suspension, rapide)
	var hanche: int = os_corps.Bone001_01
	var p := squelette.get_bone_global_pose(hanche).origin
	p += vers_assiette.basis.inverse()*Vector3(appui*lerpf(0.035, 0.015, rapide), vertical, 0)*poids
	var parent := squelette.get_bone_parent(hanche)
	squelette.set_bone_pose_position(hanche, squelette.get_bone_global_pose(parent).affine_inverse()*p)
	_tourner_corps(hanche, Vector3(-0.04*rapide+0.015*sin(cycle*2.0), 0.045*sin(cycle), -0.025*appui)*poids)
	# Le buste et le cou compensent le bassin ; les bras accompagnent les
	# jambes en opposition. Les ailes deja repliees suivent le thorax.
	_tourner_corps(os_corps.Bone002_02, Vector3(-0.06*rapide-0.010*sin(cycle*2.0), -0.070*sin(cycle), 0.012*appui)*poids)
	_tourner_corps(os_corps.Bone004_04, Vector3(0.06*rapide-0.012*sin(cycle*2.0), 0.015*sin(cycle), 0.008*appui)*poids)
	var balancement := lerpf(0.14, 0.32, rapide)*sin(cycle+0.35)
	_tourner_corps(os_corps.Bone027_042, Vector3(balancement, 0, 0.015*appui)*poids)
	_tourner_corps(os_corps.Bone102_053, Vector3(-balancement, 0, -0.015*appui)*poids)
	# Une onde retardee parcourt la queue pour equilibrer la rotation du
	# bassin, avec une amplitude repartie sur plusieurs articulations.
	for i in queue.size():
		var onde := sin(cycle+1.0-i*0.35)
		var lacet := onde*(0.014+i*0.002)*lerpf(1.0, 0.65, rapide)
		if i == 0:
			lacet -= 0.045*sin(cycle)
		_tourner_corps(queue[i], Vector3(0.004*cos(cycle*2.0-i*0.3), lacet, 0)*poids)


func _tourner_corps(os: int, angles: Vector3) -> void:
	var rotation := vers_assiette.basis.inverse()*Basis.from_euler(angles)*vers_assiette.basis
	_orienter(os, rotation*squelette.get_bone_global_pose(os).basis)


static func trajectoire_pied(t: float, rapide := 0.0) -> Vector3:
	# Pendant l'appui, le pied recule exactement de la distance parcourue
	# par le corps. Pendant le retour, il se leve et repasse devant.
	var appui := lerpf(APPUI, APPUI_COURSE, rapide)
	var longueur := lerpf(PAS, PAS_COURSE, rapide)
	if t < appui:
		return Vector3(0, 0, longueur*(t-appui*0.5))
	var retour := (t-appui)/(1.0-appui)
	return Vector3(0, sin(retour*PI)*lerpf(0.20, LEVEE_COURSE, rapide),
		lerpf(longueur*appui*0.5, -longueur*appui*0.5, smoothstep(0.0, 1.0, retour)))


func _viser(os: int, enfant: int, direction: Vector3, poids: float) -> void:
	var depuis := squelette.get_bone_global_pose(enfant).origin-squelette.get_bone_global_pose(os).origin
	var vers := vers_assiette.basis.inverse()*direction
	var rotation := Quaternion.IDENTITY.slerp(Quaternion(depuis.normalized(), vers.normalized()), poids)
	_orienter(os, Basis(rotation)*squelette.get_bone_global_pose(os).basis)


func _orienter(os: int, globale: Basis) -> void:
	var parent := squelette.get_bone_parent(os)
	var repere := squelette.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	squelette.set_bone_pose_rotation(os, (repere.inverse()*globale).orthonormalized().get_rotation_quaternion())


func _placer_patte(os: Array, cible: Vector3, orientation: Basis) -> void:
	# Inclure le jarret : garder le bas de la patte rigide limitait la
	# portee et faisait glisser les pieds avec les grandes enjambees.
	var points: Array[Vector3] = []
	var longueurs: Array[float] = []
	var longueur := 0.0
	for i: int in os:
		points.append(squelette.get_bone_global_pose(i).origin)
	for i in range(points.size()-1):
		var segment := points[i].distance_to(points[i+1])
		longueurs.append(segment)
		longueur += segment
	var racine := points[0]
	if racine.distance_to(cible) >= longueur:
		var direction := racine.direction_to(cible)
		for i in longueurs.size():
			points[i+1] = points[i]+direction*longueurs[i]
	else:
		for iteration in 12:
			points[-1] = cible
			for i in range(points.size()-2, -1, -1):
				points[i] = points[i+1]+points[i+1].direction_to(points[i])*longueurs[i]
			points[0] = racine
			for i in longueurs.size():
				points[i+1] = points[i]+points[i].direction_to(points[i+1])*longueurs[i]
			if points[-1].distance_to(cible) < 0.0001:
				break
	# Uniquement des rotations : aucun segment ni echelle n'est allonge.
	for i in longueurs.size():
		var depuis := squelette.get_bone_global_pose(os[i+1]).origin-squelette.get_bone_global_pose(os[i]).origin
		var rotation := Quaternion(depuis.normalized(), points[i].direction_to(points[i+1]))
		_orienter(os[i], Basis(rotation)*squelette.get_bone_global_pose(os[i]).basis)
	_orienter(os[-1], orientation)
