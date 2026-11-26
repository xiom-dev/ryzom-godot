extends Node3D
# La faune de l'ile : des troupeaux de tarlins (voir creature.gd) et deux
# rodecrocs, des carnassiers qui vivent seuls dans les collines (voir
# rodecroc.gd).
#
# Chaque troupeau a un coin d'origine ; son centre s'y promene lentement
# (toutes les minutes environ, il part brouter un peu plus loin) et ses
# membres le suivent. Si l'un d'eux est attaque, le troupeau entier
# s'enfuit, et son centre se deplace loin du danger. Un tarlin mort et
# depece disparait ; le troupeau retrouve un membre un peu plus tard,
# hors de la vue du joueur. Un rodecroc depece est remplace de la meme
# facon, a sa taniere.
#
# Une faune vivante, comme dans Ryzom : a chaque saison, les troupeaux
# changent de paturage et y vont a pied (la transhumance) ; en ete, ils
# montent dans les collines, sur le territoire des rodecrocs, qui chassent
# alors bien plus souvent. La nuit, les tarlins se reposent, serres les
# uns contre les autres, et les rodecrocs ont faim deux fois plus vite.

const CREATURE := preload("res://scripts/creature.gd")
const RODECROC := preload("res://scripts/rodecroc.gd")

@export var terrain: Node3D
@export var joueur: Node3D
@export var saisons: Node                # saisons.gd : saison et heure (facultatif)
@export var taille_troupeau := 5
@export var rayon_promenade := 30.0      # le centre reste a cette distance de l'origine
@export var delai_naissance := 90.0      # secondes avant de remplacer un tarlin disparu
# Tanieres des rodecrocs (x, z), dans les collines du sud.
@export var tanieres: Array[Vector2] = [Vector2(48, 62), Vector2(-52, 48)]
@export var delai_rodecroc := 150.0

# Paturages (x, z) de chaque troupeau, saison par saison (printemps, ete,
# automne, hiver) ; tous verifies sur la terre ferme.
const PATURAGES := [
	[Vector2(-66, -40), Vector2(-15, 25), Vector2(70, 10)],      # le plateau
	[Vector2(45, 40), Vector2(-30, 70), Vector2(-40, 35)],       # les collines, pres des tanieres
	[Vector2(-50, -75), Vector2(-45, -20), Vector2(70, -25)],    # autour du lagon
	[Vector2(-100, 24), Vector2(28, 102), Vector2(92, 44)],      # a l'abri, pres de la greve
]

var troupeaux: Array[Dictionary] = []    # {origine, centre, membres, prochain}
var predateurs: Array[Dictionary] = []   # {maison, bete, attente}
var hasard := RandomNumberGenerator.new()


func _ready() -> void:
	hasard.seed = 31
	var saison: int = saisons.saison_actuelle() if saisons != null else 0
	if saisons != null:
		saisons.nouvelle_saison.connect(_changer_de_paturage)
	for o: Vector2 in PATURAGES[saison]:
		var centre := point_libre(Vector3(o.x, 0, o.y), 0.0)
		var t := {"origine": centre, "centre": centre, "membres": [],
				"prochain": hasard.randf_range(30.0, 70.0), "attente": 0.0}
		troupeaux.append(t)
		for i in taille_troupeau:
			_naitre(t, point_libre(centre, 8.0))
	for o in tanieres:
		var p := {"maison": point_libre(Vector3(o.x, 0, o.y), 0.0), "bete": null, "attente": 0.0}
		predateurs.append(p)
		_naitre_rodecroc(p)


func _naitre_rodecroc(p: Dictionary) -> void:
	var r: Rodecroc = RODECROC.new()
	r.troupeau = self
	r.maison = p["maison"]
	r.position = p["maison"]
	r.rotation.y = hasard.randf() * TAU
	add_child(r)
	p["bete"] = r


func _naitre(t: Dictionary, ou: Vector3) -> void:
	var c: Creature = CREATURE.new()
	c.troupeau = self
	var s := hasard.randf_range(0.85, 1.15)
	c.scale = Vector3(s, s, s)
	c.position = ou
	c.rotation.y = hasard.randf() * TAU
	add_child(c)
	t["membres"].append(c)


