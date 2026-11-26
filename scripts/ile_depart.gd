extends Node3D
const ECLAIRAGE := preload("res://scripts/eclairage_village_silan.gd")
var eclairage := ECLAIRAGE.new()
const REFLETS := preload("res://scripts/reflets_camp_silan.gd")
var reflets := REFLETS.new("res://donnees/silan/reflets_village.json")
const PROFIL := preload("res://scripts/textures_personnalisees_silan.gd")
var profil := PROFIL.new()

# Le glTF est instancie dans ile_depart.tscn, aussi visible dans l'editeur.
# On ajoute les collisions triangulees une fois en jeu.
func _ready() -> void:
	for noeud in find_children("*", "MeshInstance3D", true, false):
		var maillage := noeud as MeshInstance3D
		if maillage.mesh != null:
			maillage.create_trimesh_collision()
	eclairage.appliquer(self)
	reflets.appliquer(self,"res://modeles/silan/ge_newbieland_starting_village.gltf")
	profil.appliquer(self,eclairage.materiaux.values())

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		reflets.activer(not reflets.actif)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		profil.activer(not profil.actif)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F7:
		eclairage.activer(not eclairage.actif)
		get_viewport().set_input_as_handled()
