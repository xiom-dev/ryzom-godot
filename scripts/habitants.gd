extends Node3D
class_name Habitants
# Les habitants du Village des Pilotis (creations originales) : un marchand
# et le chef du village, debout sur le plancher de leur hutte, a cote de la
# porte. E pres de l'un d'eux : lui parler (la fenetre de dialogue est
# faite par interface.gd, ce script ne fait que la logique).
#
# Le marchand rachete tout ce qu'on lui apporte et vend des remedes et des
# outils, contre des coquilles (la monnaie, rangee dans sac.gd). Le chef
# confie des missions, l'une apres l'autre : rapporter ce que l'ile donne
# (cuir, ambre, pansements, crocs de rodecroc), contre des coquilles et de
# l'experience dans la competence qui a servi.
#
# Les villageois reprennent le modele et les animations du joueur
# (personnage.gd), avec d'autres couleurs de vetements et de cheveux :
# comme une meme page HTML avec une autre feuille de style. Le tissu de
# chaque tenue est recolore par blender/habitants.py (T_Ranger_<nom>.png) ;
# les cheveux, gris, prennent simplement une teinte.

signal ouvre(k: int)          # le joueur parle au villageois k
signal ferme                  # fin de la conversation
signal change                 # une mission a avance

@export var village: Node3D
@export var joueur: CharacterBody3D

const MODELE := preload("res://modeles/personnage.gltf")
const PORTEE := 3.0           # pour lui parler
const PORTEE_FIN := 5.0       # au-dela, la conversation s'arrete
const PORTEE_REGARD := 9.0    # il tourne la tete vers le joueur qui approche

# "hutte" : rang dans village.angles_huttes ; "decale" : de combien de
# degres il se tient a cote de la porte (le ponton arrive en face).
const PNJ := [
	{"nom": "Ilnor", "metier": "marchand", "hutte": 2, "decale": 28.0, "taille": 0.97,
			"cheveux": Color(0.95, 0.5, 0.28), "epaulette": false,
			"salut": "Ce que l'île te donne, je te l'achète. Ce qu'il te manque, je te le vends. Tout se paie en coquilles."},
	{"nom": "Oran", "metier": "chef du village", "hutte": 1, "decale": -28.0, "taille": 1.04,
			"cheveux": Color(0.35, 0.3, 0.28), "epaulette": true,
			"salut": ""},
]

# Ce que vend le marchand (qualite ordinaire) et son prix en coquilles.
# Les outils de depart y sont : vendus par megarde, on peut les racheter.
const VENTE := [
	["Pansement d'ocre", 15], ["Élixir de sève", 20], ["Infusion de clarté", 20],
	["Viande de tarlin", 5], ["Pic de foreur", 20], ["Épée de bois-fer", 20], ["Bâton de sève", 20],
]

# Les missions du chef, dans l'ordre ; apres la derniere, la liste
# recommence (les besoins du village reviennent avec les saisons).
const MISSIONS := [
	{"titre": "Des cuirs pour les toits", "objet": "Cuir de tarlin", "nombre": 3,
			"coquilles": 30, "branche": "Combat", "xp": 20,
			"texte": "La pluie traverse nos toits de chaume. Tendus sous la paille, des cuirs de tarlin la tiendraient dehors. Les troupeaux paissent sur le plateau."},
	{"titre": "L'ambre des parasols", "objet": "Ambre de racine", "nombre": 4,
			"coquilles": 40, "branche": "Forage", "xp": 25,
			"texte": "Nos lampes s'éteignent faute d'ambre. Il dort sous les arbres parasols : prends ton pic, prospecte, et ramène-m'en."},
	{"titre": "Remèdes pour les pêcheurs", "objet": "Pansement d'ocre", "nombre": 2,
			"coquilles": 50, "branche": "Artisanat", "xp": 25,
			"texte": "Les pêcheurs s'écorchent sur les pilotis. Des pansements d'ocre les remettraient sur l'eau : l'ocre vient des collines, le cuir des tarlins. Fabrique-les (touche K)."},
	{"titre": "Le rôdeur des collines", "objet": "Croc de rôdecroc", "nombre": 2,
			"coquilles": 90, "branche": "Combat", "xp": 40,
			"texte": "Un rôdecroc a égorgé deux tarlins du troupeau. Rapporte-moi ses crocs : le village dormira mieux. Il garde sa tanière, ne t'en approche pas sans armure."},
]

