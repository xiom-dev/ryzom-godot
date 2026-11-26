extends SceneTree
const REFLETS := preload("res://scripts/reflets_camp_silan.gd")
const PROFIL := preload("res://scripts/textures_personnalisees_silan.gd")
const SCENE := "res://modeles/silan/ge_mission_tente_karavan.gltf"
var echecs := 0
class RefletsObserves extends REFLETS:
	var faces_envoyees: Array[Image] = []
	func _creer_cube(images: Array[Image]) -> Cubemap:
		faces_envoyees = images.duplicate()
		return super._creer_cube(images)

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	var refs := RefletsObserves.new()
	var packed: PackedScene = load(SCENE)
	var objets: Array[Node3D] = []
	var shaders: Array[ShaderMaterial] = []
	var bases: Array[StandardMaterial3D] = []
	var meshes: Array[MeshInstance3D] = []
	var rids: Array[RID] = []
	for i in 2:
		var objet: Node3D = packed.instantiate()
		root.add_child(objet)
		objets.append(objet)
		var mesh: MeshInstance3D = objet.find_children("*","MeshInstance3D",true,false)[0]
		var base := mesh.get_active_material(0) as StandardMaterial3D
		bases.append(base)
		meshes.append(mesh)
		rids.append(mesh.mesh.get_rid())
		verifier(refs.appliquer(objet,SCENE) == 1,"Reflet Karavan non applique")
		verifier(refs.appliquer(objet,SCENE) == 0,"Application non idempotente")
		shaders.append(mesh.get_active_material(0) as ShaderMaterial)
	verifier(shaders[0] != shaders[1],"Les deux instances partagent un override modifiable")
	var cube: Cubemap = shaders[0].get_shader_parameter("reflet")
	verifier(cube != null and cube.get_layers() == 6 and cube.get_width() == 64 and cube.get_height() == 64,"Cubemap native incomplete")
	verifier(cube == shaders[1].get_shader_parameter("reflet"),"La cubemap devrait etre reutilisee")
	var source := Image.new()
	source.load_png_from_buffer(FileAccess.get_file_as_bytes("res://modeles/silan/reflets_camp/spec_caravan.png"))
	source.convert(Image.FORMAT_RGB8)
	# Le serveur graphique dummy ne permet pas de relire une Cubemap.
	# Controler les six images reellement envoyees a create_from_images().
	verifier(refs.faces_envoyees.size() == 6,"Six images doivent etre envoyees au serveur graphique")
	for i in 6:
		var face := refs.faces_envoyees[i].duplicate() as Image
		face.clear_mipmaps()
		verifier(face.get_data() == source.get_data(),"Les pixels de la cubemap native ont change")
	# Le traitement de frange alpha ne doit pas modifier les zones opaques
	# dont le poids de reflet est nul, y compris leur vrai canal alpha.
	var originale := Image.new()
	originale.load_png_from_buffer(FileAccess.get_file_as_bytes(bases[0].albedo_texture.resource_path))
	originale.convert(Image.FORMAT_RGBA8)
	var texture: Texture2D = shaders[0].get_shader_parameter("diffuse")
	var importee := texture.get_image().duplicate() as Image
	importee.clear_mipmaps()
	importee.convert(Image.FORMAT_RGBA8)
	verifier(importee.get_data() == originale.get_data(),"La diffuse ou son masque alpha ont ete modifies a l'import")
	var alpha := RegEx.create_from_string("\\bALPHA\\s*=")
	verifier(alpha.search(shaders[0].shader.code) == null,"Le poids de reflet ne doit pas devenir une transparence")
	for actif in [false,true]:
		refs.activer(actif)
		for i in 2:
			verifier(is_equal_approx(float(shaders[i].get_shader_parameter("intensite_reflet")),1.0 if actif else 0.0),"Comparaison des reflets inoperante")
			verifier(meshes[i].mesh.get_rid() == rids[i] and meshes[i].mesh.surface_get_material(0) == bases[i],"Les reflets ont modifie le maillage partage")
	# Le changement de diffuse par le profil doit garder la cubemap et
	# retrouver la texture initiale, meme pour un ShaderMaterial.
	var profil := PROFIL.new()
	profil.configuration = {"textures":{bases[0].albedo_texture.resource_path:{"personnalisee":"res://modeles/silan/reflets_camp/spec_caravan.png"}}}
	verifier(profil.appliquer(objets[0]) == 2,"Le profil ne prend pas en charge la diffuse du shader de reflet")
	verifier(shaders[0].get_shader_parameter("reflet") == cube,"Le profil change la cubemap")
	profil.activer(false)
	verifier(shaders[0].get_shader_parameter("diffuse") == bases[0].albedo_texture,"La diffuse native n'est pas restauree")
	var restauration := [false]
	objets[0].tree_exiting.connect(func(): restauration[0] = meshes[0].get_active_material(0) == bases[0])
	objets[0].free()
	verifier(restauration[0] and refs.surfaces.size() == 1,"La suppression d'une instance ne restaure pas ses materiaux")
	objets[1].free()
	verifier(refs.surfaces.is_empty() and refs.problemes.is_empty(),"Des surfaces de reflet restent enregistrees apres suppression")
	var inspection: Node3D = load("res://scenes/silan_objets_camp.tscn").instantiate()
	root.add_child(inspection)
	verifier(inspection.modeles[inspection.indice] == "ge_mission_tente_karavan.shape","La vue ne presente pas le modele a verifier")
	verifier(inspection.reflets.surfaces.size() == 1,"Reflet absent de l'inspection")
	var touche := InputEventKey.new()
	touche.keycode = KEY_F6
	touche.pressed = true
	inspection._unhandled_input(touche)
	verifier(not inspection.reflets.actif,"F6 ne desactive pas le reflet")
	inspection._unhandled_input(touche)
	verifier(inspection.reflets.actif,"F6 ne reactive pas le reflet")
	inspection.afficher(inspection.modeles.find("ge_mission_tente_fy.shape"))
	verifier(inspection.reflets.surfaces.is_empty(),"La navigation conserve les surfaces du modele precedent")
	inspection.free()
	await process_frame
	print("ESSAI REFLETS CAMP : cubemap native 6 x 64, pixels et alpha exacts, instances privees, profil et F6 ; ",echecs," echecs")
	quit(echecs)
