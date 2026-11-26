extends Node3D
# Catalogue d'assets : aucune position de cette scene n'est un placement de Silan.
const CATALOGUE := "res://donnees/silan/catalogue_camp.json"
const REFLETS := preload("res://scripts/reflets_camp_silan.gd")
var reflets := REFLETS.new()
const NOMS := {
	"ge_mission_feu_off.shape": "Feu de camp éteint",
	"ge_mission_stand.shape": "Stand",
	"ge_mission_tente.shape": "Tente générique",
	"ge_mission_tente_fy.shape": "Tente fyros",
	"ge_mission_tente_karavan.shape": "Tente Karavan",
	"ge_mission_tente_ma.shape": "Tente matis",
	"ge_mission_tente_tr.shape": "Tente tryker",
	"ge_mission_tente_zo.shape": "Tente zoraï",
	"ge_mission_tente_zo_rescuer.shape": "Tente zoraï — variante",
	"ge_mission_tourgarde.shape": "Tour de garde",
}
var catalogue: Dictionary = {}
var modeles: Array[String] = []
var indice := 0
var problemes: Array[String] = []
var dimensions := Vector3.ZERO
var reperes := MeshInstance3D.new()

func _ready() -> void:
	reperes.name = "Reperes"
	add_child(reperes)
	var document = JSON.parse_string(FileAccess.get_file_as_string(CATALOGUE))
	if not document is Dictionary or document.get("version") != 1:
		problemes.append("Catalogue du camp absent ou invalide")
		$Aide/Texte.text = problemes[0]
		return
	catalogue = document
	for nom: String in catalogue.modeles:
		if catalogue.modeles[nom].get("etat") == "converti":
			modeles.append(nom)
	modeles.sort()
	if modeles.is_empty():
		problemes.append("Aucun modele du camp converti")
		$Aide/Texte.text = problemes[0]
		return
	var karavan := modeles.find("ge_mission_tente_karavan.shape")
	afficher(karavan if karavan >= 0 else 0)

func afficher(numero: int) -> void:
	if modeles.is_empty():
		return
	indice = posmod(numero, modeles.size())
	var nom := modeles[indice]
	var description: Dictionary = catalogue.modeles[nom]
	var scene = load(description.scene)
	if not scene is PackedScene:
		problemes.append("Modele illisible : " + nom)
		$Aide/Texte.text = problemes[-1]
		return
	for enfant in $IleDepart.get_children():
		enfant.free()
	var objet: Node3D = scene.instantiate()
	$IleDepart.add_child(objet)
	reflets.appliquer(objet,description.scene)
	for mesh: MeshInstance3D in objet.find_children("*", "MeshInstance3D", true, false):
		mesh.create_trimesh_collision()
	$Vue.cadrer($IleDepart)
	_preparer_reperes(objet)
	_aide(nom)

func _preparer_reperes(objet: Node3D) -> void:
	var limites := AABB()
	var premier := true
	for mesh: MeshInstance3D in objet.find_children("*", "MeshInstance3D", true, false):
		var boite: AABB = mesh.global_transform * mesh.get_aabb()
		limites = boite if premier else limites.merge(boite)
		premier = false
	dimensions = limites.size
	var rayon := ceili(maxf(maxf(absf(limites.position.x),absf(limites.end.x)),maxf(absf(limites.position.z),absf(limites.end.z))))+1
	var lignes := ImmediateMesh.new()
	var materiau := StandardMaterial3D.new()
	materiau.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	materiau.vertex_color_use_as_albedo = true
	lignes.surface_begin(Mesh.PRIMITIVE_LINES,materiau)
	lignes.surface_set_color(Color(0.45,0.45,0.45))
	for i in range(-rayon,rayon+1):
		for point in [Vector3(i,0,-rayon),Vector3(i,0,rayon),Vector3(-rayon,0,i),Vector3(rayon,0,i)]:
			lignes.surface_add_vertex(point)
	# Axes NeL : X rouge, Y vert (Godot -Z), Z bleu (Godot +Y).
	for axe in [[Vector3.RIGHT,Color.RED],[Vector3.FORWARD,Color.GREEN],[Vector3.UP,Color.DODGER_BLUE]]:
		lignes.surface_set_color(axe[1])
		lignes.surface_add_vertex(Vector3.ZERO)
		lignes.surface_add_vertex(axe[0]*2.0)
	lignes.surface_end()
	reperes.mesh = lignes

func _aide(nom: String) -> void:
	$Aide/Texte.text = ("%s — %d / %d\n%s\n\n" % [
			NOMS.get(nom,nom),indice+1,modeles.size(),nom]
			+ "Flèches gauche / droite : changer de modèle\n"
			+ "Clic + souris : tourner · Molette : zoom · R : recadrer\n"
			+ "S : stand · G : grille 1 m et axes natifs de 2 m\n"
			+ "Axes : X rouge · Y vert · Z bleu (haut)\n"
			+ "Dimensions X / Y natifs / hauteur : %.2f / %.2f / %.2f m\n" % [dimensions.x,dimensions.z,dimensions.y]
			+ "Modèle isolé, hors de la carte de Silan.\n"
			+ "Assets Ryzom : Nevrax / Winch Gate Properties — CC BY-SA 3.0")
	if nom == "ge_mission_tente_karavan.shape":
		$Aide/Texte.text += "\nF6 : reflets " + ("activés" if reflets.actif else "désactivés")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_S:
			var stand := modeles.find("ge_mission_stand.shape")
			if stand >= 0:
				afficher(stand)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_G:
			reperes.visible = not reperes.visible
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F6:
			reflets.activer(not reflets.actif)
			_aide(modeles[indice])
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_RIGHT:
			afficher(indice+1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_LEFT:
			afficher(indice-1)
			get_viewport().set_input_as_handled()
