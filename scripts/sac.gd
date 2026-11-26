extends Node
class_name Sac
# L'inventaire du joueur : 24 cases, les objets identiques (meme nom, meme
# qualite) s'empilent.
# L'interface (interface.gd) l'affiche ; combat.gd et les creatures le
# remplissent. "change" previent l'interface a chaque modification, comme
# un evenement JS qu'une page ecoute pour se redessiner.

signal change

const CASES := 24
# Qualite (comme les matieres de Ryzom) : celle des veines pour le forage
# (forage.gd), la moyenne des matieres pour un objet fabrique, plafonnee
# par la competence (competences.gd). Butin des creatures, fleurs et
# objets de depart : QUALITE_ORDINAIRE.
const QUALITE_ORDINAIRE := 20

# Ce que le jeu sait de chaque objet. "genre" : arme, outil, matiere ou
# consommable ; "couleur" et "sigle" font son icone ; "effet" pour les
# consommables (jauge, points). Objets fabriques (artisanat) : "force"
# multiplie les degats et les soins, "calme" la chauffe des veines,
# "teinte" recolore des materiaux du modele tenu (nom -> couleur).
const OBJETS := {
	"Épée de bois-fer": {"genre": "arme", "arme": "epee", "couleur": Color(0.7, 0.74, 0.8), "sigle": "Ép",
			"texte": "Épée à une main.\nAction 1 : Frappe (12 à 18 de dégâts)."},
	"Bâton de sève": {"genre": "arme", "arme": "baton", "couleur": Color(0.35, 0.9, 0.55), "sigle": "Bâ",
			"texte": "Concentre la sève.\nAction 2 : Trait de sève, action 3 : Soin."},
	"Épée d'ambre": {"genre": "arme", "arme": "epee", "couleur": Color(1.0, 0.68, 0.25), "sigle": "ÉA",
			"force": 1.35, "teinte": {"metal": Color(1.0, 0.66, 0.28)},
			"texte": "Lame d'ambre durci sur une âme de corne.\nFrappe : +35 % de dégâts."},
	"Bâton de cristal": {"genre": "arme", "arme": "baton", "couleur": Color(0.55, 0.8, 1.0), "sigle": "BC",
			"force": 1.35, "teinte": {"cristal": Color(0.5, 0.78, 1.0)},
			"texte": "Le cristal de colline concentre mieux la sève.\nTrait de sève et Soin : +35 %."},
	"Pic de nacre": {"genre": "outil", "arme": "pic", "couleur": Color(0.95, 0.88, 0.95), "sigle": "PN",
			"calme": 0.65, "teinte": {"bronze": Color(0.93, 0.9, 0.96)},
			"texte": "Tête gainée de nacre : le sol l'accepte mieux.\nLes veines chauffent un tiers moins vite."},
	"Épée-croc": {"genre": "arme", "arme": "epee", "couleur": Color(0.92, 0.9, 0.8), "sigle": "ÉC",
			"force": 1.7, "teinte": {"metal": Color(0.93, 0.9, 0.8), "bronze": Color(0.55, 0.16, 0.1)},
			"texte": "Lame taillée dans des crocs de rôdecroc.\nFrappe : +70 % de dégâts."},
	"Armure de rôdecroc": {"genre": "armure", "couleur": Color(0.4, 0.43, 0.47), "sigle": "Ar",
			"protection": 0.35,
			"texte": "Peau de rôdecroc doublée de cuir.\nMorsures : -35 % de dégâts.\nClic : la porter ou l'ôter."},
	"Pic de foreur": {"genre": "outil", "arme": "pic", "couleur": Color(0.78, 0.56, 0.3), "sigle": "Pi",
			"texte": "Pic à tête de bronze, une pierre de sève sertie.\nAction 4 : Prospecter ; E près d'une veine : extraire ;\naction 5 : Apaiser la veine."},
	"Cuir de tarlin": {"genre": "matiere", "couleur": Color(0.55, 0.4, 0.25), "sigle": "Cu",
			"texte": "Cuir épais et souple.\nServira à l'artisanat."},
	"Viande de tarlin": {"genre": "consommable", "couleur": Color(0.75, 0.3, 0.3), "sigle": "Vi",
			"texte": "Manger : +25 vie.", "effet": ["vie", 25.0]},
	"Corne de tarlin": {"genre": "matiere", "couleur": Color(0.88, 0.82, 0.66), "sigle": "Co",
			"texte": "Corne recourbée, dure comme la pierre.\nServira à l'artisanat."},
	"Pétales de sève": {"genre": "consommable", "couleur": Color(0.45, 1.0, 0.65), "sigle": "Pé",
			"texte": "Mâcher : +30 sève.", "effet": ["seve", 30.0]},
	# Consommables fabriques
	"Pansement d'ocre": {"genre": "consommable", "couleur": Color(0.85, 0.5, 0.35), "sigle": "Pa",
			"texte": "Cuir enduit d'ocre.\nAppliquer : +40 vie.", "effet": ["vie", 40.0]},
	"Élixir de sève": {"genre": "consommable", "couleur": Color(0.3, 0.95, 0.75), "sigle": "Él",
			"texte": "Pétales macérés dans une coque de nacre.\nBoire : +60 sève.", "effet": ["seve", 60.0]},
	"Infusion de clarté": {"genre": "consommable", "couleur": Color(0.4, 0.6, 1.0), "sigle": "In",
			"texte": "Pétales et ambre infusés.\nBoire : +50 concentration.", "effet": ["concentration", 50.0]},
	# Butin du rodecroc (rodecroc.gd)
	"Croc de rôdecroc": {"genre": "matiere", "couleur": Color(0.95, 0.93, 0.85), "sigle": "Cc",
			"texte": "Croc long comme la main, plus dur que la corne.\nServira à l'artisanat."},
	"Peau de rôdecroc": {"genre": "matiere", "couleur": Color(0.36, 0.39, 0.43), "sigle": "PR",
			"texte": "Peau ardoise rayée de sombre, très résistante.\nServira à l'artisanat."},
	# Matieres du forage (forage.gd)
	"Ambre de racine": {"genre": "matiere", "couleur": Color(1.0, 0.62, 0.18), "sigle": "Am",
			"texte": "Résine durcie au pied des arbres parasols.\nServira à l'artisanat."},
	"Sève figée": {"genre": "matiere", "couleur": Color(0.55, 1.0, 0.35), "sigle": "Sf",
			"texte": "Sève très ancienne, devenue pierre. Rare.\nServira à l'artisanat."},
	"Ocre des collines": {"genre": "matiere", "couleur": Color(0.88, 0.4, 0.2), "sigle": "Oc",
			"texte": "Terre rouge et grasse des collines.\nServira à l'artisanat."},
	"Cristal de colline": {"genre": "matiere", "couleur": Color(0.55, 0.8, 1.0), "sigle": "Cr",
			"texte": "Cristal clair qui pousse sous les collines. Rare.\nServira à l'artisanat."},
	"Nacre de grève": {"genre": "matiere", "couleur": Color(0.95, 0.86, 0.95), "sigle": "Na",
			"texte": "Nacre de coquillages enfouis sous le sable.\nServira à l'artisanat."},
}

