extends Node3D
# Les objets declares par les primitives sont separes des groupes .ig.
# Le catalogue donne le modele ; le placement conserve sa source XML.

signal chargement_termine
const REFLETS := preload("res://scripts/reflets_camp_silan.gd")
var reflets := REFLETS.new()
var origine_nel := Vector3.ZERO
var terrain: Node3D
var instances_chargees := 0
var problemes: Array[String] = []
var catalogue: Dictionary = {}
var placements: Array = []

func _ready() -> void:
	if catalogue.is_empty():
		var fichier := "res://donnees/silan/placements_camp.json"
		if not FileAccess.file_exists(fichier):
			chargement_termine.emit()
			return
		var document = JSON.parse_string(FileAccess.get_file_as_string(fichier))
		var c = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/catalogue_camp.json"))
		if not document is Dictionary or not c is Dictionary:
			_erreur("Donnees du camp illisibles")
			chargement_termine.emit()
			return
		if document.get("version") != 1 or c.get("version") != 1:
			_erreur("Version du catalogue ou des placements non prise en charge")
			chargement_termine.emit()
			return
		catalogue = c
		placements = document.get("placements", [])
	await get_tree().physics_frame
	await get_tree().physics_frame
	var identifiants := {}
	for placement: Dictionary in placements:
		var ident: String = placement.get("id", "")
		if ident.is_empty() or identifiants.has(ident):
			_erreur("Placement sans identifiant unique : " + ident)
			continue
		identifiants[ident] = true
		var modele: String = placement.get("modele", "")
		var description: Dictionary = catalogue.get("modeles", {}).get(modele, {})
		if description.get("etat") != "converti":
			_erreur("Modele de camp non converti : " + modele)
			continue
		var chemin: String = description.get("scene", "")
		var ressource = load(chemin)
		if not ressource is PackedScene:
			_erreur("Scene du camp absente : " + chemin)
			continue
		var position_nel: Array = placement.get("position_nel", [])
		var echelle: Array = placement.get("echelle_nel", [1.0,1.0,1.0])
		if not _triplet(position_nel) or not _triplet(echelle):
			_erreur("Coordonnees invalides : " + ident)
			continue
		var p := Vector3(position_nel[0],position_nel[1],position_nel[2]) - origine_nel
		p = Vector3(p.x,p.z,-p.y)
		if placement.get("poser_sur_sol", false):
			if terrain == null:
				_erreur("Terrain absent : " + ident)
				continue
			var hauteur: float = terrain.hauteur(p.x,p.z)
			if not is_finite(hauteur):
				_erreur("Objet hors du relief : " + ident)
				continue
			p.y = hauteur
		var angle := float(placement.get("rotation_z_nel", 0.0))
		if not is_finite(angle):
			_erreur("Rotation invalide : " + ident)
			continue
		if echelle[0] <= 0 or echelle[1] <= 0 or echelle[2] <= 0:
			_erreur("Echelle invalide : " + ident)
			continue
		var instance: Node3D = ressource.instantiate()
		instance.name = "Camp_" + ident
		# Le Z NeL devient le Y Godot ; ne pas inverser l'angle.
		instance.transform = Transform3D(Basis(Vector3.UP,angle).scaled_local(
				Vector3(echelle[0],echelle[2],echelle[1])),p)
		instance.set_meta("source_placement", placement.get("source", {}))
		add_child(instance)
		reflets.appliquer(instance,chemin)
		if placement.get("collision_active", true):
			for m in instance.find_children("*", "MeshInstance3D", true, false):
				m.create_trimesh_collision()
			if instance is MeshInstance3D:
				instance.create_trimesh_collision()
		instances_chargees += 1
	print("SILAN CAMP : %d objets charges, %d problemes" % [instances_chargees,problemes.size()])
	chargement_termine.emit()

func _triplet(valeurs: Array) -> bool:
	return valeurs.size() == 3 and valeurs.all(func(x): return (x is float or x is int) and is_finite(float(x)))

func _erreur(texte: String) -> void:
	problemes.append(texte)
	push_warning(texte)
