extends Node
class_name Sauvegarde
# La partie continue d'une seance a l'autre, comme un personnage de Ryzom
# qu'on retrouve ou on l'a laisse : sac, coquilles, competences, gestes de
# la barre, mission en cours, jour et heure de l'ile, et l'endroit ou l'on
# se tenait.
#
# Un fichier JSON (comme un localStorage de navigateur, mais sur le disque) :
# user://partie.json, soit avec le Godot Flatpak
# ~/.var/app/org.godotengine.Godot/data/godot/app_userdata/<nom du projet>/.
# Ecrit toutes les 30 s et a la fermeture de la fenetre ; lu au demarrage.
#
# Les essais (un script lance avec -s) ne doivent jamais toucher a la vraie
# partie : sans Engine.set_meta("sauvegarde", "user://autre.json"), la
# sauvegarde est coupee quand la boucle principale porte un script.

const FICHIER := "user://partie.json"
const VERSION := 1
const PERIODE := 30.0          # secondes entre deux sauvegardes

@export var joueur: CharacterBody3D
@export var habitants: Habitants
@export var ciel: Node
@export var saisons: Node

var chemin := FICHIER
var actif := true
var attente := PERIODE
var releve := 0.0
# Le dernier endroit sur lequel on pourra reapparaitre : sur ses pieds, au
# sec et pas sur le dragon (pas en plein vol ni au fond du lagon).
var position_sure := Vector3.ZERO
var cap := 0.0


func _ready() -> void:
	if Engine.has_meta("sauvegarde"):
		chemin = Engine.get_meta("sauvegarde")
	elif get_tree().get_script() != null:
		actif = false
	position_sure = joueur.global_position
	cap = joueur.rotation.y
	if actif:
		charger()


func _process(delta: float) -> void:
	if not actif:
		return
	releve -= delta
	if releve <= 0.0:
		releve = 0.5
		if joueur.is_on_floor() and not joueur.nage and not joueur.monte:
			position_sure = joueur.global_position
			cap = joueur.rotation.y
	attente -= delta
	if attente <= 0.0:
		attente = PERIODE
		sauver()


func _notification(what: int) -> void:
	# Fenetre fermee (la croix) : on sauve avant de quitter.
	if what == NOTIFICATION_WM_CLOSE_REQUEST and actif:
		sauver()


func _exit_tree() -> void:
	# Filet de securite (quit(), fin d'un essai) : les autres noeuds du monde
	# sont encore la, Sauvegarde etant le dernier enfant (il part le premier).
	if actif:
		sauver()


# --- Ecriture -------------------------------------------------------------

func donnees() -> Dictionary:
	var sac: Sac = joueur.sac
	var comp: Competences = joueur.competences
	return {
		"version": VERSION,
		"joueur": {"position": [position_sure.x, position_sure.y, position_sure.z], "cap": cap},
		"sac": {"cases": sac.cases, "en_main": sac.en_main, "en_main_qualite": sac.en_main_qualite,
				"porte": sac.porte, "porte_qualite": sac.porte_qualite, "coquilles": sac.coquilles},
		"competences": {"niveaux": comp.niveaux, "xp": comp.xp},
		"gestes": joueur.combat.barre,
		"missions": {"numero": habitants.mission_n, "acceptee": habitants.acceptee,
				"accomplies": habitants.accomplies},
		"temps": {"jour": ciel.jour, "heure": ciel.heure},
	}


