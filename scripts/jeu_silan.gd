extends "res://scripts/monde_silan.gd"
const IMPULSION_SAUT := 7.2
# Le relief, les decors et l'avatar par defaut sont natifs ; equipement et
# monture viennent de la maquette. Aucune ancienne sauvegarde n'est chargee.
var joueur: CharacterBody3D
var camera_libre: Camera3D
var faune_essai: Node3D
var populations: Node3D
var ciblage: CanvasLayer
var apparence_zorai: Node
var _preparation_faune := false

func _ready() -> void:
	super._ready()
	camera_libre = $Vue
	# Laisser les collisions importees rejoindre l'espace physique.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var forage: Node3D = load("res://scripts/forage_silan.gd").new()
	forage.name = "Forage"
	forage.terrain = $Terrain
	add_child(forage)
	var monture: Oiseau = load("res://scenes/oiseau.tscn").instantiate()
	monture.name = "Oiseau"
	add_child(monture)
	joueur = load("res://scenes/joueur.tscn").instantiate()
	joueur.name = "Joueur"
	# Reglage du prototype Silan : saut plus court, sans changer les allures.
	joueur.force_saut = IMPULSION_SAUT
	joueur.oiseau = monture
	# Bord sud du camp, hors des murs ; hauteur tiree du relief natif.
	var h: float = $Terrain.hauteur(24.0, 48.0)
	if is_nan(h):
		push_error("Silan : aucun terrain au point de depart")
		return
	joueur.position = Vector3(24, h + 1.0, 48)
	add_child(joueur)
	apparence_zorai = load("res://scripts/apparence_zorai_silan.gd").new()
	apparence_zorai.name = "ApparenceZorai"
	apparence_zorai.joueur = joueur
	# Enfant du joueur : son actualisation suit le move_and_slide du parent.
	joueur.add_child(apparence_zorai)
	apparence_zorai.reflets.activer(reflets_village.actif)
	reflets_modifies.connect(apparence_zorai.reflets.activer)
	apparence_zorai.basculer()
	joueur.camera.far = 2000.0
	joueur.camera.make_current()
	$Aide.hide()
	var interface: CanvasLayer = load("res://scripts/interface_silan.gd").new()
	interface.joueur = joueur
	add_child(interface)
	var performances = load("res://scripts/performances_silan.gd").new()
	performances.name = "Performances"
	performances.monde = self
	add_child(performances)
	ciblage = load("res://scripts/ciblage_silan.gd").new()
	ciblage.name = "Ciblage"
	ciblage.monde = self
	add_child(ciblage)
	var repere = load("res://scripts/repere_silan.gd").new()
	repere.name = "RepereExploration"
	repere.monde = self
	add_child(repere)
	await _basculer_faune_essai()
	populations = load("res://scripts/populations_faune_silan.gd").new()
	populations.name = "PopulationsFaune"
	populations.monde = self
	add_child(populations)
	print("SILAN JOUABLE : personnage au sol natif ", h)
	if "--verifier-demarrage-export" in OS.get_cmdline_user_args():
		var controle = load("res://scripts/verification_export_silan.gd").new()
		controle.monde = self
		add_child(controle)

func _input(event: InputEvent) -> void:
	if joueur == null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		apparence_zorai.basculer()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F10:
		_basculer_faune_essai()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		if camera_libre.current:
			joueur.camera.make_current()
			joueur.set_physics_process(true)
			joueur.set_process_unhandled_input(true)
		else:
			camera_libre.centre = joueur.global_position
			camera_libre.distance = 150.0
			camera_libre._actualiser()
			camera_libre.make_current()
			joueur.set_physics_process(false)
			joueur.set_process_unhandled_input(false)
		get_viewport().set_input_as_handled()


func _basculer_faune_essai() -> void:
	if _preparation_faune:
		return
	if is_instance_valid(faune_essai):
		ciblage.selectionner(null)
		faune_essai.retirer()
		faune_essai.free()
		faune_essai = null
		joueur.message.emit("Animaux du village masqués")
		return
	_preparation_faune = true
	# Effectuer les requetes apres synchronisation de la physique, hors
	# du traitement d'entree. Les animaux restent ancres au village.
	await get_tree().physics_frame
	await get_tree().process_frame
	var controleur := load("res://scripts/faune_essai_silan.gd") as GDScript
	if controleur == null or not controleur.can_instantiate():
		_preparation_faune = false
		joueur.message.emit("Faune indisponible : erreur dans le script · consulter le terminal")
		return
	faune_essai = controleur.new()
	faune_essai.name = "FauneEssai"
	add_child(faune_essai)
	var nombre: int = faune_essai.ajouter_au_village(joueur, $Terrain, eaux)
	_preparation_faune = false
	if nombre == 0:
		faune_essai.free()
		faune_essai = null
		joueur.message.emit("Aucun emplacement libre pour les animaux au village")
	else:
		var especes := {}
		for animal in faune_essai.animaux:
			especes[animal.nom_affiche] = especes.get(animal.nom_affiche, 0)+1
		var resume := PackedStringArray()
		for nom in especes:
			resume.append("%d %s" % [especes[nom], nom])
		joueur.message.emit("Village : %s · F10 pour masquer" % ", ".join(resume))
