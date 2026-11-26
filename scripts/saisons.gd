extends Node
# Les saisons et la meteo de l'ile.
#
# Saisons : printemps, ete, automne, hiver, "jours_par_saison" journees du
# jeu chacune (2 : 48 minutes reelles). Elles changent la couleur des
# feuillages, de l'herbe et des plantes (en douceur, sur une demi-minute),
# les fleurs (aucune en hiver, la seve repousse plus vite au printemps),
# et le forage : matieres rares plus frequentes au printemps, veines plus
# riches mais plus breves en hiver.
#
# Meteo : ciel clair, nuageux, pluie (neige en hiver), brouillard ; elle
# change toutes les 3 a 6 minutes, avec des chances propres a chaque
# saison. Le ciel se couvre et la lumiere baisse (ciel.gd), la pluie ou la
# neige tombent autour de la camera, le brouillard ferme l'horizon. Le
# mauvais temps donne de meilleures veines (qualite en plus).
#
# Touche J : saison suivante (pour voir sans attendre, comme H pour
# l'heure).

signal nouvelle_saison(saison: int, tout_de_suite: bool)   # pour la faune (faune.gd)

@export var ciel: Node
@export var joueur: Node3D
@export var flore: Node3D
@export var jours_par_saison := 2

const NOMS := ["Printemps", "Été", "Automne", "Hiver"]
const ARRIVEES := ["Le printemps arrive sur l'île. Les tarlins redescendent paître sur le plateau.",
		"L'été s'installe. Les troupeaux montent dans les collines, chez les rôdecrocs.",
		"L'automne roussit les feuillages. Les troupeaux se rapprochent du lagon.",
		"L'hiver tombe sur l'île. Les tarlins s'abritent près de la grève."]
# Couleurs par saison (multipliees par les textures et les couleurs des
# modeles) : feuillage des arbres, deux teintes de l'herbe, plantes.
const TEINTES := [
	{"feuillage": Color(0.42, 0.76, 0.36), "herbe_1": Color(0.62, 1.0, 0.58),
			"herbe_2": Color(0.78, 1.05, 0.55), "plante": Color(1.0, 1.05, 0.95)},
	{"feuillage": Color(0.35, 0.65, 0.4), "herbe_1": Color(0.55, 0.95, 0.6),
			"herbe_2": Color(0.68, 1.0, 0.55), "plante": Color(1.0, 1.0, 1.0)},
	{"feuillage": Color(0.92, 0.52, 0.2), "herbe_1": Color(0.9, 0.82, 0.48),
			"herbe_2": Color(1.0, 0.74, 0.4), "plante": Color(1.1, 0.82, 0.55)},
	{"feuillage": Color(0.64, 0.7, 0.74), "herbe_1": Color(0.84, 0.9, 0.97),
			"herbe_2": Color(0.93, 0.96, 1.0), "plante": Color(0.8, 0.86, 0.94)},
]
# Ce que chaque temps fait au ciel : "gris" (couvert) et "brume".
const METEOS := {
	"clair": {"nom": "Ciel clair", "gris": 0.0, "brume": 0.0},
	"nuageux": {"nom": "Nuageux", "gris": 0.6, "brume": 0.08},
	"pluie": {"nom": "Pluie", "gris": 1.0, "brume": 0.3},
	"neige": {"nom": "Neige", "gris": 0.85, "brume": 0.4},
	"brouillard": {"nom": "Brouillard", "gris": 0.5, "brume": 1.0},
}
# Chances de chaque temps (poids) selon la saison.
const CHANCES := [
	{"clair": 3, "nuageux": 3, "pluie": 3, "brouillard": 1},
	{"clair": 6, "nuageux": 2, "pluie": 1},
	{"clair": 2, "nuageux": 3, "pluie": 3, "brouillard": 2},
	{"clair": 2, "nuageux": 3, "neige": 4, "brouillard": 1},
]
# Le forage selon la saison : chance d'une matiere rare, d'une veine
# riche, et duree d'une veine ouverte (forage.gd).
const FORAGE := [
	{"rare": 0.35, "riche": 0.2, "duree": 60.0},
	{"rare": 0.2, "riche": 0.25, "duree": 60.0},
	{"rare": 0.2, "riche": 0.2, "duree": 60.0},
	{"rare": 0.1, "riche": 0.3, "duree": 40.0},
]
# Qualite en plus pour les veines ouvertes par ce temps.
const QUALITE_METEO := {"clair": 0, "nuageux": 0, "pluie": 8, "neige": 12, "brouillard": 5}

var saison := -1
var meteo := "clair"
var prochaine := 0.0                     # secondes avant le prochain changement de temps
var gris := 0.0                          # valeurs actuelles, qui rejoignent la meteo en douceur
var brume := 0.0
var force_pluie := 0.0
var force_neige := 0.0
var teintes := {}                        # couleurs actuelles (voir TEINTES)
var attente := 0.0
var hasard := RandomNumberGenerator.new()
var pluie: GPUParticles3D
var neige: GPUParticles3D

# Les materiaux partages : les changer ici change tous les arbres, toute
# l'herbe et toutes les plantes d'un coup (une seule ressource en memoire,
# comme une variable CSS reprise par toute la page).
var feuillage: BaseMaterial3D = preload("res://materiaux/feuillage.tres")
var plante: BaseMaterial3D = preload("res://materiaux/plante.tres")
var sol: ShaderMaterial = preload("res://materiaux/sol.tres")


