extends Node
# Le temps qui passe. Le soleil se leve a l'est, monte au sud et se couche
# a l'ouest ; la nuit, la lune prend le relais et les etoiles s'allument.
# Les couleurs du ciel, de la lumiere, de la brume et de l'eau suivent,
# avec un couchant orange entre les deux.
#
# Une journee complete dure "duree_jour" minutes (24 : une heure du jeu
# par minute). Touche H : avancer d'une heure, pour voir la nuit sans
# attendre. "jour" compte les journees (les saisons s'en servent).
# La meteo (saisons.gd) regle "gris" (ciel couvert, lumiere voilee) et
# "brume" (brouillard) ; ce script les melange aux couleurs de l'heure.

@export var soleil: DirectionalLight3D
@export var ambiance: WorldEnvironment
@export var eau: Eau
@export var duree_jour := 24.0      # minutes reelles pour 24 heures du jeu
@export var heure := 10.0           # heure du jeu au demarrage
@export var hauteur_midi := 60.0    # hauteur du soleil a midi, en degres

# Palettes : jour, couchant, nuit. Chaque reglage passe de l'une a l'autre
# en douceur, comme une transition CSS entre deux etats.
const JOUR := {
	"haut": Color(0.24, 0.44, 0.75), "horizon": Color(0.7, 0.8, 0.9),
	"sous_horizon": Color(0.5, 0.62, 0.7), "nuages": Color(1.0, 0.98, 0.95, 0.85),
	"brume": Color(0.72, 0.8, 0.88), "soleil": Color(1.0, 0.96, 0.9),
}
const COUCHANT := {
	"haut": Color(0.2, 0.26, 0.5), "horizon": Color(0.98, 0.56, 0.32),
	"sous_horizon": Color(0.42, 0.32, 0.33), "nuages": Color(1.0, 0.66, 0.46, 0.85),
	"brume": Color(0.86, 0.6, 0.48), "soleil": Color(1.0, 0.58, 0.32),
}
const NUIT := {
	"haut": Color(0.008, 0.012, 0.035), "horizon": Color(0.035, 0.05, 0.1),
	"sous_horizon": Color(0.02, 0.03, 0.05), "nuages": Color(0.09, 0.1, 0.13, 0.85),
	"brume": Color(0.04, 0.055, 0.09), "soleil": Color(1.0, 0.58, 0.32),
}
const LUMIERE_SOLEIL := 1.2
const LUMIERE_LUNE := 0.2
const COULEUR_LUNE := Color(0.6, 0.7, 1.0)
const AMBIANCE_NUIT := Color(0.1, 0.13, 0.24)    # bleu de nuit, pour y voir un peu

var lune: DirectionalLight3D
var materiau: ShaderMaterial
var attente := 0.0          # le ciel n'est recalcule que 4 fois par seconde
var jour := 0               # journees ecoulees depuis le debut de la partie
var gris := 0.0             # 0 ciel degage, 1 tout couvert (saisons.gd)
var brume := 0.0            # 0 rien, 1 brouillard epais (saisons.gd)
var densite_base := 0.0     # brume d'origine de l'eau (eau.gd), sans meteo


func _ready() -> void:
	materiau = ambiance.environment.sky.sky_material
	# La lune : une deuxieme lumiere, faible et bleutee, copiee du soleil.
	lune = soleil.duplicate()
	lune.name = "Lune"
	lune.light_color = COULEUR_LUNE
	add_child(lune)
	densite_base = eau.densite_air
	_maj()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_H:
		_avancer(1.0)
		_maj()


func _avancer(heures: float) -> void:
	# Passer minuit compte une journee de plus.
	heure += heures
	while heure >= 24.0:
		heure -= 24.0
		jour += 1


func _process(delta: float) -> void:
	_avancer(delta * 24.0 / (duree_jour * 60.0))
	attente -= delta
	if attente <= 0.0:
		attente = 0.25
		_maj()


