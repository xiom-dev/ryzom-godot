extends Node3D
# Cadrer les triangles de chaque surface sans changer le village.
var surfaces: Array[Dictionary] = []
var indice := 0

func _ready() -> void:
	for surface: Dictionary in $IleDepart.reflets.surfaces:
		var mesh: MeshInstance3D = surface.mesh
		var tableaux := mesh.mesh.surface_get_arrays(surface.indice)
		var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
		if sommets.is_empty():
			continue
		var limites := AABB()
		var premier := true
		# Les surfaces partagent tous les sommets du village dans le glTF.
		# Seuls les indices de cette surface donnent ses dimensions reelles.
		for i in (indices if not indices.is_empty() else range(sommets.size())):
			var point := mesh.to_global(sommets[i])
			limites = AABB(point, Vector3.ZERO) if premier else limites.expand(point)
			premier = false
		surfaces.append({"nom": surface.original.resource_name, "limites": limites})
	surfaces.sort_custom(func(a, b): return a.nom < b.nom)
	if surfaces.size() != 8:
		$Aide/Texte.text = "Inspection des reflets indisponible : huit surfaces attendues."
		push_error("Inspection reflets village : %d surfaces au lieu de 8" % surfaces.size())
		return
	selectionner(0)
	print("INSPECTION REFLETS VILLAGE : 8 surfaces, cadrage sur les triangles utilises")

func selectionner(numero: int) -> void:
	if surfaces.is_empty():
		return
	indice = posmod(numero, surfaces.size())
	$Vue.cadrer_limites(surfaces[indice].limites)
	_aide()

func _aide() -> void:
	var reflets := "actifs" if $IleDepart.reflets.actif else "désactivés"
	var lumiere := "lightmaps" if $IleDepart.eclairage.actif else "dynamique"
	var profil := "HD créatives" if $IleDepart.profil.actif else "d’origine"
	$Aide/Texte.text = ("Reflets du village — surface %d / %d : %s\n" % [indice + 1, surfaces.size(), surfaces[indice].nom]
			+ "1 à 8 ou flèches : choisir · R : recadrer\n"
			+ "Clic + souris : tourner · Molette : zoom\n"
			+ "F6 : reflets %s · F7 : éclairage %s · F8 : textures %s\n" % [reflets, lumiere, profil]
			+ "Comparer avec F6 et tourner autour des surfaces du village.\n"
			+ "Assets Ryzom : Winch Gate Properties — CC BY-SA")

func _input(event: InputEvent) -> void:
	if surfaces.size() != 8 or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_8:
		selectionner(event.keycode - KEY_1)
	else:
		match event.keycode:
			KEY_LEFT:
				selectionner(indice - 1)
			KEY_RIGHT:
				selectionner(indice + 1)
			KEY_F6, KEY_F7, KEY_F8:
				$IleDepart._unhandled_input(event)
				_aide()
			_:
				return
	get_viewport().set_input_as_handled()
