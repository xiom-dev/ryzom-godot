extends Node3D
# Le forage, dans l'esprit de Ryzom : on ecoute le sol avec un pic, des
# veines de matiere sortent de terre, on les extrait a genoux.
#
#   4 Prospecter : un coup de pic dans le sol (coute de la concentration).
#                  Devant soi, jusqu'a 16 m, des veines sortent de terre
#                  selon le terrain : ambre (et parfois seve figee) sur le
#                  plateau, ocre (et parfois cristal) dans les collines,
#                  nacre sur la greve. Rien dans l'eau ni au village.
#                  Le sol fouille se fatigue : prospecter au meme endroit
#                  donne de moins en moins ; il se repose en 3 minutes.
#   E            : pres d'une veine, l'extraire (combat.gd) : un coup toutes
#                  les 2 s, chacun coute de la concentration et rapporte 1
#                  ou 2 morceaux.
#   5 Apaiser    : chaque coup fait monter la tension de la veine ; a 100 %
#                  elle eclate et blesse le foreur. Apaiser (seve) la fait
#                  redescendre. Les veines riches donnent plus mais
#                  s'echauffent plus vite.
# Une veine ouverte se referme au bout d'une minute, videe ou non.
# Chaque veine a une qualite (QUALITES selon le terrain, plus pour une
# veine riche ou une matiere rare) ; les morceaux extraits la gardent, au
# plus le plafond du foreur (competences.gd). La competence Forage donne
# aussi, parfois, une veine de plus.
# Les saisons (saisons.gd) changent la chance d'une matiere rare ou d'une
# veine riche et la duree des veines ; le mauvais temps ajoute de la qualite.

@export var terrain: Node3D
@export var portee := 16.0               # distance max des veines trouvees
@export var repos_du_sol := 180.0        # secondes avant qu'un coin fouille se repose
@export var veines_max := 6              # au-dela, les plus vieilles se referment
@export var saisons: Node                # saisons.gd (facultatif)

# Matiere courante, matiere rare (une fois sur cinq), veines trouvees au plus.
const TERRAINS := {
	"plateau": ["Ambre de racine", "Sève figée", 3],
	"collines": ["Ocre des collines", "Cristal de colline", 3],
	"greve": ["Nacre de grève", "Nacre de grève", 2],
}
# Qualite des veines : de, a (tirage uniforme) ; +15 riche, +10 rare.
const QUALITES := {"plateau": [10, 40], "collines": [25, 60], "greve": [15, 45]}
const VILLAGE := Vector2(40, -50)
const DUREE := 60.0                      # vie d'une veine ouverte, en secondes

var veines: Array = []                   # les veines ouvertes (Veine)
var fouilles: Array[Dictionary] = []     # coins prospectes : {position, reste}
var hasard := RandomNumberGenerator.new()
var maillage: ArrayMesh                  # veine.glb, materiaux remplaces
var materiaux_eclat := {}                # matiere -> materiau teinte
var trouvees := 0                        # veines ouvertes par le dernier coup de pic


func _ready() -> void:
	hasard.randomize()
	var scene: Node = load("res://modeles/veine.glb").instantiate()
	var visuel: MeshInstance3D = scene.find_children("*", "MeshInstance3D")[0]
	maillage = visuel.mesh.duplicate()
	scene.free()


func _process(delta: float) -> void:
	for f in fouilles:
		f["reste"] -= delta
	fouilles = fouilles.filter(func(f: Dictionary) -> bool: return f["reste"] > 0.0)
	veines = veines.filter(func(v) -> bool: return is_instance_valid(v) and not v.finie)


func terrain_de(p: Vector3) -> String:
	# Le genre de sol sous un point : "plateau", "collines", "greve", ou ""
	# la ou on ne fore pas (eau, lagon, village, reperes de saut).
	var plat := Vector2(p.x, p.z)
	var h: float = terrain.hauteur(p.x, p.z)
	if h < -0.75 or plat.distance_to(terrain.centre_lagon) < terrain.rayon_bord + 3.0 \
			or plat.distance_to(VILLAGE) < 24.0 \
			or (p.x > -88.0 and p.x < 28.0 and p.z > -11.0 and p.z < 4.0):
		return ""
	if h < -0.05:
		return "greve"
	if h > 1.5:
		return "collines"
	return "plateau"


