extends Node
class_name Ambiance
# Les sons de l'ile, qui changent avec l'endroit, l'heure et le temps qu'il
# fait (les sons eux-memes sont fabriques par outils/sons.py, sans aucun
# enregistrement) :
#   vent      : toujours un peu ; plus fort en hauteur, en vol (avec la
#               vitesse), sous la pluie et en hiver ;
#   ressac    : les vagues de la greve, d'autant plus fortes que l'eau est
#               proche (beaucoup plus douces au bord du lagon, abrite) ;
#   pluie     : suit l'averse (saisons.gd) ;
#   grillons  : la nuit, sauf en hiver et sous la pluie ;
#   oiseaux   : le jour, des chants courts poses dans les arbres autour du
#               joueur (sons en 3D : on entend d'ou ils viennent) ;
#   sous l'eau : tout le reste s'etouffe (filtre passe-bas sur le bus
#               "Ambiance") et un grondement sourd avec des bulles prend le
#               dessus.
# Chaque couche a un "gain" entre 0 et 1 qui rejoint en douceur celui que
# demande la situation (comme une transition CSS sur l'opacite).

@export var joueur: CharacterBody3D
@export var terrain: Node3D
@export var ciel: Node
@export var saisons: Node
@export var eau: Eau

const BOUCLES := ["vent", "ressac", "pluie", "grillons", "fond_eau"]
# Volume (dB) d'une couche a plein gain : c'est ici qu'on equilibre le
# melange a l'oreille.
const NIVEAUX := {"vent": -14.0, "ressac": -9.0, "pluie": -11.0, "grillons": -17.0, "fond_eau": -8.0}
const FONDU := 0.5                    # gain gagne ou perdu par seconde (2 s de fondu)
const OISEAUX := ["oiseau_1", "oiseau_2", "oiseau_3", "oiseau_4"]
const PORTEE_RESSAC := 45.0           # au-dela, on n'entend plus les vagues

var lecteurs := {}                    # couche -> AudioStreamPlayer
var gains := {}                       # couche -> gain actuel
var voulus := {}                      # couche -> gain demande par la situation
var chants: Array[AudioStream] = []
var chanteurs: Array[AudioStreamPlayer3D] = []
var bus := -1
var sous_eau := false
var distance_eau := 99.0              # metres jusqu'a l'eau la plus proche
var lagon := false                    # cette eau est celle du lagon (calme)
var attente_eau := 0.0
var prochain_chant := 4.0
var chants_joues := 0                 # pour les essais
var hasard := RandomNumberGenerator.new()
var centre_lagon := Vector2.ZERO      # repris du terrain (terrain.gd)
var rayon_lagon := 0.0


func _ready() -> void:
	# Pas de son dans les essais (Godot lance alors un script de SceneTree,
	# comme pour la sauvegarde) : Godot sans fenetre est muet, et des boucles
	# encore en cours quand l'essai quitte d'un coup restent "en usage" (une
	# erreur dans le journal). Un essai des sons les remet avec
	# Engine.set_meta("sons", true) avant de charger le monde.
	if get_tree().get_script() != null and not Engine.get_meta("sons", false):
		set_process(false)
		return
	hasard.randomize()
	centre_lagon = terrain.get("centre_lagon")
	rayon_lagon = terrain.get("rayon_bord")
	# Le bus "Ambiance" : tous les sons du dehors y passent, pour pouvoir
	# les etouffer d'un coup quand la camera plonge.
	bus = AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, "Ambiance")
	AudioServer.set_bus_send(bus, "Master")
	var filtre := AudioEffectLowPassFilter.new()
	filtre.cutoff_hz = 450.0
	AudioServer.add_bus_effect(bus, filtre)
	AudioServer.set_bus_effect_enabled(bus, 0, false)
	for nom: String in BOUCLES:
		var son := _charger(nom)
		if son == null:
			continue
		# Boucle sur tout le fichier (les sons sont faits pour se raccorder).
		son.loop_mode = AudioStreamWAV.LOOP_FORWARD
		son.loop_begin = 0
		son.loop_end = int(round(son.get_length() * son.mix_rate))
		var l := AudioStreamPlayer.new()
		l.stream = son
		l.bus = "Master" if nom == "fond_eau" else "Ambiance"
		l.volume_db = -80.0
		add_child(l)
		l.play(hasard.randf() * son.get_length())
		lecteurs[nom] = l
		gains[nom] = 0.0
		voulus[nom] = 0.0
	for nom: String in OISEAUX:
		var son := _charger(nom)
		if son != null:
			chants.append(son)
	for i in 3:
		var c := AudioStreamPlayer3D.new()
		c.bus = "Ambiance"
		c.unit_size = 9.0
		c.max_distance = 70.0
		add_child(c)
		chanteurs.append(c)


func _charger(nom: String) -> AudioStreamWAV:
	var chemin := "res://sons/%s.wav" % nom
	if not ResourceLoader.exists(chemin):
		push_warning("Son absent : %s (lancer outils/sons.py)" % chemin)
		return null
	return load(chemin)


