extends Node
class_name Competences
# Les competences, dans l'esprit de Ryzom : on progresse en faisant. Quatre
# branches ; chaque action rapporte de l'experience a la sienne, et chaque
# niveau gagne rend la branche plus efficace. Comme un compteur de points
# dans une page web : gagner() ajoute, "change" previent l'affichage.
#
#   Combat    : Frappe. Degats +3 % par niveau, frappe moins essoufflante.
#   Magie     : Trait de seve et Soin. Puissance +3 % par niveau, moins de seve.
#   Forage    : Prospecter, extraire, apaiser. Les veines chauffent moins,
#               on en trouve parfois une de plus, et la qualite des morceaux
#               extraits peut monter plus haut (plafond 10 + 5 par niveau).
#   Artisanat : Fabriquer. Meme plafond de qualite pour les objets faits,
#               et moins de concentration par fabrication.

signal change
signal niveau_gagne(branche: String, niveau: int)

const BRANCHES := ["Combat", "Magie", "Forage", "Artisanat"]
const NIVEAU_MAX := 50
const COULEURS := {
	"Combat": Color(0.95, 0.45, 0.35), "Magie": Color(0.4, 0.95, 0.6),
	"Forage": Color(1.0, 0.7, 0.3), "Artisanat": Color(0.5, 0.75, 1.0),
}

var niveaux := {}              # branche -> niveau (1 a 50)
var xp := {}                   # branche -> points vers le niveau suivant


func _ready() -> void:
	for b in BRANCHES:
		niveaux[b] = 1
		xp[b] = 0.0


func seuil(n: int) -> float:
	# Points pour passer du niveau n au suivant : 45, 60, 75...
	return 30.0 + 15.0 * n


func gagner(branche: String, points: float) -> void:
	if points <= 0.0 or niveaux[branche] >= NIVEAU_MAX:
		return
	xp[branche] += points
	while niveaux[branche] < NIVEAU_MAX and xp[branche] >= seuil(niveaux[branche]):
		xp[branche] -= seuil(niveaux[branche])
		niveaux[branche] += 1
		niveau_gagne.emit(branche, niveaux[branche])
	if niveaux[branche] >= NIVEAU_MAX:
		xp[branche] = 0.0
	change.emit()


func niveau(branche: String) -> int:
	return niveaux[branche]


func bonus(branche: String) -> float:
	# Multiplicateur de puissance (degats, soins) : +3 % par niveau.
	return 1.0 + 0.03 * (niveaux[branche] - 1)


func economie(branche: String) -> float:
	# Multiplicateur de cout (jauges) : -1 % par niveau, jamais sous 60 %.
	return maxf(0.6, 1.0 - 0.01 * (niveaux[branche] - 1))


func calme_forage() -> float:
	# Les veines chauffent moins sous un foreur habile : -1,2 % par niveau.
	return maxf(0.55, 1.0 - 0.012 * (niveaux["Forage"] - 1))


func chance_veine() -> float:
	# Chance de trouver une veine de plus en prospectant.
	return minf(0.5, 0.02 * (niveaux["Forage"] - 1))


func qualite_max(branche: String) -> int:
	# Plafond de qualite de ce qu'on extrait (Forage) ou fabrique (Artisanat).
	return 10 + 5 * niveaux[branche]


func texte(branche: String) -> String:
	# Ce que le niveau actuel apporte, pour la fenetre des competences.
	match branche:
		"Combat":
			return "Frappe : dégâts ×%.2f, souffle ×%.2f." % [bonus(branche), economie(branche)]
		"Magie":
			return "Trait et Soin : ×%.2f, sève ×%.2f." % [bonus(branche), economie(branche)]
		"Forage":
			return "Qualité jusqu'à %d, chauffe ×%.2f, veine en plus %d %%." \
					% [qualite_max(branche), calme_forage(), roundi(chance_veine() * 100.0)]
		_:
			return "Qualité jusqu'à %d, concentration ×%.2f." % [qualite_max(branche), economie(branche)]
