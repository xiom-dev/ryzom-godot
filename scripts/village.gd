@tool
extends Node3D
# Petit village lacustre (creation originale) sur la rive est du lagon :
# huttes rondes sur pilotis, reliees a la rive par des pontons, et deux
# moulins a vent dont les ailes tournent. Huttes et moulins sont des modeles
# fabriques par Blender (blender/fabrique.py) ; pilotis et pontons sont
# assembles ici, car leur longueur depend du fond du lagon.

@export var terrain: Node3D
@export var centre_lagon := Vector2(0, -50)
@export var rayon_huttes := 30.0          # distance au centre du lagon
@export var angles_huttes: Array[float] = [-50.0, -20.0, 10.0, 40.0]   # degres
@export var rayon_moulins := 48.0
@export var angles_moulins: Array[float] = [-15.0, 25.0]
@export var vitesse_ailes := 0.8          # radians par seconde

const PLANCHER := 0.2      # dessus du plancher des huttes (l'eau est a -1 m)

# Noms des materiaux (fichiers du dossier materiaux/).
const BOIS := "planches"
const RONDIN := "ecorce"         # pilotis et longerons : troncs bruts

var rotors: Array[Node3D] = []
# Cercles sans herbe (x, z, rayon) : pieds des moulins et bouts des pontons,
# sinon les brins (herbe.gd) traversent le socle et les planches.
var sans_herbe: Array[Vector3] = []
# Hasard des pilotis et des planches, a graine fixe : le meme village a
# chaque lancement.
var hasard := RandomNumberGenerator.new()
var materiaux := {}
var corps: StaticBody3D                   # porte toutes les collisions


func _ready() -> void:
	if terrain == null:
		return
	hasard.seed = 7
	corps = StaticBody3D.new()
	add_child(corps)
	for a in angles_huttes:
		_hutte(deg_to_rad(a))
	for a in angles_moulins:
		_moulin(deg_to_rad(a))


func _process(delta: float) -> void:
	# Les ailes tournent en jeu (pas dans l'editeur).
	if Engine.is_editor_hint():
		return
	for rotor in rotors:
		rotor.rotate_object_local(Vector3(0, 0, 1), vitesse_ailes * delta)


func _sol(p: Vector3) -> float:
	return terrain.hauteur(p.x, p.z)


func _materiau(nom: String) -> Material:
	# Materiaux ranges a part, dans materiaux/ (comme une feuille CSS).
	if not materiaux.has(nom):
		materiaux[nom] = load("res://materiaux/%s.tres" % nom)
	return materiaux[nom]


func _piece(maillage: Mesh, ou: Transform3D) -> void:
	var visuel := MeshInstance3D.new()
	visuel.mesh = maillage
	visuel.transform = ou
	add_child(visuel)


func _collision(forme: Shape3D, ou: Transform3D) -> void:
	# Forme invisible qui arrete le joueur (independante de ce qu'on voit :
	# voir reperes.gd).
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.transform = ou
	corps.add_child(collision)


func _habiller(noeud: Node) -> void:
	# Modele Blender : chaque materiau y est remplace par le fichier du meme
	# nom de materiaux/ (comme une feuille de style appliquee apres coup).
	for visuel: MeshInstance3D in noeud.find_children("*", "MeshInstance3D"):
		for i in visuel.mesh.get_surface_count():
			var nom := visuel.mesh.surface_get_material(i).resource_name
			visuel.set_surface_override_material(i, _materiau(nom))


