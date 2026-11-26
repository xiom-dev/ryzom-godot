extends Node
# Apparence native du joueur existant. Les actions non portees gardent
# leur modele et animations du prototype ; aucune statistique n'est changee.
const FICHE := "res://donnees/silan/personnage_reference.json"
const REFLETS := preload("res://scripts/reflets_camp_silan.gd")
const SELLE := preload("res://modeles/silan/personnages/gabarit_zorai/selle_zorai.tres")
# Bassin au meme point que l'ancien cavalier, dans le repere de Corps.
const BASSIN_SELLE := Vector3(0, -0.55, 0.025)
var reflets := REFLETS.new(FICHE)
var joueur: CharacterBody3D
var actif := false
var affiche := false
var statut := "Prototype"
var raison := ""
var visuel: Node3D
var lecteur: AnimationPlayer
var squelette: Skeleton3D
var fiche: Dictionary
var vitesse_reelle := 0.0
var _clip: StringName = &""
var _arme_rangee := ""
var _qualite_rangee := 0


func basculer() -> bool:
	if not actif and lecteur == null and not _charger():
		joueur.message.emit("Impossible de charger le personnage zoraï")
		return false
	if not actif:
		_arme_rangee = joueur.sac.en_main
		_qualite_rangee = joueur.sac.en_main_qualite
		if not _arme_rangee.is_empty():
			joueur.sac.tenir("")
	else:
		_restaurer_arme()
	actif = not actif
	actualiser(1.0/60.0)
	joueur.message.emit("Zoraï activé · arme rangée · F11 pour revenir au prototype" if actif and not _arme_rangee.is_empty()
		else ("Zoraï activé · F11 pour revenir au prototype" if actif else "Avatar du prototype rétabli"))
	return true


func _restaurer_arme() -> void:
	# Ne pas ecraser un nouvel equipement choisi ni recreer un objet retire.
	if joueur.sac.en_main.is_empty() and not _arme_rangee.is_empty():
		for objet in joueur.sac.cases:
			if objet != null and objet.nom == _arme_rangee and objet.qualite == _qualite_rangee and objet.nombre > 0:
				joueur.sac.tenir(_arme_rangee, _qualite_rangee)
				break
	_arme_rangee = ""
	_qualite_rangee = 0


func _charger() -> bool:
	var document = JSON.parse_string(FileAccess.get_file_as_string(FICHE))
	if not document is Dictionary or not document.has("scene"):
		return false
	var scene := load(document.scene) as PackedScene
	if scene == null:
		return false
	fiche = document
	visuel = Node3D.new()
	visuel.name = "VisuelZorai"
	visuel.visible = false
	joueur.add_child(visuel)
	visuel.add_child(scene.instantiate())
	lecteur = visuel.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if lecteur == null:
		visuel.free()
		visuel = null
		return false
	squelette = visuel.find_child("Skeleton3D", true, false) as Skeleton3D
	var bibliotheque := lecteur.get_animation_library("").duplicate() as AnimationLibrary
	bibliotheque.add_animation("selle", SELLE)
	lecteur.remove_animation_library("")
	lecteur.add_animation_library("", bibliotheque)
	lecteur.mixer_applied.connect(_caler_cavalier)
	for nom: String in fiche.animations:
		lecteur.get_animation(nom).loop_mode = Animation.LOOP_LINEAR if fiche.animations[nom].get("boucle", true) else Animation.LOOP_NONE
	reflets.configuration = fiche.get("reflets", {})
	reflets.appliquer(visuel, fiche.scene)
	visuel.rotation.y = PI
	return true


func _physics_process(delta: float) -> void:
	if lecteur != null:
		actualiser(delta)


func _raison_prototype() -> String:
	if joueur.monte or joueur.vol:
		return "" if lecteur.has_animation("selle") else "selle absente"
	if joueur.nage and not lecteur.has_animation("nage_repos"):
		return "nage absente"
	if joueur.modele.action_restante > 0 or joueur.combat.occupe():
		return "action"
	if joueur.sac.en_main != "" or joueur.modele.garde:
		return "équipement"
	if joueur.nage:
		return ""
	if not joueur.is_on_floor():
		return "" if lecteur.has_animation("saut") else "saut absent"
	return ""


func limiter_deplacement(voulu: Vector3) -> Vector3:
	# Pas de course arriere native dans ce lot : garder la cadence de marche
	# au lieu d'accelerer le clip cinq fois avec Maj. Le prototype reste intact.
	if not actif or lecteur == null or joueur.monte or joueur.nage or not joueur.is_on_floor() or joueur.sac.en_main != "":
		return voulu
	if voulu.dot(joueur._devant()) < -0.025:
		return voulu.limit_length(float(fiche.animations.marche_arriere.vitesse_m_s))
	return voulu


