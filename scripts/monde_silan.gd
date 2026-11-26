extends Node3D
# Assemble les groupes d'instances originaux. Les arbres sont regroupes par
# espece et par secteur, plutot que de creer des milliers de noeuds identiques.

signal pret
signal reflets_modifies(actifs: bool)
const ECLAIRAGE_VILLAGE := preload("res://scripts/eclairage_village_silan.gd")
var eclairage_village := ECLAIRAGE_VILLAGE.new()
const REFLETS := preload("res://scripts/reflets_camp_silan.gd")
var reflets_village := REFLETS.new("res://donnees/silan/reflets_village.json")
const TEXTURES_PERSONNALISEES := preload("res://scripts/textures_personnalisees_silan.gd")
var textures_personnalisees := TEXTURES_PERSONNALISEES.new()
const SOL_DETAIL := preload("res://scripts/sol_detail_silan.gd")
var sol_detail := SOL_DETAIL.new()
const BROUILLARD := preload("res://scripts/brouillard_silan.gd")
var brouillard := BROUILLARD.new()
const EAU_ESSAI := preload("res://scripts/eau_essai_silan.gd")
var eau_essai := EAU_ESSAI.new()
const ECLAIRAGE_PIXEL := preload("res://scripts/eclairage_pixel_silan.gd")
var eclairage_pixel := ECLAIRAGE_PIXEL.new()
const OMBRES := preload("res://scripts/ombres_silan.gd")
var ombres := OMBRES.new()

func basculer_eclairage_pixel(valeur: bool) -> int:
	# Les materiaux du sol detaille ne sont pas tous dans l'arbre : bases
	# des zones et patches HD deja fabriques.
	var sol: Array = []
	for surface in sol_detail.surfaces:
		sol.append(surface.base)
		sol.append(surface.base_personnalisee)
		for patch in surface.patches:
			sol.append(patch.materiau_hd)
	return eclairage_pixel.appliquer(self, valeur, sol)
const COLLISIONS_VEGETATION := preload("res://scripts/collisions_vegetation_silan.gd")
var collisions_vegetation := COLLISIONS_VEGETATION.new()
var manifeste: Dictionary
var instances_affichees := 0
var modeles_absents: Array[String] = []
var origine := Vector3.ZERO
var batiments: Array[Node3D] = []
var eaux: Array[Area3D] = []

func _ready() -> void:
	manifeste = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/monde.json"))
	origine = _vecteur(manifeste.origine_nel)
	_decor()
	sol_detail.actif = textures_personnalisees.actif
	var nombre_sol := sol_detail.appliquer($Terrain)
	print("SILAN SOL DETAILLE : %d zones" % nombre_sol)
	var objets: Node3D = load("res://scripts/objets_camp_silan.gd").new()
	objets.name = "ObjetsCamp"
	objets.origine_nel = origine
	objets.terrain = get_node_or_null("Terrain")
	objets.chargement_termine.connect(func(): textures_personnalisees.appliquer(objets))
	add_child(objets)
	var nombre_textures := textures_personnalisees.appliquer(self, eclairage_village.materiaux.values())
	print("SILAN TEXTURES PERSONNALISEES : %d materiaux" % nombre_textures)
	pret.emit()

func _vecteur(valeurs: Array) -> Vector3:
	return Vector3(valeurs[0], valeurs[1], valeurs[2])

func _process(_delta: float) -> void:
	eau_essai.actualiser(self)
	var joueur := get_node_or_null("Joueur")
	if joueur != null and joueur.camera.current:
		sol_detail.actualiser(joueur.global_position)
	elif $Vue.distance < 500.0:
		sol_detail.actualiser($Vue.centre)

func _axes(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, -v.y)

