extends Node3D
# Relief natif de Silan. Les collisions sont separees du decor pour que
# les requetes de hauteur ne rencontrent ni toit ni feuillage.

var minimum := Vector3.ZERO
var maximum := Vector3.ZERO
var charge := false

func _ready() -> void:
	var terrain := self
	var premier := true
	for noeud in terrain.find_children("*", "MeshInstance3D", true, false):
		var m := noeud as MeshInstance3D
		var boite: AABB = m.transform * m.get_aabb()
		minimum = boite.position if premier else minimum.min(boite.position)
		maximum = boite.end if premier else maximum.max(boite.end)
		premier = false
		m.create_trimesh_collision()
		for body in m.find_children("*", "StaticBody3D", true, false):
			body.collision_layer = 5
	charge = true

func hauteur(x: float, z: float) -> float:
	var requete := PhysicsRayQueryParameters3D.create(
			Vector3(x, 1000, z), Vector3(x, -200, z), 4)
	var contact := get_world_3d().direct_space_state.intersect_ray(requete)
	return contact.position.y if not contact.is_empty() else NAN
