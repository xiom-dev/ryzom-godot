extends Camera3D
# Vue d'inspection du premier asset de Silan. Cadrage aux dimensions reelles.

var centre := Vector3.ZERO
var rayon := 1.0
var distance := 1.0
var cap := 0.0
var elevation := 0.0


func _ready() -> void:
	cadrer(get_node("../IleDepart"))


func cadrer(racine: Node3D) -> void:
	var limites := AABB()
	var premier := true
	for noeud in racine.find_children("*", "MeshInstance3D", true, false):
		var maillage := noeud as MeshInstance3D
		if maillage.mesh == null:
			continue
		var boite: AABB = maillage.global_transform * maillage.get_aabb()
		limites = boite if premier else limites.merge(boite)
		premier = false
	cadrer_limites(limites)


func cadrer_limites(limites: AABB) -> void:
	centre = limites.get_center()
	rayon = maxf(limites.size.length() * 0.5, 1.0)
	_reinitialiser()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (
			Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
		cap -= event.relative.x * 0.005
		elevation = clampf(elevation + event.relative.y * 0.005, 0.03, PI * 0.48)
		_actualiser()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(rayon * 0.1, distance / 1.12)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(rayon * 8.0, distance * 1.12)
		_actualiser()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_R:
		_reinitialiser()


func _reinitialiser() -> void:
	cap = 0.35
	elevation = 0.5
	var format_vue := get_viewport().get_visible_rect().size.aspect()
	var demi_angle := atan(tan(deg_to_rad(fov) * 0.5) * minf(format_vue, 1.0))
	distance = rayon / sin(demi_angle) * 1.1
	_actualiser()


func _actualiser() -> void:
	global_position = centre + Vector3(sin(cap) * cos(elevation),
			sin(elevation), cos(cap) * cos(elevation)) * distance
	look_at(centre)
