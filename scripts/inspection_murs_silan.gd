extends Node3D
# Le village conserve ses materiaux et ses poses ; seule la camera est cadree.
var murs: Array[Dictionary] = []
var indice := 0

func _ready() -> void:
	for surface: Dictionary in $IleDepart.eclairage.surfaces:
		if not surface.nom.begins_with("g_maisonbase2"):
			continue
		var mesh: MeshInstance3D = surface.mesh
		var sommets: PackedVector3Array = mesh.mesh.surface_get_arrays(surface.indice)[Mesh.ARRAY_VERTEX]
		if sommets.is_empty():
			continue
		var limites := AABB(mesh.to_global(sommets[0]), Vector3.ZERO)
		for sommet in sommets:
			limites = limites.expand(mesh.to_global(sommet))
		murs.append({"nom": surface.nom, "limites": limites})
	murs.sort_custom(func(a, b): return a.nom < b.nom)
	if murs.size() != 3:
		$Aide/Texte.text = "Inspection des murs indisponible : trois bâtiments attendus."
		push_error("Inspection des murs : %d surfaces trouvees au lieu de 3" % murs.size())
		return
	selectionner(0)
	print("INSPECTION MURS : 3 bâtiments, éclairage dynamique, textures HD")

func selectionner(numero: int) -> void:
	if murs.is_empty():
		return
	indice = posmod(numero, murs.size())
	$Vue.cadrer_limites(murs[indice].limites)
	_aide()

func _aide() -> void:
	var lumiere := "lightmaps" if $IleDepart.eclairage.actif else "dynamique"
	var profil := "HD créatives" if $IleDepart.profil.actif else "d’origine"
	$Aide/Texte.text = ("Murs du village — bâtiment %d / %d\n" % [indice+1,murs.size()]
			+ "1 / 2 / 3 ou flèches : choisir le bâtiment · R : recadrer\n"
			+ "Clic + souris : tourner autour · Molette : zoom\n"
			+ "F7 : éclairage %s · F8 : textures %s\n" % [lumiere,profil]
			+ "Faire le tour : vérifier que chaque mur reste entier.\n"
			+ "Assets Ryzom : Winch Gate Properties — CC BY-SA")

func _input(event: InputEvent) -> void:
	if murs.is_empty() or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1, KEY_2, KEY_3:
			selectionner(event.keycode-KEY_1)
		KEY_LEFT:
			selectionner(indice-1)
		KEY_RIGHT:
			selectionner(indice+1)
		KEY_F6, KEY_F7, KEY_F8:
			$IleDepart._unhandled_input(event)
			_aide()
		_:
			return
	get_viewport().set_input_as_handled()
