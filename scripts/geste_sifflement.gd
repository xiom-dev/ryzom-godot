extends SkeletonModifier3D
# Geste de demonstration : index et majeur droits portes a la bouche.
# Les groupes explicites couvrent aussi les os natifs exportes a plat.
var sk: Skeleton3D
var os := {}
var bras: Array[int] = []
var avant_bras: Array[int] = []
var main: Array[int] = []
var doigts: Array[Array] = []
var pret := false
var bouche_locale := Vector3.ZERO
var poids := 0.0
var poses_sans_geste := {}


func configurer(squelette: Skeleton3D, natif: bool) -> void:
	sk = squelette
	var noms: Array = ["Bip01 Head", "Bip01 R UpperArm", "Bip01 R Forearm", "Bip01 R Hand",
		"Bip01 R Finger1", "Bip01 R Finger12", "Bip01 R Finger2", "Bip01 R Finger22", "Bip01 R Finger4"] if natif else [
		"Head", "upperarm_r", "lowerarm_r", "hand_r", "index_01_r", "index_03_r", "middle_01_r", "middle_03_r", "pinky_01_r"]
	var cles := ["tete", "epaule", "coude", "main", "index", "bout_index", "majeur", "bout_majeur", "auriculaire"]
	for i in noms.size():
		os[cles[i]] = sk.find_bone(noms[i])
		if os[cles[i]] < 0:
			return
	# Point des levres calibre sur le visuel, pas sur l'origine de l'os
	# de tete (qui est plus en arriere). Le point suivra ses rotations.
	var levres := Vector3(0, 0.025, 0.165) if natif else Vector3(0, 0.06, 0.11)
	bouche_locale = sk.get_bone_global_pose(os.tete).basis.inverse()*levres
	for i in sk.get_bone_count():
		var nom := sk.get_bone_name(i)
		var est_doigt := nom.begins_with("Bip01 R Finger") if natif else (
			nom.ends_with("_r") and (nom.begins_with("index_") or nom.begins_with("middle_") or nom.begins_with("ring_") or nom.begins_with("pinky_") or nom.begins_with("thumb_")))
		if i == os.epaule or i == os.coude or i == os.main or est_doigt:
			bras.append(i)
		if i == os.coude or i == os.main or est_doigt:
			avant_bras.append(i)
		if i == os.main or est_doigt:
			main.append(i)
	for doigt: String in ["3", "4"]:
		var groupe: Array[int] = []
		for suffixe: String in ["", "1", "2"]:
			var nom := "Bip01 R Finger"+doigt+suffixe if natif else (
				("ring" if doigt == "3" else "pinky")+"_0%d_r" % (groupe.size()+1))
			var indice := sk.find_bone(nom)
			if indice < 0:
				return
			groupe.append(indice)
		doigts.append(groupe)
	pret = true