func _process(delta: float) -> void:
	var camera: Camera3D = joueur.camera
	var p := camera.global_position
	sous_eau = p.y < eau.surface()
	attente_eau -= delta
	if attente_eau <= 0.0:
		attente_eau = 0.5
		_mesurer_eau(joueur.global_position)
	var h: float = ciel.heure
	var meteo: String = saisons.meteo
	var hiver: bool = saisons.saison == 3

	# Vent : en hauteur (collines, vol) et a la vitesse du dragon.
	var hauteur := clampf((p.y - 3.0) / 30.0, 0.0, 1.0)
	var vitesse: float = joueur.velocity.length() if joueur.vol else 0.0
	voulus["vent"] = clampf(0.4 + 0.3 * hauteur + 0.4 * clampf(vitesse / 20.0, 0.0, 1.0)
			+ (0.15 if meteo == "pluie" or meteo == "neige" else 0.0) + (0.1 if hiver else 0.0), 0.0, 1.0)
	# Ressac : 1 au bord de l'eau, rien a PORTEE_RESSAC ; le lagon est calme.
	voulus["ressac"] = pow(clampf(1.0 - distance_eau / PORTEE_RESSAC, 0.0, 1.0), 1.6) * (0.3 if lagon else 1.0)
	voulus["pluie"] = saisons.force_pluie
	# Grillons : de 20 h a 5 h, en fondu a la tombee de la nuit et a l'aube.
	var nuit := clampf((h - 19.5) / 1.0, 0.0, 1.0) if h >= 12.0 else clampf((5.5 - h) / 1.0, 0.0, 1.0)
	voulus["grillons"] = nuit * (0.0 if hiver or meteo == "pluie" else 1.0) * (1.0 - saisons.force_pluie)
	voulus["fond_eau"] = 1.0 if sous_eau else 0.0
	if sous_eau:
		voulus["vent"] = 0.0
		voulus["grillons"] = 0.0
	AudioServer.set_bus_effect_enabled(bus, 0, sous_eau)

	for nom: String in lecteurs:
		var vite := FONDU * (6.0 if nom == "fond_eau" else 1.0)   # plonger : tout de suite
		gains[nom] = move_toward(gains[nom], voulus[nom], vite * delta)
		lecteurs[nom].volume_db = linear_to_db(gains[nom]) + NIVEAUX[nom] if gains[nom] > 0.001 else -80.0

	# Oiseaux : le jour (6 h 30 - 19 h 30), pas sous la pluie, rares l'hiver.
	if h >= 6.5 and h < 19.5 and meteo != "pluie" and not sous_eau and not chants.is_empty():
		prochain_chant -= delta
		if prochain_chant <= 0.0:
			prochain_chant = hasard.randf_range(2.5, 8.0) * (3.0 if hiver else 1.0)
			_chanter()


func _chanter() -> void:
	# Un chant dans un arbre au hasard, a 8-25 m du joueur, 4 a 8 m de haut,
	# jamais au-dessus de l'eau.
	var libre: AudioStreamPlayer3D = null
	for c in chanteurs:
		if not c.playing:
			libre = c
			break
	if libre == null:
		return
	for essai in 4:
		var angle := hasard.randf() * TAU
		var r := hasard.randf_range(8.0, 25.0)
		var x: float = joueur.global_position.x + cos(angle) * r
		var z: float = joueur.global_position.z + sin(angle) * r
		var sol: float = terrain.hauteur(x, z)
		if sol > eau.surface() + 0.3:
			libre.stream = chants[hasard.randi() % chants.size()]
			libre.pitch_scale = hasard.randf_range(0.9, 1.12)
			libre.volume_db = hasard.randf_range(-9.0, -3.0)
			libre.global_position = Vector3(x, sol + hasard.randf_range(4.0, 8.0), z)
			libre.play()
			chants_joues += 1
			return


func _mesurer_eau(p: Vector3) -> void:
	# L'eau la plus proche : 16 directions, tous les 3 m jusqu'a la portee
	# du ressac (le terrain sous le niveau de l'eau = de l'eau).
	var niveau: float = eau.surface() - 0.2
	distance_eau = 99.0
	lagon = false
	if terrain.hauteur(p.x, p.z) < niveau:
		distance_eau = 0.0
		lagon = _dans_le_lagon(p.x, p.z)
		return
	for k in 16:
		var d := Vector2(cos(k * TAU / 16.0), sin(k * TAU / 16.0))
		var r := 3.0
		while r <= PORTEE_RESSAC and r < distance_eau:
			var q := Vector2(p.x, p.z) + d * r
			if terrain.hauteur(q.x, q.y) < niveau:
				distance_eau = r
				lagon = _dans_le_lagon(q.x, q.y)
				break
			r += 3.0


func _dans_le_lagon(x: float, z: float) -> bool:
	return Vector2(x, z).distance_to(centre_lagon) < rayon_lagon