# Les plans d'artisanat (touche K) : l'objet, les matieres qu'il demande,
# combien on en obtient.
const PLANS := [
	{"nom": "Épée d'ambre", "nombre": 1,
			"matieres": [["Ambre de racine", 3], ["Corne de tarlin", 2], ["Cuir de tarlin", 1]]},
	{"nom": "Bâton de cristal", "nombre": 1,
			"matieres": [["Cristal de colline", 2], ["Sève figée", 2], ["Cuir de tarlin", 1]]},
	{"nom": "Pic de nacre", "nombre": 1,
			"matieres": [["Nacre de grève", 3], ["Ocre des collines", 2], ["Corne de tarlin", 1]]},
	{"nom": "Épée-croc", "nombre": 1,
			"matieres": [["Croc de rôdecroc", 2], ["Corne de tarlin", 2], ["Ambre de racine", 1]]},
	{"nom": "Armure de rôdecroc", "nombre": 1,
			"matieres": [["Peau de rôdecroc", 2], ["Cuir de tarlin", 2], ["Croc de rôdecroc", 1]]},
	{"nom": "Pansement d'ocre", "nombre": 2,
			"matieres": [["Ocre des collines", 1], ["Cuir de tarlin", 1]]},
	{"nom": "Élixir de sève", "nombre": 1,
			"matieres": [["Pétales de sève", 3], ["Nacre de grève", 1]]},
	{"nom": "Infusion de clarté", "nombre": 1,
			"matieres": [["Pétales de sève", 2], ["Ambre de racine", 1]]},
]

