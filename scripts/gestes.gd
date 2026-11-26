extends RefCounted
class_name Gestes
# Les gestes composes, dans l'esprit des actions "a la carte" de Ryzom : une
# action de la barre n'est pas figee, on l'assemble soi-meme dans l'atelier
# des gestes (touche G, interface.gd).
#
# Un geste = une RACINE (ce qu'il fait : frapper, lancer un trait, soigner,
# prospecter, apaiser) + jusqu'a 4 BRIQUES qui le modifient :
#   - les briques d'effet coutent des points (plus fort, plus vite, saigner,
#     ralentir, etourdir...) ;
#   - les briques de credit en rendent (geste plus lent, recharge plus
#     longue, plus de seve depensee, payer de sa vie...).
# Le total des points ne doit pas depasser la capacite du joueur dans la
# competence du geste : 2 au niveau 1, un de plus tous les 4 niveaux. Et
# chaque point d'effet rend le geste un peu plus couteux (+8 %).
# Les briques se debloquent avec le niveau de la competence.
#
# Ce fichier ne fait que des calculs (comme une feuille de style : il ne
# dessine rien et ne joue rien) ; combat.gd lance le geste avec les
# valeurs que rend calculer().

const MAX_BRIQUES := 4
const CASES := 8                   # cases de la barre d'actions (touches 1 a 8)
const RENCHERISSEMENT := 0.08      # cout en plus par point d'effet

# Les racines : arme ou outil, portee, recharge (s), duree du geste (s),
# jauge et cout, competence, animation.
const RACINES := {
	"frappe": {"nom": "Frappe", "arme": "epee", "portee": 3.2, "recharge": 1.1, "duree": 0.9,
			"jauge": "endurance", "cout": 6.0, "branche": "Combat", "anim": "frappe"},
	"trait": {"nom": "Trait de sève", "arme": "baton", "portee": 30.0, "recharge": 1.6, "duree": 1.0,
			"jauge": "seve", "cout": 15.0, "branche": "Magie", "anim": "sort"},
	"soin": {"nom": "Soin", "arme": "baton", "portee": 0.0, "recharge": 4.0, "duree": 1.0,
			"jauge": "seve", "cout": 25.0, "branche": "Magie", "anim": "sort"},
	"prospecter": {"nom": "Prospecter", "arme": "pic", "portee": 0.0, "recharge": 3.0, "duree": 1.1,
			"jauge": "concentration", "cout": 12.0, "branche": "Forage", "anim": "frappe"},
	"apaiser": {"nom": "Apaiser", "arme": "pic", "portee": 0.0, "recharge": 4.0, "duree": 0.8,
			"jauge": "seve", "cout": 12.0, "branche": "Forage", "anim": "agenouille"},
}
const TOUTES := ["frappe", "trait", "soin", "prospecter", "apaiser"]
const MAGIE_ET_COMBAT := ["frappe", "trait", "soin"]

