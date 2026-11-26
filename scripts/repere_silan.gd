extends Node
# Un seul fichier local : exploration et progression des systemes du prototype.
const FICHIER := "user://repere-silan.json"
const SECURITE := preload("res://scripts/securite_faune_silan.gd")
var monde: Node3D
var chemin := FICHIER
var actif := true
var erreur := ""
var _operation := false


func _ready() -> void:
	# Les tests et diagnostics n'accedent jamais au vrai repere utilisateur.
	actif = get_tree().get_script() == null and DisplayServer.get_name() != "headless" and "--verifier-demarrage-export" not in OS.get_cmdline_user_args()
	if Engine.has_meta("repere_silan"):
		chemin = Engine.get_meta("repere_silan")
		actif = true


func _refuser(message: String) -> bool:
	erreur = message
	monde.joueur.message.emit(message)
	return false


func _disponible() -> bool:
	if not actif:
		return _refuser("Repère désactivé pendant ce contrôle")
	var joueur = monde.joueur
	if not joueur.camera.current or not joueur.is_physics_processing() or not joueur.is_on_floor() or joueur.nage or joueur.monte:
		return _refuser("Repère : reviens à pied sur un sol sec")
	if joueur.combat.occupe() or joueur.combat.en_forage():
		return _refuser("Repère : termine l'action en cours")
	return true


func _point_sur(p: Vector3) -> Vector3:
	var terrain := monde.get_node("Terrain")
	var h: float = terrain.hauteur(p.x, p.z)
	if not is_finite(h) or absf(p.y-h) > 0.45:
		erreur = "Repère : emplacement hors du sol natif"
		return Vector3.INF
	var destination := Vector3(p.x, h+0.08, p.z)
	var eaux: Array[Dictionary] = []
	for eau in monde.eaux:
		eaux.append({"inverse": eau.global_transform.affine_inverse(), "polygone": eau.polygone})
	if SECURITE.dans_eau(destination, eaux):
		erreur = "Repère : emplacement dans l'eau"
		return Vector3.INF
	var joueur = monde.joueur
	var collision := joueur.get_node("Collision") as CollisionShape3D
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = collision.shape
	var transform: Transform3D = joueur.global_transform
	transform.origin = destination
	requete.transform = transform*collision.transform
	requete.collision_mask = 1 | 2 | 8
	var exclus: Array[RID] = [joueur.get_rid()]
	for corps: StaticBody3D in terrain.find_children("*", "StaticBody3D", true, false):
		if corps.collision_layer & 4:
			exclus.append(corps.get_rid())
	requete.exclude = exclus
	if not monde.get_world_3d().direct_space_state.intersect_shape(requete, 1).is_empty():
		erreur = "Repère : emplacement occupé par un obstacle"
		return Vector3.INF
	return destination


func enregistrer() -> bool:
	erreur = ""
	if not _disponible():
		return false
	var joueur = monde.joueur
	var p := _point_sur(joueur.global_position)
	if not p.is_finite():
		return _refuser(erreur)
	var document := {"version": 2, "carte": "silan", "position": [p.x, p.y, p.z],
		"cap": joueur.rotation.y, "orbite": joueur.pivot.rotation.y,
		"inclinaison": joueur.bras.rotation.x, "distance": joueur.bras.spring_length,
		"progression": progression()}
	if not _valide(document):
		return _refuser("Progression incohérente, sauvegarde précédente conservée")
	var fichier := FileAccess.open(chemin+".tmp", FileAccess.WRITE)
	if fichier == null:
		return _refuser("Impossible d'enregistrer le repère")
	fichier.store_string(JSON.stringify(document, "\t"))
	fichier.flush()
	var code := fichier.get_error()
	fichier.close()
	if code != OK or DirAccess.rename_absolute(chemin+".tmp", chemin) != OK:
		DirAccess.remove_absolute(chemin+".tmp")
		return _refuser("Impossible de remplacer le repère")
	monde.joueur.message.emit("Exploration, inventaire et compétences enregistrés · Maj + F5 pour reprendre")
	return true


func progression() -> Dictionary:
	var sac: Sac = monde.joueur.sac
	var comp: Competences = monde.joueur.competences
	return {"systeme": "prototype_silan_1", "sac": {"cases": sac.cases.duplicate(true),
		"en_main": sac.en_main, "en_main_qualite": sac.en_main_qualite,
		"porte": sac.porte, "porte_qualite": sac.porte_qualite, "coquilles": sac.coquilles},
		"competences": {"niveaux": comp.niveaux.duplicate(), "xp": comp.xp.duplicate()}}


func _entier(valeur: Variant, minimum: int, maximum: int) -> bool:
	return _nombre(valeur, maximum) and float(valeur) >= minimum and float(valeur) == floorf(float(valeur))