# Ce que le marchand du village paie pour un objet, en coquilles (la
# monnaie des pilotis), a la qualite 25 ; la qualite fait varier le prix
# comme l'effet (voir facteur). Ce qui manque ici vaut 1 coquille.
const PRIX := {
	"Épée de bois-fer": 5, "Bâton de sève": 5, "Pic de foreur": 5,
	"Épée d'ambre": 35, "Bâton de cristal": 45, "Pic de nacre": 35, "Épée-croc": 60,
	"Armure de rôdecroc": 70,
	"Cuir de tarlin": 3, "Viande de tarlin": 2, "Corne de tarlin": 4, "Pétales de sève": 2,
	"Pansement d'ocre": 6, "Élixir de sève": 8, "Infusion de clarté": 8,
	"Croc de rôdecroc": 12, "Peau de rôdecroc": 10,
	"Ambre de racine": 5, "Sève figée": 15, "Ocre des collines": 4, "Cristal de colline": 15,
	"Nacre de grève": 5,
}

var cases: Array = []           # une entree par case : {nom, nombre, qualite} ou null
var en_main := ""               # nom de l'arme tenue ("" = mains nues)
var en_main_qualite := QUALITE_ORDINAIRE
var porte := ""                 # nom de l'armure portee ("" = aucune)
var porte_qualite := QUALITE_ORDINAIRE
var coquilles := 0              # la monnaie (habitants.gd)


func _ready() -> void:
	cases.resize(CASES)
	ajouter("Épée de bois-fer", 1, 10)
	ajouter("Bâton de sève", 1, 10)
	ajouter("Pic de foreur", 1, 10)
	tenir("Épée de bois-fer", 10)


func ajouter(nom: String, nombre: int, qualite := QUALITE_ORDINAIRE) -> bool:
	# Empile sur une case du meme objet et de meme qualite, sinon prend une
	# case vide.
	for c in cases:
		if c != null and c["nom"] == nom and c["qualite"] == qualite and not OBJETS[nom].has("arme"):
			c["nombre"] += nombre
			change.emit()
			return true
	for i in CASES:
		if cases[i] == null:
			cases[i] = {"nom": nom, "nombre": nombre, "qualite": qualite}
			change.emit()
			return true
	return false                  # sac plein


func retirer(i: int, nombre := 1) -> void:
	if cases[i] == null:
		return
	cases[i]["nombre"] -= nombre
	if cases[i]["nombre"] <= 0:
		if cases[i]["nom"] == en_main and cases[i]["qualite"] == en_main_qualite and _tenus(i) == 1:
			en_main = ""
		if cases[i]["nom"] == porte and cases[i]["qualite"] == porte_qualite and _tenus(i) == 1:
			porte = ""
		cases[i] = null
	change.emit()


func possede(nom: String) -> bool:
	for c in cases:
		if c != null and c["nom"] == nom:
			return true
	return false


func arme() -> String:
	# "epee", "baton", "pic" ou "" : ce que tient la main.
	return OBJETS[en_main]["arme"] if en_main != "" else ""


func tenir(nom: String, qualite := QUALITE_ORDINAIRE) -> void:
	en_main = nom
	en_main_qualite = qualite
	change.emit()


func _tenus(i: int) -> int:
	# Combien de cases portent le meme objet que la case i (meme qualite).
	var n := 0
	for c in cases:
		if c != null and c["nom"] == cases[i]["nom"] and c["qualite"] == cases[i]["qualite"]:
			n += 1
	return n


# La qualite pese sur l'effet : 25 = l'effet ecrit dans OBJETS, 15 = 80 %,
# 50 = 150 %, au plus 300 %.
static func facteur(qualite: int) -> float:
	return minf(3.0, 0.5 + qualite / 50.0)


static func force_de(nom: String, qualite: int) -> float:
	return 1.0 + (OBJETS[nom].get("force", 1.0) - 1.0) * facteur(qualite)


static func calme_de(nom: String, qualite: int) -> float:
	return maxf(0.3, 1.0 - (1.0 - OBJETS[nom].get("calme", 1.0)) * facteur(qualite))


static func effet_de(nom: String, qualite: int) -> float:
	# Points rendus par un consommable.
	return roundf(OBJETS[nom]["effet"][1] * (0.75 + qualite / 100.0))


