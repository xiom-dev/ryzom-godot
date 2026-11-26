extends MultiMeshInstance3D
class_name Herbe
# Herbe dense qui ondule, sur toute la prairie, dans un cercle autour de la
# camera (son rayon depend du niveau de graphismes : graphismes.gd appelle
# regler()).
#
# Tout le travail est fait par la carte graphique (shaders/herbe.gdshader) :
# ce script fabrique une seule touffe de brins, demande au MultiMesh d'en
# dessiner quelques milliers d'exemplaires, puis se contente de donner au
# shader, a chaque image, la place de la camera, de ce qui marche dans
# l'herbe, le vent et les teintes de la saison. C'est comme une animation
# CSS : on decrit le mouvement une fois, le navigateur le joue tout seul.

@export var terrain: Node3D
@export var joueur: Node3D
@export var oiseau: Node3D
@export var village: Node3D
@export var saisons: Node

const BRINS := 11                        # brins par touffe
# Les blocs des reperes de saut : pas d'herbe qui traverse les marches basses.
const RECTANGLE_SANS_HERBE := Vector4(2.0, -9.0, 26.0, -1.0)
# Hauteur de l'herbe selon la saison : printemps, ete, automne, hiver.
const HAUTEUR_SAISON := [0.9, 1.1, 0.85, 0.5]
# Force du vent selon le temps qu'il fait.
const VENT := {"clair": 0.45, "nuageux": 0.7, "pluie": 1.0, "neige": 0.75, "brouillard": 0.2}

var materiau := ShaderMaterial.new()
var sol: ShaderMaterial                  # le materiau du sol, pour ses teintes
var rayon := 36.0
var pas := 0.5
var vent := 0.45
var hauteur := 1.0
var a_jour := 0.0


func _ready() -> void:
	materiau.shader = preload("res://shaders/herbe.gdshader")
	materiau.set_shader_parameter("hauteurs", terrain.texture_hauteurs)
	materiau.set_shader_parameter("taille_terrain", float(terrain.taille + 1))
	materiau.set_shader_parameter("rectangle_sans_herbe", RECTANGLE_SANS_HERBE)
	var zones := PackedVector4Array()
	zones.resize(8)
	if village != null:
		for i in mini(village.sans_herbe.size(), 8):
			var z: Vector3 = village.sans_herbe[i]
			zones[i] = Vector4(z.x, z.y, z.z, 0.0)
	materiau.set_shader_parameter("sans_herbe", zones)
	sol = terrain.materiau as ShaderMaterial
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _touffe()
	material_override = materiau
	# Pas d'ombre portee par chaque brin (trop cher pour ce que ca montre),
	# mais l'herbe recoit celle des arbres.
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Les touffes sont placees par le shader, loin de leur place "officielle" :
	# une boite immense, pour que Godot ne les croie jamais hors de vue.
	custom_aabb = AABB(Vector3(-2000, -100, -2000), Vector3(4000, 200, 4000))
	if saisons != null:
		hauteur = HAUTEUR_SAISON[saisons.saison_actuelle()]
		vent = VENT.get(saisons.meteo, 0.45)
		saisons.nouvelle_saison.connect(_nouvelle_saison)
	regler(rayon, pas)
	_suivre(1.0)


func regler(nouveau_rayon: float, nouveau_pas: float) -> void:
	# Une grille carree de touffes, de cote 2 x rayon (les coins sont
	# effaces par le shader : il ne garde que le cercle).
	rayon = nouveau_rayon
	pas = nouveau_pas
	var par_cote := ceili(2.0 * rayon / pas)
	var n := par_cote * par_cote
	multimesh.instance_count = n
	# Toutes les touffes avec une place "neutre" (le shader calcule la vraie) :
	# on double un bloc d'une transformation jusqu'a en avoir n.
	var bloc := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0])
	var tout := bloc.duplicate()
	while tout.size() < n * 12:
		tout.append_array(tout)
	tout.resize(n * 12)
	multimesh.buffer = tout
	materiau.set_shader_parameter("pas", pas)
	materiau.set_shader_parameter("par_cote", par_cote)
	materiau.set_shader_parameter("rayon", rayon)


func _nouvelle_saison(saison: int, tout_de_suite: bool) -> void:
	# A la reprise d'une partie : la bonne hauteur d'un coup, sans fondu.
	if tout_de_suite:
		hauteur = HAUTEUR_SAISON[saison]


func touffes() -> int:
	return multimesh.instance_count


func _process(delta: float) -> void:
	_suivre(delta)