func actualiser(delta: float) -> void:
	if lecteur == null:
		return
	raison = _raison_prototype() if actif else ""
	affiche = actif and raison.is_empty()
	visuel.visible = affiche
	joueur.modele.visible = not affiche
	statut = "Zoraï" if affiche else ("Zoraï activé · prototype pour " + raison if actif else "Prototype")
	if not affiche:
		lecteur.pause()
		return
	if joueur.monte or joueur.vol:
		_animer_selle()
		return
	if visuel.get_parent() != joueur:
		visuel.reparent(joueur, false)
		visuel.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		lecteur.stop()
		_clip = &""
	# Appliquer d'abord la selection, meme quand F11 est presse en vue F2.
	# Une pose deja jouee reste figee ; une premiere activation initialise repos.
	var suspendu := not joueur.is_physics_processing()
	if suspendu and not _clip.is_empty():
		lecteur.pause()
		return
	if joueur.nage:
		_animer_nage(delta, suspendu)
		return
	if not joueur.is_on_floor() and lecteur.has_animation("saut"):
		_animer_saut()
		return
	var trajet: Vector3 = joueur.get_position_delta()
	trajet.y = 0
	vitesse_reelle = 0.0 if suspendu else trajet.length()/maxf(delta, 0.000001)
	var clip: StringName = &"repos"
	if vitesse_reelle > 0.025:
		var direction: Vector3 = joueur.global_basis.inverse()*trajet
		var avant: float = trajet.dot(joueur._devant())
		var cote: float = trajet.dot(joueur._droite())
		if absf(cote) > 1.5*absf(avant):
			clip = &"pas_gauche" if cote < 0 else &"pas_droite"
			visuel.rotation.y = PI
		elif avant < 0:
			clip = &"marche_arriere"
			visuel.rotation.y = atan2(-direction.x, -direction.z)
		else:
			clip = &"course" if vitesse_reelle > float(fiche.animations.marche.vitesse_m_s)*1.25 else &"marche"
			visuel.rotation.y = atan2(direction.x, direction.z)
	if clip != _clip:
		_clip = clip
		visuel.position.y = float(fiche.inspection.rehaussements[str(clip)])
		lecteur.play(clip, 0.10)
		lecteur.advance(0)
	elif not lecteur.is_playing():
		lecteur.play()
	lecteur.speed_scale = 1.0 if clip == &"repos" else vitesse_reelle/float(fiche.animations[str(clip)].vitesse_m_s)
	if suspendu:
		lecteur.pause()


func _animer_selle() -> void:
	if visuel.get_parent() != joueur.corps:
		visuel.reparent(joueur.corps, false)
		visuel.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	if _clip != &"selle":
		_clip = &"selle"
		lecteur.speed_scale = 1.0
		lecteur.play("selle", 0.0)
		lecteur.advance(0)
	elif joueur.is_physics_processing() and not lecteur.is_playing():
		lecteur.play()
	_caler_cavalier()
	if not joueur.is_physics_processing():
		lecteur.pause()


func _caler_cavalier() -> void:
	if not affiche or not (joueur.monte or joueur.vol) or visuel.get_parent() != joueur.corps:
		return
	# Corps suit deja le dos anime et l'assiette du dragon. Centrer le bassin
	# conserve le contact de selle sans cumuler le rebond d'une monture NeL.
	var bassin := squelette.get_bone_global_pose(squelette.find_bone("Bip01 Pelvis")).origin
	bassin = visuel.to_local(squelette.to_global(bassin))
	visuel.position = BASSIN_SELLE - visuel.basis * bassin


func _animer_nage(delta: float, suspendu: bool) -> void:
	var trajet: Vector3 = joueur.get_position_delta()
	trajet.y = 0
	vitesse_reelle = 0.0 if suspendu else trajet.length()/maxf(delta, 0.000001)
	var clip: StringName = &"nage_repos"
	if vitesse_reelle > 0.025:
		var direction: Vector3 = joueur.global_basis.inverse()*trajet
		if trajet.dot(joueur._devant()) < -0.025:
			clip = &"nage_arriere"
			visuel.rotation.y = atan2(-direction.x, -direction.z)
		else:
			clip = &"nage_rapide" if joueur._court() else &"nage_avant"
			visuel.rotation.y = atan2(direction.x, direction.z)
	# pos.Z et rotquat sont deja portes par les poses natives de nage.
	# Le calage des semelles de l'inspection terrestre ne s'applique pas ici.
	if clip != _clip:
		_clip = clip
		visuel.position.y = 0.0
		lecteur.play(clip, 0.10)
		lecteur.advance(0)
	elif not lecteur.is_playing():
		lecteur.play()
	lecteur.speed_scale = 1.0 if clip == &"nage_repos" else vitesse_reelle/float(fiche.animations[str(clip)].vitesse_m_s)
	if suspendu:
		lecteur.pause()


func _animer_saut() -> void:
	# Les poses viennent de l'entree dans l'eau, sans sa translation.
	# La phase suit la vitesse verticale, avec une tangente nulle au sommet
	# pour ne pas inverser brutalement le mouvement des jambes.
	# Une chute plus longue conserve la pose etendue, sans boucle de saut.
	if _clip != &"saut":
		_clip = &"saut"
		# Au sol, les semelles de la premiere pose correspondent au repos.
		# Le minimum du clip entier sert a l'inspection statique uniquement :
		# le reprendre ici ajouterait 20 cm au decollage de la capsule.
		visuel.position.y = float(fiche.inspection.rehaussements.repos)
		lecteur.play("saut")
		lecteur.advance(0)
	var progression := clampf((1.0-joueur.velocity.y/maxf(joueur.force_saut, 0.001))*0.5, 0.0, 1.0)
	var phase := sin(progression*PI)
	lecteur.seek(phase*lecteur.current_animation_length, true)
	lecteur.pause()
