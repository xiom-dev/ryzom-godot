extends RefCounted
# Essai 4 du banc d'essai (Winch Gate) : ombres du soleil en temps reel.
# Touche O dans la demo, trois niveaux en boucle :
#   0 = comme Ryzom : seuls les personnages et les creatures (les modeles a
#       squelette, comme les CSkeletonModel de NeL) projettent une ombre, et
#       seulement a moins de 10 m de la camera (ShadowsClipFar = 10 dans
#       client_cfg.cpp), floutee. Le reste ne projette rien : dans Ryzom, les
#       ombres du decor sont cuites dans les lumels du sol et ne bougent pas.
#   1 = proches : tout projette (batiments, arbres, terrain), une seule
#       carte d'ombre 2048 jusqu'a 40 m.
#   2 = etendues : tout projette, deux tranches dans une carte 2048 jusqu'a
#       150 m.
# Tant que O n'a pas ete presse, la demo garde son propre reglage.
const NOMS := ["comme Ryzom (personnages, 10 m)", "proches (tout, 40 m)", "étendues (tout, 150 m)"]
const REGLAGES := [
	{"mode": DirectionalLight3D.SHADOW_ORTHOGONAL, "distance": 10.0, "taille": 1024, "flou": 2.5},
	{"mode": DirectionalLight3D.SHADOW_ORTHOGONAL, "distance": 40.0, "taille": 2048, "flou": 1.0},
	{"mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "distance": 150.0, "taille": 2048, "flou": 1.0},
]
var niveau := -1
# Reglage d'ombre d'origine de chaque objet coupe au niveau 0, pour le rendre.
var originaux := {}
var arbre: SceneTree = null

func suivant(racine: Node3D, soleil: DirectionalLight3D) -> String:
	activer(racine, soleil, (niveau + 1) % 3)
	return NOMS[niveau]

# Renvoie le nombre d'objets du decor prives d'ombre (niveau 0) ou rendus.
func activer(racine: Node3D, soleil: DirectionalLight3D, valeur: int) -> int:
	niveau = clampi(valeur, 0, 2)
	arbre = racine.get_tree()
	var nombre := 0
	if niveau == 0:
		for g in racine.find_children("*", "GeometryInstance3D", true, false):
			if _couper(g):
				nombre += 1
		# Les creatures et objets qui apparaissent ensuite suivent la regle.
		if not arbre.node_added.is_connected(_ajoute):
			arbre.node_added.connect(_ajoute)
	else:
		if arbre.node_added.is_connected(_ajoute):
			arbre.node_added.disconnect(_ajoute)
		for g in originaux:
			if is_instance_valid(g):
				(g as GeometryInstance3D).cast_shadow = originaux[g]
				nombre += 1
		originaux.clear()
	var r: Dictionary = REGLAGES[niveau]
	soleil.shadow_enabled = true
	soleil.directional_shadow_mode = r.mode
	soleil.directional_shadow_max_distance = r.distance
	soleil.shadow_blur = r.flou
	RenderingServer.directional_shadow_atlas_set_size(r.taille, true)
	return nombre

static func est_personnage(g: Node) -> bool:
	if g is MeshInstance3D and (g as MeshInstance3D).skin != null:
		return true
	var p := g.get_parent()
	while p != null:
		if p is Skeleton3D or p is CharacterBody3D:
			return true
		p = p.get_parent()
	return false

func _couper(g: Node) -> bool:
	var geo := g as GeometryInstance3D
	if geo == null or originaux.has(geo) or est_personnage(geo):
		return false
	if geo.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return false
	originaux[geo] = geo.cast_shadow
	geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return true

func _ajoute(n: Node) -> void:
	if n is GeometryInstance3D:
		_couper(n)