func _maj() -> void:
	# Place du soleil : a 6 h a l'est (+x), a midi au sud (+z, le nord est
	# -z), a 18 h a l'ouest ; la nuit, sous l'horizon. La lune est en face.
	var a := (heure - 6.0) / 12.0 * PI
	var h := deg_to_rad(hauteur_midi)
	var vers_soleil := Vector3(cos(a), sin(a) * sin(h), sin(a) * cos(h))
	var vers_lune := -vers_soleil
	var e := vers_soleil.y          # au-dessus de l'horizon si positif

	var nuit := smoothstep(0.05, -0.2, e)                    # 0 le jour, 1 la nuit
	var couchant := clampf(1.0 - absf(e - 0.02) / 0.25, 0.0, 1.0) * 0.85
	var c := {}
	for cle: String in JOUR:
		var base: Color = JOUR[cle].lerp(NUIT[cle], nuit)
		c[cle] = base.lerp(COUCHANT[cle], couchant)
	# Temps couvert : le ciel et les nuages tirent vers un gris de meme
	# clarte, la brume aussi (comme un filtre "grayscale" partiel en CSS).
	for cle: String in ["haut", "horizon", "sous_horizon", "nuages", "brume"]:
		var k: Color = c[cle]
		var clarte := (k.r + k.g + k.b) / 3.0
		var terne := Color(clarte * 0.86, clarte * 0.9, clarte * 0.95, k.a)
		c[cle] = k.lerp(terne, gris * 0.75)

	# Les lumieres eclairent la scene depuis l'astre (une DirectionalLight
	# eclaire le long de son axe -z, d'ou le "-vers").
	soleil.look_at_from_position(Vector3.ZERO, -vers_soleil, Vector3.UP if absf(e) < 0.99 else Vector3.FORWARD)
	soleil.light_color = c["soleil"]
	soleil.light_energy = LUMIERE_SOLEIL * smoothstep(-0.03, 0.2, e) * (1.0 - 0.5 * gris)
	lune.look_at_from_position(Vector3.ZERO, -vers_lune, Vector3.UP if absf(e) < 0.99 else Vector3.FORWARD)
	lune.light_energy = LUMIERE_LUNE * nuit
	# Une seule des deux fait des ombres (les ombres coutent cher).
	soleil.shadow_enabled = e > -0.03
	lune.shadow_enabled = not soleil.shadow_enabled
	soleil.visible = soleil.light_energy > 0.0
	lune.visible = lune.light_energy > 0.0

	materiau.set_shader_parameter("haut", c["haut"])
	materiau.set_shader_parameter("horizon", c["horizon"])
	materiau.set_shader_parameter("sous_horizon", c["sous_horizon"])
	materiau.set_shader_parameter("couleur_nuages", c["nuages"])
	materiau.set_shader_parameter("vers_soleil", vers_soleil)
	materiau.set_shader_parameter("couleur_soleil", c["soleil"])
	materiau.set_shader_parameter("eclat_soleil", soleil.light_energy)
	materiau.set_shader_parameter("couverture", gris)
	materiau.set_shader_parameter("vers_lune", vers_lune)
	materiau.set_shader_parameter("eclat_lune", lune.light_energy)
	materiau.set_shader_parameter("etoiles", nuit)

	# La nuit, la lumiere du ciel ne suffit plus : un peu de bleu de nuit
	# en plus, pour qu'on y voie quand meme.
	var env := ambiance.environment
	env.ambient_light_color = AMBIANCE_NUIT
	env.ambient_light_sky_contribution = lerpf(1.0, 0.45, nuit)
	eau.couleur_air = c["brume"]
	eau.eclairage = lerpf(1.0, 0.12, nuit)
	# Brouillard : on n'y voit plus qu'a une cinquantaine de metres.
	eau.densite_air = densite_base + brume * 0.03
	eau.voile_ciel = brume * 0.7


func texte_heure() -> String:
	return "%d h %02d" % [int(heure), int(fmod(heure, 1.0) * 60.0)]