func _ready() -> void:
	hasard.randomize()
	pluie = _pluie()
	neige = _neige()
	add_child(pluie)
	add_child(neige)
	_maj_saison(true)
	prochaine = hasard.randf_range(120.0, 240.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_J:
		# Au debut de la saison suivante.
		ciel.jour = (int(ciel.jour / jours_par_saison) + 1) * jours_par_saison
		_maj_saison(false)


func saison_actuelle() -> int:
	return int(ciel.jour / jours_par_saison) % 4


func texte() -> String:
	return "%s · %s" % [NOMS[maxi(saison, 0)], METEOS[meteo]["nom"]]


func forage() -> Dictionary:
	# Pour forage.gd : les chances de la saison et la qualite en plus du temps.
	var f: Dictionary = FORAGE[maxi(saison, 0)].duplicate()
	f["qualite"] = QUALITE_METEO[meteo]
	return f


func _process(delta: float) -> void:
	if saison_actuelle() != saison:
		_maj_saison(false)
	prochaine -= delta
	if prochaine <= 0.0:
		_changer_temps()
	# Tout rejoint sa cible en une vingtaine de secondes.
	var vite := minf(1.0, delta / 20.0)
	var m: Dictionary = METEOS[meteo]
	gris = lerpf(gris, m["gris"], vite)
	brume = lerpf(brume, m["brume"], vite)
	force_pluie = lerpf(force_pluie, 1.0 if meteo == "pluie" else 0.0, vite * 2.0)
	force_neige = lerpf(force_neige, 1.0 if meteo == "neige" else 0.0, vite * 2.0)
	ciel.gris = gris
	ciel.brume = brume
	for cle: String in teintes:
		teintes[cle] = teintes[cle].lerp(TEINTES[saison][cle], minf(1.0, delta / 30.0))
	# Les gouttes et les flocons suivent la camera ; rien sous l'eau.
	var cam: Camera3D = joueur.camera
	var dehors := cam.global_position.y > -1.0
	for p: Array in [[pluie, force_pluie], [neige, force_neige]]:
		var particules: GPUParticles3D = p[0]
		particules.global_position = cam.global_position + Vector3.UP * 12.0
		particules.amount_ratio = p[1]
		particules.emitting = dehors and p[1] > 0.02
	attente -= delta
	if attente <= 0.0:
		attente = 0.25
		_appliquer_teintes()


func _maj_saison(tout_de_suite: bool) -> void:
	saison = saison_actuelle()
	if tout_de_suite or teintes.is_empty():
		teintes = TEINTES[saison].duplicate()
		_appliquer_teintes()
	if flore != null:
		flore.appliquer_saison(saison)
	# Pas de pluie en hiver ni de neige hors de l'hiver : on retire.
	if not CHANCES[saison].has(meteo):
		_changer_temps()
	if not tout_de_suite:
		joueur.message.emit(ARRIVEES[saison])
	nouvelle_saison.emit(saison, tout_de_suite)        # la faune change de paturage


func _changer_temps() -> void:
	prochaine = hasard.randf_range(180.0, 360.0)
	var poids: Dictionary = CHANCES[saison]
	var total := 0
	for k: String in poids:
		total += poids[k]
	var tirage := hasard.randi_range(1, total)
	for k: String in poids:
		tirage -= poids[k]
		if tirage <= 0:
			meteo = k
			break


func _appliquer_teintes() -> void:
	feuillage.albedo_color = teintes["feuillage"]
	plante.albedo_color = teintes["plante"]
	sol.set_shader_parameter("herbe_teinte_1", teintes["herbe_1"])
	sol.set_shader_parameter("herbe_teinte_2", teintes["herbe_2"])


# --- Pluie et neige ------------------------------------------------------
# Des particules lachees dans une boite large de 50 m, 12 m au-dessus de
# la camera ; elles tombent dans le monde (pas avec la camera).

func _particules(nombre: int, vie: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = nombre
	p.lifetime = vie
	p.amount_ratio = 0.0
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 45, 60))
	return p


func _pluie() -> GPUParticles3D:
	var p := _particules(2400, 1.3)
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(25, 0.5, 25)
	proc.direction = Vector3.DOWN
	proc.spread = 3.0
	proc.initial_velocity_min = 16.0
	proc.initial_velocity_max = 20.0
	proc.gravity = Vector3(0, -9.8, 0)
	p.process_material = proc
	# Un trait fin, toujours debout, tourne vers la camera.
	var goutte := QuadMesh.new()
	goutte.size = Vector2(0.018, 0.6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.albedo_color = Color(0.78, 0.84, 0.92, 0.35)
	goutte.material = m
	p.draw_pass_1 = goutte
	return p


func _neige() -> GPUParticles3D:
	var p := _particules(1600, 9.0)
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(25, 0.5, 25)
	proc.direction = Vector3.DOWN
	proc.spread = 35.0
	proc.initial_velocity_min = 0.6
	proc.initial_velocity_max = 1.2
	proc.gravity = Vector3(0, -0.6, 0)
	# Les flocons flottent de cote, au gre d'un vent irregulier.
	proc.turbulence_enabled = true
	proc.turbulence_noise_strength = 1.5
	proc.turbulence_noise_scale = 6.0
	proc.turbulence_influence_min = 0.04
	proc.turbulence_influence_max = 0.1
	proc.scale_min = 0.6
	proc.scale_max = 1.3
	p.process_material = proc
	var flocon := QuadMesh.new()
	flocon.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(1, 1, 1, 0.9)
	var rond := Gradient.new()
	rond.set_color(0, Color(1, 1, 1, 1))
	rond.set_color(1, Color(1, 1, 1, 0))
	var tache := GradientTexture2D.new()
	tache.gradient = rond
	tache.fill = GradientTexture2D.FILL_RADIAL
	tache.fill_from = Vector2(0.5, 0.5)
	tache.fill_to = Vector2(1.0, 0.5)
	tache.width = 16
	tache.height = 16
	m.albedo_texture = tache
	flocon.material = m
	p.draw_pass_1 = flocon
	return p