var habitants: Array[Dictionary] = []   # par villageois : {racine, modele, cap, geste, accueil}
var parle_a := -1                       # villageois en conversation (-1 : personne)
var mission_n := 0                      # rang de la mission en cours (dans MISSIONS, en boucle)
var acceptee := false
var accomplies := 0


func _ready() -> void:
	if village == null:
		return
	for k in PNJ.size():
		_creer(k)


func _creer(k: int) -> void:
	var p: Dictionary = PNJ[k]
	var a := deg_to_rad(village.angles_huttes[p["hutte"]])
	var dir := Vector3(cos(a), 0.0, sin(a))              # du lagon vers la rive
	var plancher: float = village.get_script().get_script_constant_map()["PLANCHER"]
	var c: Vector3 = Vector3(village.centre_lagon.x, plancher, village.centre_lagon.y) + dir * village.rayon_huttes
	var cote := dir.rotated(Vector3.UP, deg_to_rad(p["decale"]))
	# La racine est a hauteur de hanches (comme Corps chez le joueur), et
	# regarde vers -Z ; le modele, lui, regarde vers +Z (d'ou le demi-tour).
	var racine := Node3D.new()
	racine.name = p["nom"]
	racine.position = c + cote * 3.0 + Vector3.UP * 0.9 * p["taille"]
	var cap := atan2(-cote.x, -cote.z)
	racine.rotation.y = cap
	racine.scale = Vector3.ONE * p["taille"]
	add_child(racine)

	var modele := Personnage.new()
	modele.rotation.y = PI
	var corps: Node3D = MODELE.instantiate()
	_habiller(corps, p)
	modele.add_child(corps)
	racine.add_child(modele)

	# Un obstacle pour le joueur (on ne traverse pas les gens).
	var obstacle := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	forme.shape = capsule
	obstacle.add_child(forme)
	racine.add_child(obstacle)

	# Son nom au-dessus de la tete, comme les PNJ de Ryzom. Il se tient
	# sous l'avancee du toit, qui cacherait le nom : on le dessine par-dessus
	# tout (no_depth_test), mais seulement a moins de 25 m.
	var etiquette := Label3D.new()
	etiquette.text = "%s\n%s" % [p["nom"], p["metier"]]
	etiquette.font_size = 40
	etiquette.outline_size = 10
	etiquette.pixel_size = 0.004
	etiquette.modulate = Color(0.95, 0.85, 0.5)
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.no_depth_test = true
	etiquette.position = Vector3.UP * 1.2
	etiquette.visibility_range_end = 25.0
	racine.add_child(etiquette)

	# "accueil" : ou se tient un visiteur, sur le ponton, a 2 m de lui.
	habitants.append({"racine": racine, "modele": modele, "cap": cap, "geste": 0.0,
			"accueil": c + dir * 4.5})


func _habiller(corps: Node3D, p: Dictionary) -> void:
	# Autres couleurs, sur des copies des materiaux (ceux du joueur ne
	# changent pas) : la tenue prend sa texture recoloree, les cheveux une
	# teinte (la couleur multiplie l'image, grise).
	var tenue := "res://modeles/personnage/T_Ranger_%s.png" % p["nom"]
	var texture: Texture2D = load(tenue) if ResourceLoader.exists(tenue) else null
	for m: MeshInstance3D in corps.find_children("*", "MeshInstance3D"):
		if not p["epaulette"] and "Pauldron" in m.name:
			m.visible = false
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i) as BaseMaterial3D
			if mat == null:
				continue
			var copie: BaseMaterial3D
			if mat.resource_name.begins_with("MI_Ranger") and texture != null:
				copie = mat.duplicate()
				copie.albedo_texture = texture
			elif mat.resource_name == "MI_Hair_2":
				copie = mat.duplicate()
				copie.albedo_color = mat.albedo_color * p["cheveux"]
			else:
				continue
			m.set_surface_override_material(i, copie)