func prospecter(depuis: Vector3, devant: Vector3, chance_en_plus := 0.0) -> String:
	# Le coup de pic : ouvre des veines devant le joueur et rend le message
	# a afficher ; "trouvees" dit combien. chance_en_plus : la chance d'une
	# veine de plus (competence Forage).
	trouvees = 0
	if terrain_de(depuis) == "":
		return "Le sol ne répond pas ici."
	var fatigue := 0
	for f in fouilles:
		if f["position"].distance_to(depuis) < 15.0:
			fatigue += 1
	fouilles.append({"position": depuis, "reste": repos_du_sol})
	var s: Dictionary = saisons.forage() if saisons != null \
			else {"rare": 0.2, "riche": 0.2, "duree": DUREE, "qualite": 0}
	var au_plus: int = TERRAINS[terrain_de(depuis)][2]
	var nombre := hasard.randi_range(1, au_plus) - fatigue
	if nombre > 0 and hasard.randf() < chance_en_plus:
		nombre += 1
	for i in maxi(nombre, 0):
		var p := _point(depuis, devant)
		if p == Vector3.INF:
			continue
		var sol := terrain_de(p)
		var t: Array = TERRAINS[sol]
		var rare: bool = t[1] != t[0] and hasard.randf() < s["rare"]
		var riche: bool = hasard.randf() < s["riche"]
		var q: Array = QUALITES[sol]
		var qualite: int = hasard.randi_range(q[0], q[1]) + (15 if riche else 0) + (10 if rare else 0) + s["qualite"]
		_ouvrir(t[1] if rare else t[0], riche, p, qualite, s["duree"])
		trouvees += 1
	if trouvees == 0:
		return "Rien… ce coin est épuisé, va plus loin." if fatigue > 0 else "Rien cette fois. Essaie un peu plus loin."
	if trouvees == 1:
		return "Une veine sort de terre."
	return "%d veines sortent de terre." % trouvees


func veine_proche(p: Vector3, distance: float):
	# La veine ouverte la plus proche, ou null.
	var meilleure = null
	var d_min := distance
	for v in veines:
		var d: float = Vector2(v.global_position.x - p.x, v.global_position.z - p.z).length()
		if d < d_min:
			d_min = d
			meilleure = v
	return meilleure


func _point(depuis: Vector3, devant: Vector3) -> Vector3:
	# Un endroit forable devant le joueur (cone de 110 degres), loin des
	# autres veines, et ou rien n'est pose (arbre, rocher, hutte).
	var cap := atan2(devant.x, devant.z)
	var espace := get_world_3d().direct_space_state
	for essai in 25:
		var a := cap + deg_to_rad(hasard.randf_range(-55.0, 55.0))
		var p := depuis + Vector3(sin(a), 0.0, cos(a)) * hasard.randf_range(4.0, portee)
		if terrain_de(p) == "":
			continue
		var libre := true
		for v in veines:
			if v.global_position.distance_to(p) < 3.0:
				libre = false
		if not libre:
			continue
		p.y = terrain.hauteur(p.x, p.z)
		var rayon := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30.0, p + Vector3.DOWN)
		var touche := espace.intersect_ray(rayon)
		if not touche.is_empty() and touche.collider != terrain:
			continue
		return p
	return Vector3.INF


func _ouvrir(matiere: String, riche: bool, p: Vector3, qualite := 20, duree := DUREE) -> void:
	if veines.size() >= veines_max:
		veines.pop_front().refermer()
	var v := Veine.new()
	v.matiere = matiere
	v.couleur = Sac.OBJETS[matiere]["couleur"]
	v.riche = riche
	v.qualite = qualite
	v.reste = hasard.randi_range(9, 13) if riche else hasard.randi_range(4, 6)
	v.duree = duree
	v.duree_totale = duree
	v.maillage = _maillage(matiere, v.couleur)
	add_child(v)
	v.global_position = p + Vector3.DOWN * 0.04
	v.rotation.y = hasard.randf() * TAU
	if riche:
		v.scale = Vector3.ONE * 1.3
	veines.append(v)


func _maillage(matiere: String, couleur: Color) -> ArrayMesh:
	# Une copie du modele par matiere : la motte garde sa terre, les
	# eclats prennent la couleur de la matiere et luisent un peu.
	if not materiaux_eclat.has(matiere):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = couleur
		m.roughness = 0.3
		m.emission_enabled = true
		m.emission = couleur
		m.emission_energy_multiplier = 0.5
		m.rim_enabled = true
		m.rim = 0.4
		var copie: ArrayMesh = maillage.duplicate()
		for i in copie.get_surface_count():
			var nom := copie.surface_get_material(i).resource_name
			copie.surface_set_material(i, m if nom == "eclat" else load("res://materiaux/%s.tres" % nom))
		materiaux_eclat[matiere] = copie
	return materiaux_eclat[matiere]