func _progression_valide(p: Variant) -> bool:
	if not p is Dictionary or p.get("systeme") != "prototype_silan_1":
		return false
	var sac = p.get("sac")
	if not sac is Dictionary or not sac.get("cases") is Array or sac.cases.size() != Sac.CASES:
		return false
	if not _entier(sac.get("coquilles"), 0, 2000000000):
		return false
	for objet in sac.cases:
		if objet == null:
			continue
		if not objet is Dictionary or not objet.get("nom") is String or not Sac.OBJETS.has(objet.nom):
			return false
		if not _entier(objet.get("nombre"), 1, 2000000000) or not _entier(objet.get("qualite"), 1, 1000000):
			return false
	for slot: String in ["en_main", "porte"]:
		var nom = sac.get(slot)
		var qualite = sac.get(slot+"_qualite")
		if not nom is String or not _entier(qualite, 1, 1000000):
			return false
		if nom.is_empty():
			continue
		if not Sac.OBJETS.has(nom):
			return false
		if slot == "en_main" and not Sac.OBJETS[nom].has("arme"):
			return false
		if slot == "porte" and Sac.OBJETS[nom].genre != "armure":
			return false
		var possede := false
		for objet in sac.cases:
			if objet != null and objet.nom == nom and objet.qualite == qualite:
				possede = true
		if not possede:
			return false
	var comp = p.get("competences")
	if not comp is Dictionary or not comp.get("niveaux") is Dictionary or not comp.get("xp") is Dictionary:
		return false
	for branche: String in Competences.BRANCHES:
		var niveau = comp.niveaux.get(branche)
		var xp = comp.xp.get(branche)
		if not _entier(niveau, 1, Competences.NIVEAU_MAX) or not _nombre(xp, 1000000.0) or xp < 0:
			return false
		if (niveau == Competences.NIVEAU_MAX and xp != 0) or xp >= monde.joueur.competences.seuil(int(niveau)):
			return false
	return true


func _appliquer_progression(p: Dictionary) -> void:
	var sac: Sac = monde.joueur.sac
	var cases: Array = []
	for objet in p.sac.cases:
		cases.append(null if objet == null else {"nom": objet.nom, "nombre": int(objet.nombre), "qualite": int(objet.qualite)})
	sac.cases = cases
	sac.en_main = p.sac.en_main
	sac.en_main_qualite = int(p.sac.en_main_qualite)
	sac.porte = p.sac.porte
	sac.porte_qualite = int(p.sac.porte_qualite)
	sac.coquilles = int(p.sac.coquilles)
	var comp: Competences = monde.joueur.competences
	for branche: String in Competences.BRANCHES:
		comp.niveaux[branche] = int(p.competences.niveaux[branche])
		comp.xp[branche] = float(p.competences.xp[branche])
	comp.change.emit()
	sac.change.emit()


func _nombre(valeur: Variant, limite: float) -> bool:
	return (valeur is float or valeur is int) and is_finite(float(valeur)) and absf(float(valeur)) <= limite


func _valide(document: Variant) -> bool:
	# JSON relit les entiers en float ; Array.has ne les compare pas comme ==.
	if not document is Dictionary or (document.get("version") != 1 and document.get("version") != 2) or document.get("carte") != "silan":
		return false
	if document.version == 2 and not _progression_valide(document.get("progression")):
		return false
	var p = document.get("position")
	if not p is Array or p.size() != 3:
		return false
	for nombre in p:
		if not _nombre(nombre, 100000.0):
			return false
	for cle in ["cap", "orbite", "inclinaison"]:
		if not _nombre(document.get(cle), 100000.0):
			return false
	return _nombre(document.get("distance"), 100.0) and document.distance > 0


func reprendre() -> bool:
	erreur = ""
	if not _disponible():
		return false
	if not FileAccess.file_exists(chemin):
		return _refuser("Aucun repère enregistré · F5 pour en créer un")
	var fichier := FileAccess.open(chemin, FileAccess.READ)
	if fichier == null:
		return _refuser("Impossible de lire le repère")
	if fichier.get_length() > 32768:
		fichier.close()
		return _refuser("Repère invalide, fichier conservé")
	var contenu := fichier.get_as_text()
	fichier.close()
	var lecteur := JSON.new()
	if lecteur.parse(contenu) != OK or not _valide(lecteur.data):
		return _refuser("Repère invalide, fichier conservé")
	var document: Dictionary = lecteur.data
	var p: Array = document.position
	var destination := _point_sur(Vector3(p[0], p[1], p[2]))
	if not destination.is_finite():
		return _refuser(erreur)
	# Ne changer le joueur qu'apres validation de tout le document et du lieu.
	var joueur = monde.joueur
	if document.version == 2:
		_appliquer_progression(document.progression)
	joueur.global_position = destination
	joueur.rotation.y = wrapf(document.cap, -PI, PI)
	joueur.cap_avant = joueur.rotation.y
	joueur.pivot.rotation.y = wrapf(document.orbite, -PI, PI)
	joueur.bras.rotation.x = clampf(document.inclinaison, deg_to_rad(-75), deg_to_rad(25))
	joueur.bras.spring_length = clampf(document.distance, joueur.distance_min, joueur.distance_max)
	joueur.velocity = Vector3.ZERO
	joueur.reset_physics_interpolation()
	if is_instance_valid(monde.ciblage):
		monde.ciblage.selectionner(null)
	joueur.message.emit("Exploration, inventaire et compétences repris" if document.version == 2 else "Ancien repère repris : emplacement et caméra uniquement")
	return true


func _commande(retour: bool) -> void:
	if _operation:
		return
	_operation = true
	await get_tree().physics_frame
	await get_tree().process_frame
	if retour:
		reprendre()
	else:
		enregistrer()
	_operation = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F5:
		_commande(event.shift_pressed)
		get_viewport().set_input_as_handled()