func _process(delta: float) -> void:
	if habitants.is_empty():
		return
	for k in habitants.size():
		var h: Dictionary = habitants[k]
		var racine: Node3D = h["racine"]
		var vers := joueur.global_position - racine.global_position
		vers.y = 0.0
		# Il se tourne vers le joueur qui approche, puis reprend sa place.
		var cap: float = h["cap"]
		if vers.length() < PORTEE_REGARD:
			cap = atan2(-vers.x, -vers.z)
		racine.rotation.y = lerp_angle(racine.rotation.y, cap, minf(1.0, 4.0 * delta))
		var modele: Personnage = h["modele"]
		h["geste"] = maxf(0.0, h["geste"] - delta)
		var voulu := "repos"
		if h["geste"] > 0.0:
			voulu = "donne"
		elif parle_a == k:
			voulu = "parle"
		if modele.animation != null and modele.animation.current_animation != voulu:
			modele.animation.play(voulu, 0.3)
	# Le joueur s'eloigne : fin de la conversation.
	if parle_a >= 0 and _distance(parle_a) > PORTEE_FIN:
		fermer()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_E:
		if parle_a >= 0:
			fermer()
			get_viewport().set_input_as_handled()
			return
		var k := proche()
		if k >= 0:
			parler(k)
			get_viewport().set_input_as_handled()     # combat.gd ne le recoit pas


func _distance(k: int) -> float:
	var r: Node3D = habitants[k]["racine"]
	return Vector2(r.global_position.x, r.global_position.z).distance_to(
			Vector2(joueur.global_position.x, joueur.global_position.z))


func proche() -> int:
	# Le villageois a portee de voix, -1 s'il n'y en a pas (ou si le joueur
	# est occupe : en selle, a la nage, en pleine extraction).
	if joueur.monte or joueur.nage or joueur.combat.en_forage() or joueur.combat.occupe():
		return -1
	for k in habitants.size():
		if _distance(k) < PORTEE:
			return k
	return -1


func aide() -> String:
	# Pour l'aide en bas de l'ecran.
	if parle_a >= 0:
		return "E ou Échap : fin de la conversation"
	var k := proche()
	if k < 0:
		return ""
	return "E : parler à %s (%s)" % [PNJ[k]["nom"], PNJ[k]["metier"]]


func parler(k: int) -> void:
	parle_a = k
	ouvre.emit(k)


func fermer() -> void:
	if parle_a < 0:
		return
	parle_a = -1
	ferme.emit()


func _geste() -> void:
	# Le villageois tend la main (achat, vente, mission rendue).
	if parle_a >= 0:
		habitants[parle_a]["geste"] = 1.2


# --- Commerce ------------------------------------------------------------

func acheter(k: int) -> void:
	var nom: String = VENTE[k][0]
	var prix: int = VENTE[k][1]
	var sac: Sac = joueur.sac
	if sac.coquilles < prix:
		joueur.message.emit("Il te manque %d coquilles." % (prix - sac.coquilles))
		return
	if not sac.ajouter(nom, 1):
		joueur.message.emit("Sac plein !")
		return
	sac.payer(prix)
	joueur.message.emit("Tu achètes : %s   -%d coquilles" % [nom, prix])
	_geste()


func vendre(i: int) -> void:
	var sac: Sac = joueur.sac
	var c = sac.cases[i]
	if c == null:
		return
	var nom: String = c["nom"]
	var prix := Sac.prix_de(nom, c["qualite"])
	sac.retirer(i, 1)
	sac.gagner(prix)
	joueur.message.emit("Tu vends : %s   +%d coquilles" % [nom, prix])
	_geste()


# --- Missions ------------------------------------------------------------

func mission() -> Dictionary:
	return MISSIONS[mission_n % MISSIONS.size()]


func accepter() -> void:
	acceptee = true
	joueur.message.emit("Nouvelle mission : " + mission()["titre"])
	change.emit()


func rendre() -> bool:
	var m := mission()
	if not acceptee or not joueur.sac.prendre(m["objet"], m["nombre"]):
		return false
	joueur.sac.gagner(m["coquilles"])
	joueur.competences.gagner(m["branche"], m["xp"])
	joueur.message.emit("Mission accomplie : %s   +%d coquilles, +%d xp %s" % [
			m["titre"], m["coquilles"], m["xp"], m["branche"]])
	mission_n += 1
	accomplies += 1
	acceptee = false
	_geste()
	change.emit()
	return true


func suivi() -> String:
	# Pour l'ecran : la mission acceptee et ou on en est.
	if not acceptee:
		return ""
	var m := mission()
	var a := mini(joueur.sac.compte(m["objet"]), m["nombre"])
	return "Mission : %s\n%d / %d %s%s" % [m["titre"], a, m["nombre"], m["objet"],
			"\nÀ rendre à Oran, au village" if a >= m["nombre"] else ""]
