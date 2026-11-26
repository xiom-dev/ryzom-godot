extends Node
const GESTE := preload("res://scripts/geste_sifflement.gd")
const SON := preload("res://sons/appel_dragon.wav")
const DEBUT_SON := 0.35
const FIN_GESTE := 1.65
var joueur: CharacterBody3D
var son: AudioStreamPlayer3D
var temps := -1.0
var son_joue := false
var appels := 0
var geste: SkeletonModifier3D
var gestes := {}


func _ready() -> void:
	if get_tree().get_script() == null or Engine.get_meta("sons", false):
		son = AudioStreamPlayer3D.new()
		son.name = "Sifflement"
		son.stream = SON
		son.position.y = 1.55
		son.volume_db = -8.0
		son.unit_size = 8.0
		son.max_distance = 45.0
		son.bus = "Ambiance" if AudioServer.get_bus_index("Ambiance") >= 0 else "Master"
		joueur.add_child(son)


func appeler() -> bool:
	if temps >= 0.0 or joueur.monte or joueur.nage or not is_instance_valid(joueur.oiseau) or joueur.oiseau.etat == Oiseau.Etat.ARRIVEE:
		return false
	temps = 0.0
	son_joue = false
	return true


func _physics_process(delta: float) -> void:
	if temps < 0.0:
		return
	if joueur.monte or joueur.nage:
		_terminer()
		return
	temps += delta
	_actualiser_geste()
	if not son_joue and temps >= DEBUT_SON:
		son_joue = true
		if is_instance_valid(joueur.oiseau):
			joueur.oiseau.appeler(joueur)
			appels += 1
			if son != null:
				son.play()
	if temps >= FIN_GESTE:
		_terminer()


func _actualiser_geste() -> void:
	if not joueur.is_on_floor() or not joueur.sac.en_main.is_empty() or joueur.combat.occupe() or joueur.modele.action_restante > 0:
		if geste != null:
			geste.arreter()
		return
	var natif := joueur.get_node_or_null("ApparenceZorai")
	var utiliser_natif: bool = natif != null and natif.affiche
	var sk: Skeleton3D = natif.squelette if utiliser_natif else joueur.modele.squelette
	var id := sk.get_instance_id()
	if not gestes.has(id):
		var nouveau := GESTE.new()
		nouveau.name = "GesteSifflement"
		nouveau.influence = 1.0
		nouveau.active = false
		nouveau.configurer(sk, utiliser_natif)
		sk.add_child(nouveau)
		gestes[id] = nouveau
	var suivant: SkeletonModifier3D = gestes[id]
	if geste != null and geste != suivant:
		geste.arreter()
	geste = suivant
	geste.poids = minf(smoothstep(0.0, DEBUT_SON, temps), 1.0-smoothstep(1.25, FIN_GESTE, temps))
	# Seul arreter() desactive le modificateur, apres restauration des os.
	geste.active = true


func _terminer() -> void:
	if geste != null:
		geste.arreter()
	temps = -1.0