func _changer_de_paturage(saison: int, tout_de_suite: bool) -> void:
	# Nouvelle saison : chaque troupeau a un autre paturage. En cours de
	# partie, ses membres y vont a pied (creature.gd suit un centre lointain
	# sans flaner) ; a la reprise d'une partie, ils y sont deja.
	for i in troupeaux.size():
		var t: Dictionary = troupeaux[i]
		var o: Vector2 = PATURAGES[saison][i % PATURAGES[saison].size()]
		var centre := point_libre(Vector3(o.x, 0, o.y), 0.0)
		if centre.distance_to(t["origine"]) < 1.0:
			continue
		t["origine"] = centre
		t["centre"] = centre
		t["prochain"] = hasard.randf_range(60.0, 100.0)
		if tout_de_suite:
			for c: Creature in t["membres"]:
				if c.vivant():
					c.global_position = point_libre(centre, 8.0)
					c.cible = c.global_position


func nuit() -> bool:
	# Du coucher (19 h 30) au lever du soleil (5 h).
	if saisons == null:
		return false
	var h: float = saisons.ciel.heure
	return h >= 19.5 or h < 5.0


func position_troupeau(t: Dictionary) -> Vector3:
	# Ou se trouvent vraiment ses membres (pour la carte) : leur moyenne.
	var somme := Vector3.ZERO
	var n := 0
	for c: Creature in t["membres"]:
		if c.vivant():
			somme += c.global_position
			n += 1
	return somme / n if n > 0 else t["centre"]


func centre_de(c: Creature) -> Vector3:
	for t in troupeaux:
		if c in t["membres"]:
			return t["centre"]
	return c.global_position


func alerter(d_ou: Vector3) -> void:
	# Un membre attaque : tout son troupeau fuit, et le centre s'eloigne.
	for t in troupeaux:
		var proche := false
		for c: Creature in t["membres"]:
			if c.global_position.distance_to(d_ou) < 40.0:
				proche = true
		if not proche:
			continue
		var fuite: Vector3 = t["centre"] + (t["centre"] - d_ou).normalized() * 25.0
		t["centre"] = point_libre(fuite, 0.0)
		for c: Creature in t["membres"]:
			c.fuir(d_ou, hasard.randf_range(5.0, 8.0))


func _process(delta: float) -> void:
	for t in troupeaux:
		# Le centre part brouter ailleurs de temps en temps.
		t["prochain"] -= delta
		if t["prochain"] <= 0.0:
			t["prochain"] = hasard.randf_range(45.0, 90.0)
			t["centre"] = point_libre(t["origine"], rayon_promenade)
		# Les morts depeces s'effacent ; on compte ceux qui manquent.
		for c: Creature in t["membres"].duplicate():
			if c.depece:
				t["membres"].erase(c)
				c.queue_free()
		if t["membres"].size() < taille_troupeau:
			t["attente"] += delta
			var ou := point_libre(t["centre"], 8.0)
			if t["attente"] > delai_naissance and ou.distance_to(joueur.global_position) > 35.0:
				t["attente"] = 0.0
				_naitre(t, ou)
	for p in predateurs:
		var r = p["bete"]
		if r != null and is_instance_valid(r) and r.depece:
			r.queue_free()
			p["bete"] = null
		if p["bete"] == null:
			p["attente"] += delta
			if p["attente"] > delai_rodecroc and p["maison"].distance_to(joueur.global_position) > 40.0:
				p["attente"] = 0.0
				_naitre_rodecroc(p)


# --- Le terrain vu par les creatures -------------------------------------

func sol(p: Vector3) -> float:
	return terrain.hauteur(p.x, p.z)


func terre(p: Vector3) -> bool:
	# Terre ferme : au-dessus de l'eau (y = -1) avec un peu de marge, pas
	# au village (pilotis, pontons) ni sur les reperes de saut (reperes.gd).
	var village := Vector2(p.x, p.z).distance_to(Vector2(40, -50)) < 22.0
	var reperes := p.x > -88.0 and p.x < 28.0 and p.z > -11.0 and p.z < 4.0
	return sol(p) > -0.4 and not village and not reperes


func point_libre(autour: Vector3, rayon: float) -> Vector3:
	# Un point de terre ferme au hasard dans le disque ; a defaut, le
	# point le plus proche du centre de l'ile dans cette direction.
	for essai in 20:
		var a := hasard.randf() * TAU
		var r := sqrt(hasard.randf()) * rayon
		var p := autour + Vector3(cos(a) * r, 0.0, sin(a) * r)
		if terre(p):
			p.y = sol(p)
			return p
	var p := autour
	for essai in 30:
		if terre(p):
			break
		p = p.lerp(Vector3(0, 0, 40), 0.15)   # vers les collines, toujours a terre
	p.y = sol(p)
	return p