# Les briques. "famille" : deux briques de la meme famille s'excluent
# (Force I et Force III, ou Geste vif et Geste lent).
const BRIQUES := {
	# --- effets (points > 0)
	"force1": {"nom": "Force I", "famille": "force", "points": 2, "niveau": 1,
			"racines": MAGIE_ET_COMBAT, "texte": "puissance ×1,25"},
	"force2": {"nom": "Force II", "famille": "force", "points": 4, "niveau": 10,
			"racines": MAGIE_ET_COMBAT, "texte": "puissance ×1,5"},
	"force3": {"nom": "Force III", "famille": "force", "points": 6, "niveau": 25,
			"racines": MAGIE_ET_COMBAT, "texte": "puissance ×1,8"},
	"vif": {"nom": "Geste vif", "famille": "vitesse", "points": 3, "niveau": 5,
			"racines": TOUTES, "texte": "geste et recharge ×0,6"},
	"entaille": {"nom": "Entaille", "famille": "entaille", "points": 3, "niveau": 5,
			"racines": ["frappe"], "texte": "saigne 5 s (4 dégâts/s)"},
	"fauche": {"nom": "Fauche", "famille": "zone", "points": 4, "niveau": 12,
			"racines": ["frappe"], "texte": "touche aussi les bêtes à 3 m (60 %)"},
	"assommer": {"nom": "Assommer", "famille": "assommer", "points": 4, "niveau": 18,
			"racines": ["frappe"], "texte": "étourdit 2,5 s"},
	"givre": {"nom": "Givre", "famille": "givre", "points": 3, "niveau": 5,
			"racines": ["trait"], "texte": "ralentit de moitié 6 s"},
	"allonge": {"nom": "Allonge", "famille": "portee", "points": 2, "niveau": 1,
			"racines": ["trait"], "texte": "portée 45 m"},
	"gerbe": {"nom": "Gerbe", "famille": "zone", "points": 4, "niveau": 12,
			"racines": ["trait"], "texte": "éclabousse les bêtes à 6 m (50 %)"},
	"repousse": {"nom": "Repousse", "famille": "repousse", "points": 3, "niveau": 5,
			"racines": ["soin"], "texte": "+4 vie/s pendant 8 s"},
	"souffle": {"nom": "Second souffle", "famille": "souffle", "points": 2, "niveau": 8,
			"racines": ["soin"], "texte": "+30 endurance"},
	"flair": {"nom": "Flair", "famille": "flair", "points": 3, "niveau": 5,
			"racines": ["prospecter"], "texte": "veine en plus : +25 %"},
	"profond": {"nom": "Apaisement profond", "famille": "profond", "points": 2, "niveau": 5,
			"racines": ["apaiser"], "texte": "tension -65 au lieu de -40"},
	# --- credits (points < 0)
	"lent": {"nom": "Geste lent", "famille": "vitesse", "points": -2, "niveau": 1,
			"racines": TOUTES, "texte": "geste +1 s"},
	"patience": {"nom": "Longue recharge", "famille": "patience", "points": -2, "niveau": 1,
			"racines": TOUTES, "texte": "recharge ×2"},
	"gourmand": {"nom": "Gourmand", "famille": "gourmand", "points": -2, "niveau": 1,
			"racines": TOUTES, "texte": "coût ×1,6"},
	"sang": {"nom": "Prix du sang", "famille": "sang", "points": -3, "niveau": 10,
			"racines": TOUTES, "texte": "coûte aussi 8 vie"},
	"courte": {"nom": "Courte portée", "famille": "portee", "points": -1, "niveau": 1,
			"racines": ["trait"], "texte": "portée 12 m"},
}
# Ordre d'affichage dans l'atelier : effets puis credits.
const ORDRE := ["force1", "force2", "force3", "vif", "entaille", "fauche", "assommer",
		"givre", "allonge", "gerbe", "repousse", "souffle", "flair", "profond",
		"lent", "patience", "gourmand", "sang", "courte"]


static func nouveau(racine: String, briques: Array = [], nom := "") -> Dictionary:
	return {"racine": racine, "briques": briques.duplicate(), "nom": nom if nom != "" else RACINES[racine]["nom"]}


static func barre_de_depart() -> Array:
	# Les 5 gestes simples d'avant l'atelier, puis 3 cases vides.
	var barre: Array = []
	for r: String in TOUTES:
		barre.append(nouveau(r))
	while barre.size() < CASES:
		barre.append(null)
	return barre


static func capacite(niveau: int) -> int:
	return 2 + int((niveau - 1) / 4.0)


static func points(geste: Dictionary) -> int:
	var total := 0
	for b: String in geste["briques"]:
		total += BRIQUES[b]["points"]
	return total


static func points_effet(geste: Dictionary) -> int:
	var total := 0
	for b: String in geste["briques"]:
		total += maxi(0, BRIQUES[b]["points"])
	return total


static func possible(geste: Dictionary, b: String, niveau: int) -> String:
	# Pourquoi la brique b ne peut pas s'ajouter au geste ("" : elle peut).
	var d: Dictionary = BRIQUES[b]
	if not geste["racine"] in d["racines"]:
		return "pas pour ce geste"
	if niveau < d["niveau"]:
		return "niveau %d" % d["niveau"]
	if b in geste["briques"]:
		return ""
	if geste["briques"].size() >= MAX_BRIQUES:
		return "%d briques au plus" % MAX_BRIQUES
	for autre: String in geste["briques"]:
		if BRIQUES[autre]["famille"] == d["famille"]:
			return "déjà : " + BRIQUES[autre]["nom"]
	return ""


