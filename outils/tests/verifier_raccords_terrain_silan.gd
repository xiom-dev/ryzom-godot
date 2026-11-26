extends SceneTree
# Les triangles importes et les collisions doivent garder les bords conformes.
var echecs := 0

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modeles/silan/terrain.gltf"))
	var binaire := FileAccess.get_file_as_bytes("res://modeles/silan/terrain.bin")
	var donnees: Dictionary
	for mesh: Dictionary in doc.meshes:
		if mesh.name == "74_cm.zonel":
			donnees = mesh
	verifier(not donnees.is_empty(),"Zone du camp absente")
	var source: Dictionary = donnees.primitives[0].attributes
	var position: Dictionary = doc.accessors[source.POSITION]
	var vue_position: Dictionary = doc.bufferViews[position.bufferView]
	var uv: Dictionary = doc.accessors[source.TEXCOORD_0]
	var vue_uv: Dictionary = doc.bufferViews[uv.bufferView]
	var positions := PackedVector3Array()
	var texcoords := PackedVector2Array()
	for i in int(position.count):
		var p: int = vue_position.byteOffset + i*12
		var u: int = vue_uv.byteOffset + i*8
		positions.append(Vector3(binaire.decode_float(p),binaire.decode_float(p+4),binaire.decode_float(p+8)))
		texcoords.append(Vector2(binaire.decode_float(u),binaire.decode_float(u+4)))
	var terrain: Node3D = load("res://modeles/silan/terrain.gltf").instantiate()
	terrain.set_script(load("res://scripts/terrain_silan.gd"))
	root.add_child(terrain)
	await physics_frame
	var zone := terrain.get_node("74_cm") as MeshInstance3D
	var arrays := zone.mesh.surface_get_arrays(0)
	var import_uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var import_pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var par_uv := {}
	for i in import_uv.size():
		par_uv[import_uv[i]] = import_pos[i]
	var ecart := 0.0
	for i in positions.size():
		verifier(par_uv.has(texcoords[i]),"Un UV du raccord a ete modifie a l'import")
		if par_uv.has(texcoords[i]):
			ecart = maxf(ecart,positions[i].distance_to(par_uv[texcoords[i]]))
	verifier(ecart == 0.0,"La compression a rouvert un raccord a l'import : " + str(ecart))
	var rayons := 0
	for bord: Array in donnees.extras.raccords_silan.bords_subdivises:
		if int(bord[0]) not in [25,39]:
			continue
		var sommets: Array = bord[2]
		for i in sommets.size()-1:
			var a := positions[int(sommets[i])]
			var b := positions[int(sommets[i+1])]
			var transversale := Vector3(b.z-a.z,0,a.x-b.x).normalized()
			for fraction in [0.25,0.5,0.75]:
				for marge in [-0.01,-0.001,0.0,0.001,0.01]:
					var p: Vector3 = a.lerp(b,fraction) + transversale*marge
					verifier(is_finite(terrain.hauteur(p.x,p.z)),"Trou de collision au raccord : " + str(p))
					rayons += 1
	print("ESSAI RACCORDS TERRAIN : ",positions.size()," positions importees exactes dans 74_cm, ",rayons," rayons autour des fentes signalees ; ",echecs," echecs")
	terrain.queue_free()
	await process_frame
	quit(echecs)