# Une veine ouverte : son modele qui sort de terre, une colonne de
# poussieres lumineuses (on la voit de loin), son nom, et ce qu'il reste
# a extraire.
class Veine extends Node3D:
	var matiere: String
	var couleur: Color
	var riche := false
	var qualite := 20
	var reste := 5
	var depart := 5                      # morceaux au depart
	var tension := 0.0                   # 0 a 100 : a 100, la veine eclate
	var duree := 60.0                    # secondes avant de se refermer
	var duree_totale := 60.0             # duree a l'ouverture (barre de l'interface)
	var finie := false                   # videe, refermee ou eclatee
	var maillage: Mesh
	var modele: MeshInstance3D
	var lueur: OmniLight3D
	var poussieres: GPUParticles3D
	var etiquette: Label3D
	var temps := 0.0

	func _ready() -> void:
		depart = reste
		modele = MeshInstance3D.new()
		modele.mesh = maillage
		modele.position.y = -0.9
		add_child(modele)
		# Elle sort de terre en une seconde, avec un petit rebond.
		var sortie := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		sortie.tween_property(modele, "position:y", 0.0, 1.0)
		lueur = OmniLight3D.new()
		lueur.light_color = couleur
		lueur.light_energy = 0.8
		lueur.omni_range = 4.0
		lueur.position.y = 0.8
		add_child(lueur)
		poussieres = _poussieres(20, 2.4, 0.35, Vector2(0.4, 0.9))
		add_child(poussieres)
		etiquette = Label3D.new()
		etiquette.text = matiere + "\nqualité %d" % qualite + ("  ·  veine riche" if riche else "")
		etiquette.font_size = 40
		etiquette.outline_size = 10
		etiquette.modulate = couleur.lightened(0.35)
		etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		etiquette.position.y = 1.7
		etiquette.visibility_range_end = 35.0
		add_child(etiquette)

	func _process(delta: float) -> void:
		temps += delta
		if finie:
			return
		duree -= delta
		if duree <= 0.0:
			refermer()
			return
		# Plus la tension monte, plus la lueur bat vite et fort, et plus
		# les eclats tremblent.
		var t := tension / 100.0
		lueur.light_energy = 0.6 + 2.0 * t * (0.5 + 0.5 * sin(temps * (3.0 + 12.0 * t)))
		var tremble := maxf(0.0, t - 0.6) * 0.06
		modele.position.x = randf_range(-tremble, tremble)
		modele.position.z = randf_range(-tremble, tremble)

	func coup(hasard: RandomNumberGenerator, calme := 1.0) -> int:
		# Un coup de pic : rend le nombre de morceaux arraches, ou -1 si
		# la veine eclate. "calme" < 1 : un meilleur pic la fait moins
		# chauffer.
		tension += (hasard.randf_range(14.0, 26.0) if riche else hasard.randf_range(10.0, 20.0)) * calme
		if tension >= 100.0:
			eclater()
			return -1
		var n := mini(reste, hasard.randi_range(1, 2))
		reste -= n
		# Elle s'enfonce a mesure qu'on la vide.
		modele.scale = Vector3.ONE * (0.55 + 0.45 * float(reste) / depart)
		if reste <= 0:
			refermer()
		return n

	func apaiser(points := 40.0) -> void:
		# 40 d'ordinaire, 65 avec la brique Apaisement profond (gestes.gd).
		tension = maxf(0.0, tension - points)

	func eclater() -> void:
		# Un eclair de sa couleur, une gerbe de poussieres, et elle retombe.
		finie = true
		lueur.light_energy = 8.0
		lueur.omni_range = 7.0
		var gerbe := _poussieres(60, 1.2, 0.5, Vector2(3.0, 6.0))
		gerbe.one_shot = true
		gerbe.explosiveness = 1.0
		add_child(gerbe)
		_disparaitre(0.3)

	func refermer() -> void:
		finie = true
		_disparaitre(0.0)

	func _disparaitre(attente: float) -> void:
		poussieres.emitting = false
		etiquette.visible = false
		var fin := create_tween()
		fin.tween_interval(attente)
		fin.tween_property(modele, "position:y", -1.0, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fin.parallel().tween_property(lueur, "light_energy", 0.0, 1.4)
		fin.tween_interval(1.0)
		fin.tween_callback(queue_free)

	func _poussieres(nombre: int, vie: float, rayon: float, vitesse: Vector2) -> GPUParticles3D:
		# Des points de lumiere qui montent du sol (ronds et doux : une
		# petite texture en degrade radial).
		var p := GPUParticles3D.new()
		p.amount = nombre
		p.lifetime = vie
		p.position.y = 0.3
		var proc := ParticleProcessMaterial.new()
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		proc.emission_sphere_radius = rayon
		proc.direction = Vector3.UP
		proc.spread = 25.0
		proc.initial_velocity_min = vitesse.x
		proc.initial_velocity_max = vitesse.y
		proc.gravity = Vector3(0, 0.2, 0)
		proc.damping_min = 0.5
		proc.damping_max = 1.0
		proc.scale_min = 0.6
		proc.scale_max = 1.2
		var fondu := Gradient.new()
		fondu.set_color(0, Color(couleur, 0.0))
		fondu.set_color(1, Color(couleur, 0.0))
		fondu.add_point(0.2, Color(couleur.lightened(0.3), 1.0))
		var rampe := GradientTexture1D.new()
		rampe.gradient = fondu
		proc.color_ramp = rampe
		p.process_material = proc
		var point := QuadMesh.new()
		point.size = Vector2(0.09, 0.09)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		var rond := Gradient.new()
		rond.set_color(0, Color(1, 1, 1, 1))
		rond.set_color(1, Color(1, 1, 1, 0))
		var tache := GradientTexture2D.new()
		tache.gradient = rond
		tache.fill = GradientTexture2D.FILL_RADIAL
		tache.fill_from = Vector2(0.5, 0.5)
		tache.fill_to = Vector2(1.0, 0.5)
		tache.width = 32
		tache.height = 32
		m.albedo_texture = tache
		point.material = m
		p.draw_pass_1 = point
		return p
