extends SceneTree
const COLLISIONS := preload("res://scripts/collisions_vegetation_silan.gd")
var echecs := 0

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func rayon(debut: Vector3, fin: Vector3, masque: int = 8) -> Dictionary:
	return root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(debut,fin,masque))

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	var racine := Node3D.new()
	root.add_child(racine)
	var collisions := COLLISIONS.new()
	# Pied local NeL (1,-2,-3), rotation de 90 degres et echelle 2.
	# Oracle independant : pied Godot mondial (24,-1,28), rayon 4, hauteur 16.
	collisions.charge = true
	collisions.configuration = {"modeles":{"test.shape":{"source":{},"primitives":[
		{"type":"cylindre_ouvert","longueurs":[2,0],"hauteur":8,"position_nel":[1,-2,-3],"orientation_nel":0}]}}}
	var pose := Transform3D(Basis(Vector3.UP,PI/2).scaled(Vector3.ONE*2),Vector3(20,5,30))
	verifier(collisions.ajouter(racine,"test.shape",pose) == 1,"Obstacle non cree")
	verifier(collisions.ajouter(racine,"test.shape",Transform3D(Basis(),Vector3(100,0,0))) == 1,"Deuxieme obstacle non cree")
	verifier(collisions.corps[0].get_child(0).shape == collisions.corps[1].get_child(0).shape,"La forme devrait etre partagee")
	verifier(collisions.ajouter(racine,"inconnu.shape",pose) == 0,"Obstacle invente pour un modele absent")
	await physics_frame
	await physics_frame
	var pied := Vector3(24,-1,28)
	var milieu := pied + Vector3(0,2,0)
	var contact := rayon(milieu-Vector3(8,0,0),milieu)
	verifier(not contact.is_empty(),"Le tronc est traversable lateralement")
	if not contact.is_empty():
		verifier(contact.position.is_equal_approx(Vector3(20,1,28)),"Rayon ou pose native incorrects")
	contact = rayon(milieu,milieu+Vector3(8,0,0))
	verifier(not contact.is_empty() and is_equal_approx(contact.get("position",Vector3.ZERO).x,28),"La collision interieure du tronc manque")
	verifier(rayon(pied+Vector3(0,20,0),pied-Vector3(0,2,0)).is_empty(),"Un plafond ou plancher invisible a ete ajoute")
	verifier(rayon(pied+Vector3(-8,17,0),pied+Vector3(8,17,0)).is_empty(),"Obstacle au-dessus de la hauteur native")
	verifier(rayon(pied+Vector3(-8,-1,0),pied+Vector3(8,-1,0)).is_empty(),"Obstacle sous le pied natif")
	verifier(rayon(milieu-Vector3(8,0,0),milieu,4).is_empty(),"Le tronc pollue les requetes de hauteur du terrain")
	var joueur := CharacterBody3D.new()
	var capsule := CollisionShape3D.new()
	var forme := CapsuleShape3D.new()
	forme.radius = 0.4
	forme.height = 1.8
	capsule.shape = forme
	joueur.add_child(capsule)
	joueur.position = Vector3(18,1,28)
	joueur.collision_mask = 1
	racine.add_child(joueur)
	await physics_frame
	verifier(joueur.test_move(joueur.global_transform,Vector3(10,0,0)),"Le personnage traverse le tronc")
	verifier(not joueur.test_move(joueur.global_transform,Vector3(0,0,10)),"La circulation a cote du tronc est bloquee")
	# Verifier aussi les quatre parois d'une racine rectangulaire, orientee.
	var boite := COLLISIONS.new()
	boite.charge = true
	boite.configuration = {"modeles":{"racine.shape":{"source":{},"primitives":[
		{"type":"boite_ouverte","longueurs":[8,4],"hauteur":3,"position_nel":[0,0,0],"orientation_nel":PI/2}]}}}
	boite.ajouter(racine,"racine.shape",Transform3D(Basis(),Vector3(-100,0,0)))
	await physics_frame
	await physics_frame
	contact = rayon(Vector3(-105,1,0),Vector3(-100,1,0))
	verifier(not contact.is_empty() and is_equal_approx(contact.get("position",Vector3.ZERO).x,-102),"Boite PACS mal orientee ou mal dimensionnee")
	verifier(rayon(Vector3(-100,5,0),Vector3(-100,-1,0)).is_empty(),"La boite native doit rester ouverte")
	racine.free()
	verifier(collisions.corps.is_empty() and collisions.formes.is_empty(),"Les obstacles ne sont pas liberes a la sortie")
	var reels := COLLISIONS.new()
	verifier(reels.charger(),"Manifeste natif non charge")
	verifier(reels.configuration.modeles.size() == 24 and reels.configuration.instances == 6022,"Lot natif incomplet")
	verifier(reels.problemes.is_empty(),"Erreur du manifeste natif")
	await process_frame
	print("ESSAI COLLISIONS VEGETATION : poses natives, echelle/rotation, parois ouvertes, personnage bloque, passage libre et hauteur terrain preservee ; ",echecs," echecs")
	quit(echecs)
