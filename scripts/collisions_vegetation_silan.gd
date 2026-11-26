extends RefCounted
# Obstacles lateraux PACS, independants du feuillage et du LOD visuel.
const MANIFESTE := "res://donnees/silan/collisions_vegetation.json"
const SEGMENTS := 64
# Couche 1 : joueur/camera ; couche 4 : controle des troncs. Le relief
# interroge uniquement la couche 3, donc ne rencontre jamais ces obstacles.
const COUCHE := 1 | 8
var configuration: Dictionary = {}
var formes := {}
var corps: Array[StaticBody3D] = []
var problemes: Array[String] = []
var charge := false

func charger() -> bool:
	if charge:
		return not configuration.is_empty()
	charge = true
	if not FileAccess.file_exists(MANIFESTE):
		_erreur("Collisions vegetales absentes : lancer outils/preparer_collisions_vegetation_silan.py --convertir")
		return false
	var document = JSON.parse_string(FileAccess.get_file_as_string(MANIFESTE))
	if not document is Dictionary or document.get("version") != 1:
		_erreur("Manifeste des collisions vegetales invalide")
		return false
	if FileAccess.get_sha256(document.source_monde) != document.sha256_monde:
		_erreur("Collisions vegetales obsoletes : refaire leur preparation")
		return false
	configuration = document
	return true

func ajouter(racine: Node3D, modele: String, pose: Transform3D) -> int:
	if not charger() or not configuration.modeles.has(modele):
		return 0
	var params: Dictionary = configuration.modeles[modele]
	if params.primitives.is_empty():
		return 0
	var body := StaticBody3D.new()
	body.name = "Tronc_%d" % corps.size()
	body.collision_layer = COUCHE
	body.collision_mask = 0
	body.transform = pose
	body.set_meta("modele_nel", modele)
	body.set_meta("source_pacs", params.source)
	for i in params.primitives.size():
		var p: Dictionary = params.primitives[i]
		var cle := "%s:%d" % [modele,i]
		if not formes.has(cle):
			formes[cle] = _forme(p)
		var collision := CollisionShape3D.new()
		collision.shape = formes[cle]
		var position_nel: Array = p.position_nel
		# PACS reference le pied du volume ; le maillage est construit
		# de y=0 a y=hauteur, sans disque au-dessus ni en dessous.
		collision.position = Vector3(position_nel[0],position_nel[2],-position_nel[1])
		collision.rotation.y = p.orientation_nel
		body.add_child(collision)
	racine.add_child(body)
	if corps.is_empty():
		racine.tree_exiting.connect(_vider,CONNECT_ONE_SHOT)
	corps.append(body)
	return 1

func _forme(p: Dictionary) -> ConcavePolygonShape3D:
	var contour := PackedVector3Array()
	if p.type == "cylindre_ouvert":
		var rayon: float = p.longueurs[0]
		for i in SEGMENTS:
			var a := TAU * i / SEGMENTS
			contour.append(Vector3(cos(a)*rayon,0,sin(a)*rayon))
	else:
		var x: float = p.longueurs[0] / 2.0
		var z: float = p.longueurs[1] / 2.0
		contour = PackedVector3Array([Vector3(-x,0,-z),Vector3(x,0,-z),Vector3(x,0,z),Vector3(-x,0,z)])
	var faces := PackedVector3Array()
	for i in contour.size():
		var a := contour[i]
		var b := contour[(i+1) % contour.size()]
		var haut := Vector3(0,p.hauteur,0)
		faces.append_array(PackedVector3Array([a,a+haut,b,b,a+haut,b+haut]))
	var forme := ConcavePolygonShape3D.new()
	forme.backface_collision = true
	forme.set_faces(faces)
	return forme

func _vider() -> void:
	corps.clear()
	formes.clear()

func _erreur(texte: String) -> void:
	problemes.append(texte)
	push_warning(texte)
