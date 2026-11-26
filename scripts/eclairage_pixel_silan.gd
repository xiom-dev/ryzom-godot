extends RefCounted
# Essai 3 du banc d'essai (Winch Gate) : eclairage par sommet, comme les
# objets de Ryzom aujourd'hui, ou par pixel, comme Godot par defaut.
# La bascule change le mode d'ombrage de tous les materiaux standards de la
# scene (les materiaux sans eclairage et les shaders maison ne changent pas).
var par_pixel := true
var originaux := {}

func appliquer(racine: Node, valeur: bool, autres: Array = []) -> int:
	par_pixel = valeur
	var nombre := 0
	for materiau in _materiaux(racine, autres):
		var m := materiau as BaseMaterial3D
		if m == null or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			continue
		if not originaux.has(m):
			originaux[m] = m.shading_mode
		if par_pixel:
			m.shading_mode = originaux[m]
		else:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		nombre += 1
	if par_pixel:
		originaux.clear()
	return nombre

func _materiaux(racine: Node, autres: Array) -> Array:
	var vus := {}
	for m in autres:
		if m != null:
			vus[m] = true
	for noeud in racine.find_children("*", "GeometryInstance3D", true, false):
		var geo := noeud as GeometryInstance3D
		if geo.material_override != null:
			vus[geo.material_override] = true
		var mesh: Mesh = null
		if geo is MeshInstance3D:
			mesh = (geo as MeshInstance3D).mesh
			for i in (geo as MeshInstance3D).get_surface_override_material_count():
				var o := (geo as MeshInstance3D).get_surface_override_material(i)
				if o != null:
					vus[o] = true
		elif geo is MultiMeshInstance3D and (geo as MultiMeshInstance3D).multimesh != null:
			mesh = (geo as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				var s := mesh.surface_get_material(i)
				if s != null:
					vus[s] = true
	return vus.keys()