func sauver() -> bool:
	# Ecrit d'abord a cote, puis remplace : une coupure en pleine ecriture
	# laisse l'ancienne partie intacte.
	var provisoire := chemin + ".tmp"
	var f := FileAccess.open(provisoire, FileAccess.WRITE)
	if f == null:
		push_warning("Sauvegarde impossible : %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(donnees(), "\t"))
	f.close()
	return DirAccess.rename_absolute(provisoire, chemin) == OK


# --- Lecture --------------------------------------------------------------

func charger() -> bool:
	if not FileAccess.file_exists(chemin):
		return false
	# JSON.new().parse() plutot que JSON.parse_string() : un fichier abime
	# rend un code d'erreur au lieu d'une erreur rouge dans la console.
	var lecteur := JSON.new()
	var d = lecteur.data if lecteur.parse(FileAccess.get_file_as_string(chemin)) == OK else null
	if not d is Dictionary or int(d.get("version", 0)) != VERSION:
		# Illisible : mise de cote (pas effacee), et nouvelle partie.
		DirAccess.rename_absolute(chemin, chemin + ".illisible")
		joueur.message.emit("Sauvegarde illisible, mise de côté : nouvelle partie.")
		return false
	_charger_sac(d.get("sac", {}))
	_charger_competences(d.get("competences", {}))
	_charger_gestes(d.get("gestes", null))
	var m: Dictionary = d.get("missions", {})
	habitants.mission_n = int(m.get("numero", 0))
	habitants.acceptee = bool(m.get("acceptee", false))
	habitants.accomplies = int(m.get("accomplies", 0))
	habitants.change.emit()
	var t: Dictionary = d.get("temps", {})
	ciel.jour = int(t.get("jour", 0))
	ciel.heure = float(t.get("heure", ciel.heure))
	saisons._maj_saison(true)          # la saison du jour, sans transition
	var j: Dictionary = d.get("joueur", {})
	var p: Array = j.get("position", [])
	if p.size() == 3:
		position_sure = Vector3(p[0], p[1], p[2])
		cap = float(j.get("cap", 0.0))
		joueur.global_position = position_sure + Vector3.UP * 0.3
		joueur.rotation.y = cap
		joueur.velocity = Vector3.ZERO
	joueur.message.emit("Partie reprise : jour %d, %d coquilles." % [ciel.jour + 1, joueur.sac.coquilles])
	return true


func _charger_sac(s: Dictionary) -> void:
	# Un objet qui n'existe plus dans le jeu (renomme depuis) est ignore.
	var sac: Sac = joueur.sac
	var cases: Array = s.get("cases", [])
	for i in Sac.CASES:
		sac.cases[i] = null
		if i < cases.size() and cases[i] is Dictionary and Sac.OBJETS.has(cases[i].get("nom", "")):
			sac.cases[i] = {"nom": cases[i]["nom"], "nombre": int(cases[i].get("nombre", 1)),
					"qualite": int(cases[i].get("qualite", Sac.QUALITE_ORDINAIRE))}
	var main: String = s.get("en_main", "")
	sac.en_main = main if Sac.OBJETS.has(main) else ""
	sac.en_main_qualite = int(s.get("en_main_qualite", Sac.QUALITE_ORDINAIRE))
	var armure: String = s.get("porte", "")
	sac.porte = armure if Sac.OBJETS.has(armure) else ""
	sac.porte_qualite = int(s.get("porte_qualite", Sac.QUALITE_ORDINAIRE))
	sac.coquilles = int(s.get("coquilles", 0))
	sac.change.emit()


func _charger_competences(c: Dictionary) -> void:
	var comp: Competences = joueur.competences
	var niveaux: Dictionary = c.get("niveaux", {})
	var xp: Dictionary = c.get("xp", {})
	for b in Competences.BRANCHES:
		comp.niveaux[b] = clampi(int(niveaux.get(b, 1)), 1, Competences.NIVEAU_MAX)
		comp.xp[b] = float(xp.get(b, 0.0))
	comp.change.emit()


func _charger_gestes(liste) -> void:
	# Une partie d'avant l'atelier n'a pas de gestes : la barre de depart
	# reste. Une brique inconnue (renommee depuis) est retiree ; un geste
	# qui ne tient plus dans la capacite revient a sa racine seule.
	if not liste is Array:
		return
	var combat: Combat = joueur.combat
	for i in Gestes.CASES:
		var g = liste[i] if i < liste.size() else null
		if not g is Dictionary or not Gestes.RACINES.has(g.get("racine", "")):
			combat.barre[i] = null
			continue
		var briques: Array = []
		for b in g.get("briques", []):
			if b is String and Gestes.BRIQUES.has(b) and g["racine"] in Gestes.BRIQUES[b]["racines"]:
				briques.append(b)
		var geste := Gestes.nouveau(g["racine"], briques)
		geste["nom"] = Gestes.nom_propose(geste)
		var branche: String = Gestes.RACINES[g["racine"]]["branche"]
		if Gestes.valide(geste, joueur.competences.niveau(branche)) != "":
			geste = Gestes.nouveau(g["racine"])
		combat.barre[i] = geste
	combat.barre_changee.emit()
