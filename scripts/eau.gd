class_name Eau
extends Area3D
# L'eau : une seule nappe pour la mer et le lagon. La surface est a la
# hauteur de ce noeud.
#
# Elle previent le corps qui y entre ou en sort, comme des evenements JS
# "mouseenter" / "mouseleave" branches sur une zone de la page.
# class_name Eau : le type "Eau" devient connu partout, comme une classe CSS
# qu'on peut reutiliser dans toutes les pages.

@export var ambiance: WorldEnvironment    # pour le brouillard

@export_group("Sous l'eau")
@export var couleur_haut := Color(0.12, 0.42, 0.5)    # pres de la surface
@export var couleur_fond := Color(0.02, 0.12, 0.2)    # en profondeur
@export var densite_haut := 0.035
@export var densite_fond := 0.08
@export var profondeur_max := 12.0        # au-dela, plus de changement

@export_group("Hors de l'eau")
# Legere brume au loin : elle fond l'horizon de la mer dans le ciel.
@export var couleur_air := Color(0.72, 0.8, 0.88)
@export var densite_air := 0.0015
# Part de la couleur du ciel dans la brume au loin (0 a 1) : l'horizon se
# fond dans le ciel. Coupee sous l'eau, ou le ciel ne se voit plus.
@export var perspective_air := 0.5

# Clarte du jour (1 le jour, faible la nuit), donnee par ciel.gd : elle
# assombrit le brouillard sous l'eau et la surface vue d'en dessous.
var eclairage := 1.0
# Part du ciel noyee dans le brouillard hors de l'eau (0 a 1), donnee par
# ciel.gd selon la meteo : par brouillard epais, le ciel se fond aussi.
var voile_ciel := 0.0

@onready var nappe: MeshInstance3D = $Surface


func _ready() -> void:
	body_entered.connect(_corps_entre)
	body_exited.connect(_corps_sort)


func surface() -> float:
	return global_position.y


func _corps_entre(corps: Node3D) -> void:
	if corps.has_method("entrer_eau"):
		corps.entrer_eau(self)


func _corps_sort(corps: Node3D) -> void:
	if corps.has_method("sortir_eau"):
		corps.sortir_eau(self)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	# La nappe visible (1,6 km de cote) suit la camera, par pas de 4 m (la
	# taille d'une case de sa grille) pour que les vagues ne "glissent" pas :
	# elle parait infinie sans etre geante.
	nappe.global_position.x = snappedf(camera.global_position.x, 4.0)
	nappe.global_position.z = snappedf(camera.global_position.z, 4.0)

	var materiau: ShaderMaterial = nappe.mesh.material
	materiau.set_shader_parameter("clarte", eclairage)
	if ambiance == null:
		return
	# Brouillard : bleu sous l'eau, de plus en plus sombre et epais en
	# descendant ; leger et clair hors de l'eau.
	var env := ambiance.environment
	var profondeur := surface() - camera.global_position.y
	if profondeur > 0.0:
		var t := clampf(profondeur / profondeur_max, 0.0, 1.0)
		env.fog_light_color = couleur_haut.lerp(couleur_fond, t) * eclairage
		env.fog_density = lerpf(densite_haut, densite_fond, t)
		env.fog_sky_affect = 1.0
		env.fog_aerial_perspective = 0.0
	else:
		env.fog_light_color = couleur_air
		env.fog_density = densite_air
		env.fog_sky_affect = voile_ciel
		env.fog_aerial_perspective = perspective_air