func _process_modification() -> void:
	if not pret or poids <= 0.0:
		return
	# Le rig natif exporte ses os a plat. Interpoler leurs translations
	# independamment de leurs rotations deforme le skin entre deux poses.
	# Animer les rotations rigides du bras, en conservant ses longueurs.
	poses_sans_geste.clear()
	for i: int in bras:
		poses_sans_geste[i] = [sk.get_bone_pose_position(i), sk.get_bone_pose_rotation(i), sk.get_bone_pose_scale(i)]
	var a := sk.get_bone_global_pose(os.epaule).origin
	var b := sk.get_bone_global_pose(os.coude).origin
	var c := sk.get_bone_global_pose(os.main).origin
	var index := sk.get_bone_global_pose(os.index).origin
	var majeur := sk.get_bone_global_pose(os.majeur).origin
	var petit := sk.get_bone_global_pose(os.auriculaire).origin
	var bout := (sk.get_bone_global_pose(os.bout_index).origin+sk.get_bone_global_pose(os.bout_majeur).origin)*0.5
	var longueur := (majeur-c).normalized()
	var largeur := index-petit
	largeur = (largeur-longueur*largeur.dot(longueur)).normalized()
	var repere := Basis(largeur, longueur, largeur.cross(longueur))
	var direction := Vector3(0, 0.45, -0.89).normalized()
	var tourne := Basis(Vector3.RIGHT, direction, Vector3.RIGHT.cross(direction))*repere.inverse()
	var bouche := sk.get_bone_global_pose(os.tete)*bouche_locale
	var cible := bouche-tourne*(bout-c)
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var distance := clampf(a.distance_to(cible), absf(l1-l2)+0.001, l1+l2-0.001)
	var axe := a.direction_to(cible)
	var pole := Vector3(-1, -0.2, 0.4)
	pole = (pole-axe*pole.dot(axe)).normalized()
	var avance := (l1*l1-l2*l2+distance*distance)/(2.0*distance)
	var coude := a+axe*avance+pole*sqrt(maxf(0, l1*l1-avance*avance))
	var rotation := Basis(Quaternion((b-a).normalized(), (coude-a).normalized()))
	_transformer(bras, a, rotation)
	b = sk.get_bone_global_pose(os.coude).origin
	c = sk.get_bone_global_pose(os.main).origin
	rotation = Basis(Quaternion((c-b).normalized(), (a+axe*distance-b).normalized()))
	_transformer(avant_bras, b, rotation)
	# La rotation finale de la main reprend le repere de ses doigts apres IK.
	c = sk.get_bone_global_pose(os.main).origin
	index = sk.get_bone_global_pose(os.index).origin
	majeur = sk.get_bone_global_pose(os.majeur).origin
	petit = sk.get_bone_global_pose(os.auriculaire).origin
	longueur = (majeur-c).normalized()
	largeur = index-petit
	largeur = (largeur-longueur*largeur.dot(longueur)).normalized()
	repere = Basis(largeur, longueur, largeur.cross(longueur))
	rotation = Basis(Vector3.RIGHT, direction, Vector3.RIGHT.cross(direction))*repere.inverse()
	_transformer(main, c, rotation)
	# Annulaire et auriculaire replies ; index et majeur restent a la bouche.
	for groupe: Array in doigts:
		var origine := sk.get_bone_global_pose(groupe[0]).origin
		rotation = Basis(Vector3.RIGHT, -1.2)
		_transformer(groupe, origine, rotation)
		origine = sk.get_bone_global_pose(groupe[1]).origin
		rotation = Basis(Vector3.RIGHT, -0.65)
		_transformer(groupe.slice(1), origine, rotation)


func _transformer(indices: Array, pivot: Vector3, rotation: Basis) -> void:
	rotation = Basis(Quaternion.IDENTITY.slerp(rotation.get_rotation_quaternion(), poids))
	var changement := Transform3D(rotation, pivot-rotation*pivot)
	var poses: Array[Transform3D] = []
	for i: int in indices:
		poses.append(changement*sk.get_bone_global_pose(i))
	for k in indices.size():
		var i: int = indices[k]
		var parent := sk.get_bone_parent(i)
		var locale := poses[k] if parent < 0 else sk.get_bone_global_pose(parent).affine_inverse()*poses[k]
		sk.set_bone_pose_position(i, locale.origin)
		sk.set_bone_pose_rotation(i, locale.basis.get_rotation_quaternion())


func arreter() -> void:
	poids = 0.0
	if not active:
		return
	active = false
	# Restaurer aussi quand le clip de base est en pause ou n'anime pas
	# certaines translations. Ne laisser aucun os dans la pose du geste.
	for i: int in poses_sans_geste:
		var pose: Array = poses_sans_geste[i]
		sk.set_bone_pose_position(i, pose[0])
		sk.set_bone_pose_rotation(i, pose[1])
		sk.set_bone_pose_scale(i, pose[2])
	sk.force_update_all_bone_transforms()
	poses_sans_geste.clear()