func _decor() -> void:
	var paquets := {}
	var obstacles := Node3D.new()
	obstacles.name = "CollisionsVegetation"
	add_child(obstacles)
	for groupe: Dictionary in manifeste.groupes:
		var global_nel := _vecteur(groupe.origine)
		for pose: Dictionary in groupe.instances:
			var fichier: String = pose.Name.to_lower()
			if fichier.is_empty() or fichier.ends_with(".ps") or not pose.get("Visible", true):
				continue
			if not fichier.contains("."):
				fichier += ".shape"
			var description: Dictionary = manifeste.modeles.get(fichier, {})
			if description.get("etat") == "eau":
				var eau: Eau = load("res://scripts/eau_silan.gd").new()
				eau.collision_layer = 2
				var r_eau: Array = pose.Rot
				var q_eau := Quaternion(r_eau[0],r_eau[2],-r_eau[1],r_eau[3]).normalized()
				var e_eau := _vecteur(pose.Scale)
				eau.transform = Transform3D(Basis(q_eau).scaled(Vector3(e_eau.x,e_eau.z,e_eau.y)),
						_axes(_vecteur(pose.Pos)+global_nel-origine))
				for sommet: Array in description.polygone_nel:
					eau.polygone.append(Vector2(sommet[0],-sommet[1]))
				add_child(eau)
				eaux.append(eau)
				continue
			if description.get("etat") != "converti":
				if not fichier in modeles_absents:
					modeles_absents.append(fichier)
				continue
			var p := _axes(_vecteur(pose.Pos) + global_nel - origine)
			var r: Array = pose.Rot
			var q := Quaternion(r[0], r[2], -r[1], r[3]).normalized()
			var e := _vecteur(pose.Scale)
			var transformation := Transform3D(Basis(q).scaled(Vector3(e.x, e.z, e.y)), p)
			var est_vegetal := fichier.begins_with("fo_") or fichier.begins_with("ju_s") or fichier.begins_with("tr_s")
			if est_vegetal:
				var cle := "%s:%d:%d" % [fichier, floori(p.x / 256.0), floori(p.z / 256.0)]
				if not paquets.has(cle):
					paquets[cle] = {"scene": description.scene, "poses": []}
				paquets[cle].poses.append(transformation)
				collisions_vegetation.ajouter(obstacles,fichier,transformation)
			else:
				var instance: Node3D = load(description.scene).instantiate()
				instance.transform = transformation
				add_child(instance)
				if fichier == "ge_newbieland_starting_village.shape":
					var nombre := eclairage_village.appliquer(instance)
					print("SILAN LIGHTMAPS : %d surfaces" % nombre)
					var nombre_reflets := reflets_village.appliquer(instance,description.scene)
					print("SILAN REFLETS VILLAGE : %d surfaces" % nombre_reflets)
				# La canope est le decor lointain, pas un plafond physique.
				if not fichier.begins_with("canope"):
					for m in instance.find_children("*", "MeshInstance3D", true, false):
						m.create_trimesh_collision()
					batiments.append(instance)
			instances_affichees += 1
	for paquet: Dictionary in paquets.values():
		var source: Node3D = load(paquet.scene).instantiate()
		for m in source.find_children("*", "MeshInstance3D", true, false):
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = m.mesh
			multi.instance_count = paquet.poses.size()
			for i in paquet.poses.size():
				multi.set_instance_transform(i, paquet.poses[i] * m.transform)
			var visuel := MultiMeshInstance3D.new()
			visuel.multimesh = multi
			visuel.visibility_range_end = 900.0
			visuel.visibility_range_end_margin = 100.0
			add_child(visuel)
		source.free()
	print("SILAN COLLISIONS VEGETATION : %d obstacles, %d formes partagees" % [collisions_vegetation.corps.size(),collisions_vegetation.formes.size()])
	print("SILAN : %d zones, %d instances affichees, %d formats restant a convertir" % [
			manifeste.zones.size(), instances_affichees, modeles_absents.size()])

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		reflets_village.activer(not reflets_village.actif)
		reflets_modifies.emit(reflets_village.actif)
		var texte := "Reflets : " + ("activés" if reflets_village.actif else "désactivés")
		var joueur := get_node_or_null("Joueur")
		if joueur != null:
			joueur.message.emit(texte)
		print(texte)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		sol_detail.afficher_detaille(not sol_detail.detaille)
		var texte := "Sol : " + ("détaillé" if sol_detail.detaille else "simplifié")
		var joueur := get_node_or_null("Joueur")
		if joueur != null:
			joueur.message.emit(texte)
		print(texte)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		textures_personnalisees.activer(not textures_personnalisees.actif)
		sol_detail.activer(textures_personnalisees.actif)
		var texte := "Textures du décor et du sol : " + ("HD / créatives" if textures_personnalisees.actif else "origine")
		var joueur := get_node_or_null("Joueur")
		if joueur != null:
			joueur.message.emit(texte)
		print(texte)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_L:
		# Essai 3 du banc d'essai : eclairage par sommet (Ryzom) / par pixel.
		var nombre := basculer_eclairage_pixel(not eclairage_pixel.par_pixel)
		var texte := "Éclairage : " + ("par pixel" if eclairage_pixel.par_pixel else "par sommet, comme Ryzom") + " (%d matériaux)" % nombre
		var joueur := get_node_or_null("Joueur")
		if joueur != null:
			joueur.message.emit(texte)
		print(texte)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_O:
		# Essai 4 du banc d'essai : ombres comme Ryzom -> proches -> etendues.
		var texte := "Ombres : " + ombres.suivant(self, $Soleil)
		var joueur := get_node_or_null("Joueur")
		if joueur != null:
			joueur.message.emit(texte)
		print(texte)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_U:
		# Essai 5 du banc d'essai : eau et rendu sous l'eau, eteint -> comme Ryzom -> ameliore.
		var texte := "Eau : " + eau_essai.suivant(self)
		var joueur := get_node_or_null("Joueur")
		if joueur != null:
			joueur.message.emit(texte)
		print(texte)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		# Essai 2 du banc d'essai : brouillard, eteint -> bas -> haut.
		var texte := "Brouillard : " + brouillard.suivant(self)
		var joueur := get_node_or_null("Joueur")
		if joueur != null:
			joueur.message.emit(texte)
		print(texte)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F12:
		# Essai 1 du banc d'essai : relief des tuiles de roche du sol.
		var texte := "Relief des roches : à préparer (outils/preparer_relief_silan.py)"
		if not sol_detail.hauteurs.is_empty():
			sol_detail.activer_relief(not sol_detail.relief)
			texte = "Relief des roches : " + ("activé" if sol_detail.relief else "désactivé")
		var joueur := get_node_or_null("Joueur")
		if joueur != null:
			joueur.message.emit(texte)
		print(texte)
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F7:
		eclairage_village.activer(not eclairage_village.actif)
		var texte := "Lightmaps du village : " + ("activées" if eclairage_village.actif else "désactivées")
		var joueur := get_node_or_null("Joueur")
		if joueur != null:
			joueur.message.emit(texte)
		print(texte)
		get_viewport().set_input_as_handled()