# Ce que vaut l'objet tenu (1.0 pour un objet ordinaire, voir OBJETS).
func force() -> float:
	return force_de(en_main, en_main_qualite) if en_main != "" else 1.0


func calme() -> float:
	return calme_de(en_main, en_main_qualite) if en_main != "" else 1.0


func teintes() -> Dictionary:
	return OBJETS[en_main].get("teinte", {}) if en_main != "" else {}


static func protection_de(nom: String, qualite: int) -> float:
	# Part des degats arretee par une armure, selon sa qualite (au plus 70 %).
	return minf(0.7, OBJETS[nom].get("protection", 0.0) * facteur(qualite))


func protection() -> float:
	return protection_de(porte, porte_qualite) if porte != "" else 0.0


func porter(nom: String, qualite := QUALITE_ORDINAIRE) -> void:
	porte = nom
	porte_qualite = qualite
	change.emit()


# --- Artisanat -----------------------------------------------------------

func compte(nom: String) -> int:
	var n := 0
	for c in cases:
		if c != null and c["nom"] == nom:
			n += c["nombre"]
	return n


func peut_fabriquer(plan: Dictionary) -> bool:
	for m: Array in plan["matieres"]:
		if compte(m[0]) < m[1]:
			return false
	return true


func qualite_prevue(plan: Dictionary, plafond: int) -> int:
	# La qualite de l'objet si on le fabrique maintenant : la moyenne des
	# matieres prises (les meilleures d'abord), plafonnee. -1 s'il en manque.
	if not peut_fabriquer(plan):
		return -1
	var somme := 0
	var nombre := 0
	for m: Array in plan["matieres"]:
		for p: Array in _meilleures(m[0], m[1]):
			somme += p[1] * cases[p[0]]["qualite"]
			nombre += p[1]
	return mini(roundi(float(somme) / nombre), plafond)


func fabriquer(plan: Dictionary, plafond := 999) -> int:
	# Prend les matieres (les meilleures d'abord), range l'objet, rend sa
	# qualite. Sac plein : on rend les matieres et -1.
	var qualite := qualite_prevue(plan, plafond)
	if qualite < 0:
		return -1
	var prises: Array = []        # [nom, nombre, qualite] pour les rendre
	for m: Array in plan["matieres"]:
		for p: Array in _meilleures(m[0], m[1]):
			prises.append([m[0], p[1], cases[p[0]]["qualite"]])
			retirer(p[0], p[1])
	if ajouter(plan["nom"], plan["nombre"], qualite):
		return qualite
	for p: Array in prises:
		ajouter(p[0], p[1], p[2])
	return -1


func _meilleures(nom: String, nombre: int) -> Array:
	# [case, combien en prendre] : les cases de cet objet, de la meilleure
	# qualite a la moins bonne, jusqu'a en avoir assez.
	var ici: Array[int] = []
	for i in CASES:
		if cases[i] != null and cases[i]["nom"] == nom:
			ici.append(i)
	ici.sort_custom(func(a: int, b: int) -> bool: return cases[a]["qualite"] > cases[b]["qualite"])
	var out: Array = []
	for i in ici:
		if nombre <= 0:
			break
		var pris: int = mini(nombre, cases[i]["nombre"])
		out.append([i, pris])
		nombre -= pris
	return out


# --- Commerce et missions (habitants.gd) ---------------------------------

static func prix_de(nom: String, qualite: int) -> int:
	return maxi(1, roundi(PRIX.get(nom, 1) * facteur(qualite)))


func payer(somme: int) -> bool:
	if coquilles < somme:
		return false
	coquilles -= somme
	change.emit()
	return true


func gagner(somme: int) -> void:
	coquilles += somme
	change.emit()


func prendre(nom: String, nombre: int) -> bool:
	# Retire "nombre" de cet objet, les moins bonnes qualites d'abord (on
	# garde le meilleur pour soi). false, sans rien retirer, s'il en manque.
	if compte(nom) < nombre:
		return false
	var ici: Array[int] = []
	for i in CASES:
		if cases[i] != null and cases[i]["nom"] == nom:
			ici.append(i)
	ici.sort_custom(func(a: int, b: int) -> bool: return cases[a]["qualite"] < cases[b]["qualite"])
	for i in ici:
		if nombre <= 0:
			break
		var pris: int = mini(nombre, cases[i]["nombre"])
		nombre -= pris
		retirer(i, pris)
	return true