static func valide(geste: Dictionary, niveau: int) -> String:
	# "" si le geste peut aller sur la barre, sinon la raison.
	if not RACINES.has(geste.get("racine", "")):
		return "geste inconnu"
	var familles := {}
	for b in geste["briques"]:
		if not BRIQUES.has(b) or not geste["racine"] in BRIQUES[b]["racines"]:
			return "brique inconnue"
		if niveau < BRIQUES[b]["niveau"]:
			return "%s : niveau %d" % [BRIQUES[b]["nom"], BRIQUES[b]["niveau"]]
		if familles.has(BRIQUES[b]["famille"]):
			return "deux briques du même genre"
		familles[BRIQUES[b]["famille"]] = true
	if geste["briques"].size() > MAX_BRIQUES:
		return "trop de briques"
	if points(geste) > capacite(niveau):
		return "trop de points (%d / %d)" % [points(geste), capacite(niveau)]
	return ""


static func calculer(geste: Dictionary, comp: Competences) -> Dictionary:
	# Ce que fait le geste, briques comprises, pour le joueur tel qu'il est.
	var r: Dictionary = RACINES[geste["racine"]]
	var s := {
		"racine": geste["racine"], "nom": geste["nom"], "branche": r["branche"],
		"arme": r["arme"], "anim": r["anim"], "jauge": r["jauge"],
		"portee": r["portee"], "recharge": r["recharge"], "duree": r["duree"],
		"cout": r["cout"] * comp.economie(r["branche"]) * (1.0 + RENCHERISSEMENT * points_effet(geste)),
		"vie": 0.0, "puissance": 1.0, "saigne": 0.0, "zone": 0.0, "zone_part": 0.0,
		"etourdit": 0.0, "ralentit": 0.0, "repousse": 0.0, "souffle": 0.0,
		"flair": 0.0, "apaise": 40.0,
	}
	for b: String in geste["briques"]:
		match b:
			"force1":
				s["puissance"] = 1.25
			"force2":
				s["puissance"] = 1.5
			"force3":
				s["puissance"] = 1.8
			"vif":
				s["duree"] *= 0.6
				s["recharge"] *= 0.6
			"lent":
				s["duree"] += 1.0
			"patience":
				s["recharge"] *= 2.0
			"gourmand":
				s["cout"] *= 1.6
			"sang":
				s["vie"] = 8.0
			"allonge":
				s["portee"] = 45.0
			"courte":
				s["portee"] = 12.0
			"entaille":
				s["saigne"] = 4.0
			"fauche":
				s["zone"] = 3.0
				s["zone_part"] = 0.6
			"gerbe":
				s["zone"] = 6.0
				s["zone_part"] = 0.5
			"assommer":
				s["etourdit"] = 2.5
			"givre":
				s["ralentit"] = 6.0
			"repousse":
				s["repousse"] = 4.0
			"souffle":
				s["souffle"] = 30.0
			"flair":
				s["flair"] = 0.25
			"profond":
				s["apaise"] = 65.0
	return s


static func resume(s: Dictionary) -> String:
	# Une ligne lisible : cout, geste, recharge, portee.
	const JAUGES := {"endurance": "endurance", "seve": "sève", "concentration": "concentration"}
	var t := "Coût %d %s" % [roundi(s["cout"]), JAUGES[s["jauge"]]]
	if s["vie"] > 0.0:
		t += " + %d vie" % roundi(s["vie"])
	t += "   ·   geste %.1f s   ·   recharge %.1f s" % [s["duree"], s["recharge"]]
	if s["portee"] > 0.0:
		t += "   ·   portée %d m" % roundi(s["portee"])
	return t.replace(".", ",")


static func nom_propose(geste: Dictionary) -> String:
	# Un nom par defaut : la racine et la premiere brique d'effet.
	var nom: String = RACINES[geste["racine"]]["nom"]
	for b: String in geste["briques"]:
		if BRIQUES[b]["points"] > 0:
			return "%s · %s" % [nom, BRIQUES[b]["nom"]]
	return nom
