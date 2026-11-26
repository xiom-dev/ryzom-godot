extends Eau
# Volume et surface suivent le polygone du CWaterShape original.
# Le rendu Godot est une adaptation ; pas encore les reflets NeL.
var polygone := PackedVector2Array()

func _enter_tree() -> void:
	var forme := CollisionPolygon3D.new()
	forme.polygon = polygone
	forme.depth = 80.0
	forme.rotation.x = PI / 2.0
	forme.position.y = -40.0
	add_child(forme)
	var indices := Geometry2D.triangulate_polygon(polygone)
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	var uv := PackedVector2Array()
	for p in polygone:
		sommets.append(Vector3(p.x,0,p.y))
		normales.append(Vector3.UP)
		uv.append(p / 20.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = sommets
	arrays[Mesh.ARRAY_NORMAL] = normales
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/eau_silan.gdshader")
	mesh.surface_set_material(0,mat)
	var surface_visuelle := MeshInstance3D.new()
	surface_visuelle.name = "Surface"
	surface_visuelle.mesh = mesh
	surface_visuelle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface_visuelle)
	# Le parent utilise le nom Surface uniquement dans son ancien _process,
	# remplace ici. Ses signaux d'entree/sortie pilotent la nage du joueur.

func _process(_delta: float) -> void:
	pass
