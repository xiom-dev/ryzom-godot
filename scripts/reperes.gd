@tool
extends Node3D
# Reperes pour juger le saut, chacun avec une etiquette donnant sa mesure :
#   - a droite du depart : des blocs de hauteurs connues ;
#   - a gauche du depart : des plateformes separees de fosses de largeurs
#     connues.
#
# Analogie web : comme une liste <ul> generee en JS a partir d'un tableau de
# donnees ; pour changer les mesures, on ne touche qu'aux deux tableaux.

@export var hauteurs: Array[float] = [0.5, 1.0, 1.5, 2.0, 2.5]
@export var fosses: Array[float] = [2.0, 4.0, 6.0, 8.0, 10.0]
# Assez long pour se poser apres un saut en courant (~9 m) sans tomber
# dans le fosse suivant, et pour reprendre de l'elan.
@export var longueur_plateforme := 8.0
@export var couleur := Color(0.78, 0.72, 0.6)

var materiau: StandardMaterial3D


func _ready() -> void:
	materiau = StandardMaterial3D.new()
	materiau.albedo_color = couleur
	_blocs_hauteur()
	_plateformes_longueur()


func _blocs_hauteur() -> void:
	# Blocs de 2 x 2 m, un tous les 4 m vers la droite. Chacun se tente
	# depuis le sol.
	for i in hauteurs.size():
		var h := hauteurs[i]
		var x := 6.0 + i * 4.0
		_bloc(Vector3(x, h / 2.0, -5.0), Vector3(2.0, h, 2.0))
		_etiquette(Vector3(x, h + 0.7, -5.0), _texte(h))


func _plateformes_longueur() -> void:
	# Vers la gauche : une piste d'elan de 6 m, puis des plateformes separees
	# par des fosses de plus en plus larges. Hauteur 1 m : un saut rate se
	# voit, et on remonte d'un saut.
	var haut := 1.0
	var bord := -4.0            # x du bord droit de la prochaine piece
	_bloc(Vector3(bord - 3.0, haut / 2.0, -3.0), Vector3(6.0, haut, 4.0))
	bord -= 6.0
	for largeur in fosses:
		# Etiquette au-dessus du milieu du fosse.
		_etiquette(Vector3(bord - largeur / 2.0, haut + 1.0, -3.0), _texte(largeur))
		bord -= largeur
		var l := longueur_plateforme
		_bloc(Vector3(bord - l / 2.0, haut / 2.0, -3.0), Vector3(l, haut, 4.0))
		bord -= l


func _bloc(centre: Vector3, taille: Vector3) -> void:
	# Un bloc = un corps immobile (StaticBody3D) qui porte deux enfants :
	# sa forme de collision (ce qui arrete le perso) et son maillage (ce qu'on
	# voit). Les deux sont independants, comme le contenu d'une balise et son
	# style : on doit leur donner la meme taille.
	var corps := StaticBody3D.new()
	corps.position = centre
	var boite_collision := BoxShape3D.new()
	boite_collision.size = taille
	var forme := CollisionShape3D.new()
	forme.shape = boite_collision
	var boite_visible := BoxMesh.new()
	boite_visible.size = taille
	boite_visible.material = materiau
	var maillage := MeshInstance3D.new()
	maillage.mesh = boite_visible
	corps.add_child(forme)
	corps.add_child(maillage)
	add_child(corps)


func _etiquette(ou: Vector3, texte: String) -> void:
	# Label3D : du texte pose dans la scene 3D. En mode "billboard" il se
	# tourne toujours vers la camera, on le lit de partout.
	var etiquette := Label3D.new()
	etiquette.text = texte
	etiquette.position = ou
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.font_size = 64
	etiquette.outline_size = 14
	etiquette.pixel_size = 0.008
	add_child(etiquette)


func _texte(metres: float) -> String:
	# 0.5 -> "0,5 m" ; 2.0 -> "2 m" (virgule francaise, pas de ",0").
	return ("%.1f" % metres).replace(".", ",").trim_suffix(",0") + " m"