func _cylindre(haut: float, bas: float, hauteur: float, faces := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = haut
	c.bottom_radius = bas
	c.height = hauteur
	c.radial_segments = faces
	return c


func _poteau(sommet: Vector3) -> void:
	# Rondin du sommet donne jusqu'a 30 cm sous le fond, plus epais en bas
	# et penche de 0 a 3 degres, comme un tronc brut enfonce a la main.
	# Il penche autour de son sommet, qui reste sous le plancher.
	var fond := _sol(sommet) - 0.3
	var longueur := sommet.y - fond
	var a := hasard.randf() * TAU
	var penche := Basis(Vector3(cos(a), 0.0, sin(a)), deg_to_rad(hasard.randf_range(0.0, 3.0)))
	var rondin := _cylindre(0.12, 0.15, longueur, 8)
	rondin.material = _materiau(RONDIN)
	_piece(rondin, Transform3D(penche, sommet - penche.y * longueur / 2.0))


func _hutte(angle: float) -> void:
	var dir := Vector3(cos(angle), 0.0, sin(angle))     # du lagon vers la rive
	var c := Vector3(centre_lagon.x, PLANCHER, centre_lagon.y) + dir * rayon_huttes

	# La hutte (plancher, mur, toit, porte) : modele Blender, centre du
	# dessus du plancher en c, porte (le "devant" -Z du modele) vers la rive.
	var modele: Node3D = load("res://modeles/hutte.glb").instantiate()
	modele.transform = Transform3D(Basis.looking_at(dir), c)
	_habiller(modele)
	add_child(modele)

	# Collisions : plancher rond (3,5 m de rayon, 30 cm d'epaisseur) et mur
	# rond (2,6 m de rayon), les mesures du modele.
	var forme_plancher := CylinderShape3D.new()
	forme_plancher.radius = 3.5
	forme_plancher.height = 0.3
	_collision(forme_plancher, Transform3D(Basis(), c - Vector3.UP * 0.15))
	var forme_mur := CylinderShape3D.new()
	forme_mur.radius = 2.6
	forme_mur.height = 2.6
	_collision(forme_mur, Transform3D(Basis(), c + Vector3.UP * 1.3))

	# 8 pilotis plantes dans le fond, sous la ceinture de rondins du modele.
	for k in 8:
		var a := k * TAU / 8.0
		_poteau(c + Vector3(cos(a), 0.0, sin(a)) * 3.05 - Vector3.UP * 0.3)

	# Ponton du bord du plancher jusqu'a la terre ferme.
	var debut := c + dir * 3.3
	var fin := debut
	for pas in 80:
		fin += dir * 0.5
		if _sol(fin) > -0.05:
			break
	fin += dir * 1.0
	fin.y = maxf(_sol(fin), 0.0) + 0.05
	_ponton(debut, fin)
	sans_herbe.append(Vector3(fin.x - dir.x, fin.z - dir.z, 2.4))


func _ponton(debut: Vector3, fin: Vector3) -> void:
	# Passerelle de "debut" a "fin" (le dessus), 1,6 m de large : des
	# planches posees en travers sur 2 longerons en rondins, chacune un peu
	# de travers, et des poteaux tous les 2,5 m. Toutes les pieces forment
	# un seul maillage (SurfaceTool), comme des images fusionnees en un
	# "sprite" CSS : un seul objet a dessiner au lieu de dizaines.
	var axe := fin - debut
	var longueur := axe.length() + 0.3
	var base := Basis.looking_at(axe)       # -Z vers "fin", +Y vers le haut

	var planches := SurfaceTool.new()
	planches.begin(Mesh.PRIMITIVE_TRIANGLES)
	var planche := BoxMesh.new()
	planche.size = Vector3(1.0, 0.07, 0.24)   # longueur reglee planche par planche
	var nb := int(longueur / 0.27)
	for k in nb:
		var s := -0.15 + (k + 0.5) * longueur / nb      # distance depuis "debut"
		var b := base * Basis(Vector3.UP, hasard.randf_range(-0.035, 0.035)) \
				* Basis.from_scale(Vector3(1.6 + hasard.randf_range(-0.1, 0.06), 1.0, 1.0))
		var decale := Vector3(hasard.randf_range(-0.05, 0.05), -0.035 - hasard.randf_range(0.0, 0.012), -s)
		planches.append_from(planche, 0, Transform3D(b, debut + base * decale))

	var rondins := SurfaceTool.new()
	rondins.begin(Mesh.PRIMITIVE_TRIANGLES)
	var longeron := _cylindre(0.1, 0.1, longueur, 8)
	var couche := base * Basis(Vector3.RIGHT, PI / 2.0)   # axe du cylindre le long du ponton
	for cote in [-0.55, 0.55]:
		rondins.append_from(longeron, 0, Transform3D(couche, (debut + fin) / 2.0 + base * Vector3(cote, -0.17, 0.0)))

	var m := planches.commit()
	rondins.commit(m)                 # 2e "surface" du meme maillage
	m.surface_set_material(0, _materiau(BOIS))
	m.surface_set_material(1, _materiau(RONDIN))
	_piece(m, Transform3D())

	var forme := BoxShape3D.new()
	forme.size = Vector3(1.6, 0.2, longueur)
	_collision(forme, Transform3D(base, (debut + fin) / 2.0 - base.y * 0.1))
	var nb_poteaux := int(axe.length() / 2.5)
	for k in range(1, nb_poteaux + 1):
		var p := debut.lerp(fin, float(k) / (nb_poteaux + 1))
		if _sol(p) < p.y - 0.4:
			_poteau(p - Vector3.UP * 0.2)


func _moulin(angle: float) -> void:
	var p := Vector3(centre_lagon.x, 0.0, centre_lagon.y) + Vector3(cos(angle), 0.0, sin(angle)) * rayon_moulins
	p.y = _sol(p)
	sans_herbe.append(Vector3(p.x, p.z, 1.9))
	# Le moulin regarde vers le lagon ; tout est place par rapport a lui.
	var racine := Transform3D(Basis.looking_at(Vector3(-cos(angle), 0.0, -sin(angle))), p)

	# Tour, porte, fenetres et cabine : modele Blender, l'avant (-Z du
	# modele) vers le lagon.
	var modele: Node3D = load("res://modeles/moulin.glb").instantiate()
	modele.transform = racine
	_habiller(modele)
	add_child(modele)

	# Collisions : la tour, et son socle plus large (1 m de rayon, 45 cm).
	var forme_tour := CylinderShape3D.new()
	forme_tour.radius = 0.75
	forme_tour.height = 12.0
	_collision(forme_tour, racine * Transform3D(Basis(), Vector3(0, 6.0, 0)))
	var forme_socle := CylinderShape3D.new()
	forme_socle.radius = 1.0
	forme_socle.height = 0.5
	_collision(forme_socle, racine * Transform3D(Basis(), Vector3(0, 0.2, 0)))

	# Le rotor est un noeud a part : c'est lui qu'on fait tourner, et les
	# ailes (modele Blender a part) tournent avec lui.
	var rotor := Node3D.new()
	rotor.transform = racine * Transform3D(Basis(), Vector3(0, 12.2, -1.1))
	add_child(rotor)
	rotors.append(rotor)
	var ailes: Node3D = load("res://modeles/moulin_ailes.glb").instantiate()
	_habiller(ailes)
	for visuel: MeshInstance3D in ailes.find_children("*", "MeshInstance3D"):
		# Piece qui bouge : "dynamique" pour la lumiere qui rebondit, sinon
		# elle laisserait une trace la ou elle etait.
		visuel.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	rotor.add_child(ailes)
