extends SceneTree
# Les reflets restent propres aux instances animees ; le skin est controle ailleurs.
const REFLETS := preload("res://scripts/reflets_camp_silan.gd")
const FICHE := "res://donnees/silan/personnage_reference.json"
var echecs := 0

class RefletsObserves extends REFLETS:
	var envois: Array = []
	func _creer_cube(images: Array[Image]) -> Cubemap:
		envois.append(images.duplicate())
		return super._creer_cube(images)

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func pixels(texture: Texture2D) -> Image:
	var image := texture.get_image().duplicate() as Image
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	return image

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHE))
	var refs := RefletsObserves.new(FICHE)
	refs.configuration = fiche.reflets
	var scene: PackedScene = load(fiche.scene)
	var acteurs: Array[Node3D] = []
	var bases: Array = []
	var rids: Array[RID] = []
	for i in 2:
		var acteur: Node3D = scene.instantiate()
		root.add_child(acteur)
		acteurs.append(acteur)
		for mesh: MeshInstance3D in acteur.find_children("*", "MeshInstance3D", true, false):
			for indice in mesh.mesh.get_surface_count():
				bases.append({"mesh": mesh, "indice": indice, "materiau": mesh.get_active_material(indice)})
		verifier(refs.appliquer(acteur, fiche.scene) == 9, "Neuf surfaces a reflets attendues")
		verifier(refs.appliquer(acteur, fiche.scene) == 0, "Application non idempotente")
		var lecteur := acteur.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for nom: String in fiche.animations:
			lecteur.play(nom)
			lecteur.seek(lecteur.current_animation_length*0.37, true)
		verifier(lecteur.get_animation_list().size() >= 11, "Animations perdues apres application des reflets")
	for s: Dictionary in refs.surfaces:
		rids.append(s.mesh.mesh.get_rid())
	verifier(refs.cubes.size() == 3 and refs.envois.size() == 3, "Trois cubemaps partagees attendues")
	var textures := {}
	var variantes := {}
	var sans_alpha := RegEx.create_from_string("\\bALPHA\\s*=")
	for s: Dictionary in refs.surfaces:
		var mat: ShaderMaterial = s.materiau
		var nom := mat.resource_name.trim_suffix("_reflet_nel")
		var attendu: Dictionary = fiche.reflets.modeles[fiche.scene].materiaux[nom]
		var cube: Cubemap = mat.get_shader_parameter("reflet")
		verifier(cube != null and cube.get_layers() == 6 and cube.get_width() == 64, "Cubemap incomplete : "+nom)
		var diffuse: Texture2D = mat.get_shader_parameter("diffuse")
		verifier(diffuse.resource_path == attendu.diffuse, "Diffuse incorrecte : "+nom)
		textures[diffuse.resource_path] = diffuse
		variantes[nom] = attendu.faces[0].get_file()
		verifier(sans_alpha.search(mat.shader.code) == null, "Le reflet rend la surface transparente")
		verifier(s.mesh.get_active_material(s.indice) == mat, "Override perdu apres animation")
	verifier(variantes.get("face_0") == "spec_eye_tryker.png", "Reflet des yeux remplace a partir du nom du peuple")
	verifier(variantes.get("legs_0") == "spec_base.png" and variantes.get("body_0") == "spec_luxe.png", "Variante de la fiche ignoree")
	for chemin: String in textures:
		var source := Image.new()
		source.load_png_from_buffer(FileAccess.get_file_as_bytes(chemin))
		source.convert(Image.FORMAT_RGBA8)
		var importee := pixels(textures[chemin])
		importee.convert(Image.FORMAT_RGBA8)
		verifier(importee.get_data() == source.get_data(), "Couleurs ou alpha modifies : "+chemin)
	# Une seule image source fournit chaque cubemap ; les six faces doivent
	# etre egales a sa texture source, sans dependre d'une relecture GPU dummy.
	var sources_cube := {}
	for chemin: String in fiche.reflets.textures:
		var source := Image.new()
		source.load_png_from_buffer(FileAccess.get_file_as_bytes(chemin))
		source.convert(Image.FORMAT_RGB8)
		sources_cube[source.get_data().hex_encode()] = true
	for envoi: Array in refs.envois:
		verifier(envoi.size() == 6, "Cubemap avec moins de six faces")
		for face: Image in envoi:
			var image := face.duplicate() as Image
			image.clear_mipmaps()
			verifier(sources_cube.has(image.get_data().hex_encode()), "Pixels de cubemap modifies")
	for actif in [false, true]:
		refs.activer(actif)
		for i in refs.surfaces.size():
			var s: Dictionary = refs.surfaces[i]
			verifier(is_equal_approx(s.materiau.get_shader_parameter("intensite_reflet"), 1.0 if actif else 0.0), "Comparaison inoperante")
			verifier(s.mesh.mesh.get_rid() == rids[i], "Maillage partage modifie")
	for base: Dictionary in bases:
		verifier(base.mesh.mesh.surface_get_material(base.indice) == base.materiau, "Materiau partage modifie")
		if not base.materiau.resource_name in variantes:
			verifier(base.mesh.get_active_material(base.indice) == base.materiau, "Reflet ajoute a une surface non concernee")
	verifier(refs.surfaces[0].materiau != refs.surfaces[9].materiau, "Deux instances partagent un override modifiable")
	for acteur in acteurs:
		acteur.free()
	verifier(refs.surfaces.is_empty() and refs.problemes.is_empty(), "Reflets non liberes ou erreur de chargement")
	var inspection = load("res://scenes/silan_personnage.tscn").instantiate()
	root.add_child(inspection)
	verifier(inspection.reflets.surfaces.size() == 9, "Reflets absents de l'inspection")
	var touche := InputEventKey.new()
	touche.pressed = true
	touche.keycode = KEY_F6
	inspection._unhandled_input(touche)
	verifier(not inspection.reflets.actif, "F6 inoperant dans l'inspection")
	inspection.afficher(8)
	verifier(not inspection.reflets.actif and inspection.reflets.surfaces.size() == 9, "La navigation reinitialise les reflets")
	inspection._unhandled_input(touche)
	verifier(inspection.reflets.actif, "F6 ne reactive pas les reflets")
	inspection.free()
	var labo = load("res://scenes/silan_personnage_deplacements.tscn").instantiate()
	root.add_child(labo)
	verifier(labo.personnage.reflets.surfaces.size() == 9, "Reflets absents du laboratoire")
	labo.personnage._unhandled_input(touche)
	verifier(not labo.personnage.reflets.actif, "F6 inoperant au laboratoire")
	labo.free()
	await process_frame
	print("ESSAI REFLETS PERSONNAGE : 9 surfaces, 3 cubemaps 6 x 64, pixels/alpha, variantes, instances privees, 11 clips et F6 ; %d echecs" % echecs)
	quit(echecs)