func _suivre(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		materiau.set_shader_parameter("centre", camera.global_position)
	# Ce qui couche l'herbe : le perso a pied (0,7 m autour), le dragon pose
	# (3 m). Rayon 0 = personne.
	var pousseurs := PackedVector4Array([Vector4.ZERO, Vector4.ZERO])
	var en_vol: bool = joueur != null and joueur.get("vol")
	if joueur != null and not en_vol:
		var p := joueur.global_position
		pousseurs[0] = Vector4(p.x, p.y, p.z, 0.7)
	if oiseau is Oiseau and (oiseau.est_pose() or oiseau.etat == Oiseau.Etat.MONTE and not en_vol):
		var p := oiseau.global_position
		pousseurs[1] = Vector4(p.x, p.y, p.z, 3.0)
	materiau.set_shader_parameter("pousseurs", pousseurs)
	# Vent et hauteur suivent le temps et la saison, en douceur ; teintes
	# reprises du sol (saisons.gd les fait deja glisser d'une saison a
	# l'autre).
	a_jour -= delta
	if a_jour > 0.0:
		return
	a_jour = 0.25
	if saisons != null:
		var vent_vise: float = VENT.get(saisons.meteo, 0.45)
		var hauteur_visee: float = HAUTEUR_SAISON[saisons.saison_actuelle()]
		vent = move_toward(vent, vent_vise, 0.25 * 0.05)          # ~10 s de fondu
		hauteur = move_toward(hauteur, hauteur_visee, 0.25 / 30.0)  # 30 s, comme les teintes
	materiau.set_shader_parameter("vent_force", vent)
	materiau.set_shader_parameter("hauteur_herbe", hauteur)
	# Le vent tourne lentement au fil de la journee.
	var t := Time.get_ticks_msec() / 1000.0
	materiau.set_shader_parameter("vent_direction", Vector2.from_angle(0.6 + 0.5 * sin(t * 0.01)))
	if sol != null:
		materiau.set_shader_parameter("teinte_1", sol.get_shader_parameter("herbe_teinte_1"))
		materiau.set_shader_parameter("teinte_2", sol.get_shader_parameter("herbe_teinte_2"))


func _touffe() -> ArrayMesh:
	# Une touffe de 11 brins pointus, en 3 segments chacun, pieds serres
	# (20 cm), legerement penches dans tous les sens. UV.x : un nombre propre
	# au brin (pour qu'ils ne frissonnent pas tous ensemble) ; UV.y : 0 au
	# pied, 1 a la pointe (pour la couleur, plus claire en haut).
	var h := RandomNumberGenerator.new()
	h.seed = 31
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in BRINS:
		var base := Vector2.from_angle(h.randf() * TAU) * h.randf_range(0.0, 0.2)
		var cap := h.randf() * TAU
		var largeur_dir := Vector3(cos(cap), 0.0, sin(cap))
		var penche_dir := Vector3(-sin(cap), 0.0, cos(cap)) * (1.0 if h.randf() < 0.5 else -1.0)
		var haut := h.randf_range(0.25, 0.55)
		var penche := h.randf_range(0.08, 0.35)
		var largeur := h.randf_range(0.03, 0.05)
		var propre := h.randf()
		var axe: Array[Vector3] = []
		for k in 4:
			var t := k / 3.0
			axe.append(Vector3(base.x, 0.0, base.y) + Vector3.UP * haut * t + penche_dir * haut * penche * t * t)
		for k in 3:
			var t0 := k / 3.0
			var t1 := (k + 1) / 3.0
			var a := axe[k] - largeur_dir * largeur * (1.0 - t0)
			var c := axe[k] + largeur_dir * largeur * (1.0 - t0)
			var normale := largeur_dir.cross(axe[k + 1] - axe[k]).normalized()
			if normale.y < 0.0:
				normale = -normale
			if k < 2:
				var bb := axe[k + 1] - largeur_dir * largeur * (1.0 - t1)
				var d := axe[k + 1] + largeur_dir * largeur * (1.0 - t1)
				_point(st, a, normale, propre, t0)
				_point(st, c, normale, propre, t0)
				_point(st, d, normale, propre, t1)
				_point(st, a, normale, propre, t0)
				_point(st, d, normale, propre, t1)
				_point(st, bb, normale, propre, t1)
			else:
				_point(st, a, normale, propre, t0)
				_point(st, c, normale, propre, t0)
				_point(st, axe[3], normale, propre, 1.0)
	st.index()
	return st.commit()


func _point(st: SurfaceTool, p: Vector3, normale: Vector3, propre: float, t: float) -> void:
	st.set_normal(normale)
	st.set_uv(Vector2(propre, t))
	st.add_vertex(p)
