extends Control
class_name Carte
# La carte de l'ile (touche M), le nord en haut : relief ombre, lagon et
# mer, noms des lieux, huttes et moulins, villageois, tanieres des
# rodecrocs, troupeaux de tarlins (ils changent de paturage avec les
# saisons), le dragon (point bleu) et le joueur (fleche).
#
# Le fond est une image peinte une fois, pixel par pixel, d'apres la
# hauteur du terrain (terrain.hauteur, la meme fonction qui a sculpte
# l'ile) ; le reste est dessine par-dessus a chaque image, comme sur un
# <canvas> qu'on efface et redessine.

const ETENDUE := 300.0         # metres couverts, d'un bord a l'autre
const PIXELS := 256            # cote de l'image calculee (puis agrandie)
const COTE := 512.0            # cote affiche a l'ecran
const NIVEAU_EAU := -1.0       # surface de la mer et du lagon (monde.tscn)

# Couleurs de la carte (un parchemin colore plutot qu'une photo).
const EAU_HAUTE := Color(0.58, 0.8, 0.78)
const EAU_PROFONDE := Color(0.13, 0.3, 0.46)
const SABLE := Color(0.86, 0.79, 0.6)
const HERBE := Color(0.47, 0.6, 0.33)
const SOMMET := Color(0.66, 0.62, 0.45)
const COTE_TRAIT := Color(0.25, 0.22, 0.16)
const ENCRE := Color(0.18, 0.15, 0.1)
const PAPIER := Color(0.97, 0.93, 0.82)

var monde: Node                # le noeud Monde : terrain, village, faune...
var joueur: CharacterBody3D
var habitants: Habitants
var image: Image               # le fond peint (gardee pour les essais)
var fond: ImageTexture


func _ready() -> void:
	custom_minimum_size = Vector2(COTE, COTE)
	clip_contents = true


func preparer() -> void:
	# Peinte a la premiere ouverture seulement (un quart de seconde).
	if fond == null:
		image = _peindre()
		fond = ImageTexture.create_from_image(image)
	queue_redraw()


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func vers_carte(x: float, z: float) -> Vector2:
	# Monde (x, z) -> point de la carte : x vers la droite, z vers le bas
	# (le nord, -Z, est en haut, comme sur la boussole).
	return (Vector2(x, z) / ETENDUE + Vector2(0.5, 0.5)) * COTE


func _peindre() -> Image:
	var terrain: Node3D = monde.get_node("Terrain")
	var n := PIXELS + 2                       # une rangee de plus tout autour
	var pas := ETENDUE / PIXELS
	var h := PackedFloat32Array()
	h.resize(n * n)
	for j in n:
		for i in n:
			h[j * n + i] = terrain.hauteur(-ETENDUE / 2.0 + (i - 0.5) * pas, -ETENDUE / 2.0 + (j - 0.5) * pas)
	# Ombrage : la lumiere vient du nord-ouest (en haut a gauche), comme
	# sur les cartes de relief.
	var lumiere := Vector3(-1.0, 1.4, -1.0).normalized()
	var image := Image.create(PIXELS, PIXELS, false, Image.FORMAT_RGB8)
	for j in PIXELS:
		for i in PIXELS:
			var k := (j + 1) * n + (i + 1)
			var y := h[k]
			var couleur: Color
			if y < NIVEAU_EAU:
				couleur = EAU_HAUTE.lerp(EAU_PROFONDE, clampf((NIVEAU_EAU - y) / 10.0, 0.0, 1.0))
				# Trait de cote : un voisin hors de l'eau.
				if h[k - 1] >= NIVEAU_EAU or h[k + 1] >= NIVEAU_EAU or h[k - n] >= NIVEAU_EAU or h[k + n] >= NIVEAU_EAU:
					couleur = couleur.lerp(COTE_TRAIT, 0.55)
			else:
				# Le plateau est a 0 m pile ; la plage descend de 0 a l'eau.
				if y < -0.03:
					couleur = SABLE
				else:
					couleur = HERBE.lerp(SOMMET, clampf(y / 14.0, 0.0, 1.0))
				var normale := Vector3(-(h[k + 1] - h[k - 1]) / (2.0 * pas), 1.0,
						-(h[k + n] - h[k - n]) / (2.0 * pas)).normalized()
				var eclaire := normale.dot(lumiere) - Vector3.UP.dot(lumiere)   # 0 sur le plat
				couleur = couleur * clampf(1.0 + 1.0 * eclaire, 0.62, 1.25)
				couleur.a = 1.0
			image.set_pixel(i, j, couleur)
	return image


func _draw() -> void:
	if fond == null:
		return
	draw_texture_rect(fond, Rect2(Vector2.ZERO, Vector2(COTE, COTE)), false)
	var police := get_theme_default_font()

	# Le village : huttes (ronds bruns) et moulins (croix des ailes).
	var village: Node3D = monde.get_node_or_null("Village")
	if village != null:
		var lagon: Vector2 = village.centre_lagon
		for a: float in village.angles_huttes:
			var d := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a)))
			var p: Vector2 = lagon + d * village.rayon_huttes
			var q: Vector2 = lagon + d * (village.rayon_huttes + 14.0)
			draw_line(vers_carte(p.x, p.y), vers_carte(q.x, q.y), Color(0.45, 0.33, 0.2), 2.0)  # ponton
			draw_circle(vers_carte(p.x, p.y), 5.5, Color(0.55, 0.42, 0.25))
			draw_arc(vers_carte(p.x, p.y), 5.5, 0.0, TAU, 16, ENCRE, 1.2, true)
		for a: float in village.angles_moulins:
			var p: Vector2 = lagon + Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * village.rayon_moulins
			var c := vers_carte(p.x, p.y)
			for k in 4:
				var e := Vector2.from_angle(PI / 4.0 + k * PI / 2.0) * 7.0
				draw_line(c, c + e, ENCRE, 2.0, true)
			draw_circle(c, 3.0, Color(0.85, 0.8, 0.7))

	# Les tanieres des rodecrocs : danger, en rouge.
	var faune: Node = monde.get_node_or_null("Faune")
	if faune != null:
		for t: Vector2 in faune.tanieres:
			var c := vers_carte(t.x, t.y)
			draw_arc(c, 11.0, 0.0, TAU, 24, Color(0.75, 0.15, 0.1, 0.9), 2.0, true)
			for k in 3:
				var x := (k - 1) * 4.0
				draw_line(c + Vector2(x - 2.0, -5.0), c + Vector2(x + 2.0, 5.0), Color(0.75, 0.15, 0.1), 2.0, true)
			_ecrire(police, c + Vector2(0, 24.0), "Rôdecrocs", 12, Color(0.6, 0.1, 0.05))

	# Les troupeaux de tarlins, la ou ils broutent vraiment.
	if faune != null:
		for p: Vector3 in positions_troupeaux():
			var c := vers_carte(p.x, p.z)
			for k in 3:
				draw_circle(c + Vector2.from_angle(k * TAU / 3.0 - PI / 2.0) * 4.0, 3.0, Color(0.55, 0.38, 0.22))
			_ecrire(police, c + Vector2(0, 14.0), "Tarlins", 11, Color(0.35, 0.22, 0.1))

	# Les noms des lieux (ceux du bandeau en haut a droite).
	var terrain: Node3D = monde.get_node("Terrain")
	var lagon2: Vector2 = terrain.centre_lagon
	# Sur deux lignes, a l'ouest du lagon : les huttes sont a l'est.
	_ecrire(police, vers_carte(lagon2.x - 8.0, lagon2.y - 4.0), "Lagon", 13, Color(0.1, 0.25, 0.4))
	_ecrire(police, vers_carte(lagon2.x - 8.0, lagon2.y + 5.0), "des Pilotis", 13, Color(0.1, 0.25, 0.4))
	_ecrire(police, vers_carte(lagon2.x + 30.0, lagon2.y - 44.0), "Village des Pilotis", 15, ENCRE)
	_ecrire(police, vers_carte(-20.0, 10.0), "Plateau des Parasols", 16, ENCRE)
	_ecrire(police, vers_carte(5.0, 92.0), "Collines du Sud", 16, ENCRE)
	_ecrire(police, vers_carte(-122.0, -60.0), "Grève", 14, ENCRE)
	_ecrire(police, vers_carte(120.0, 118.0), "Haute mer", 14, Color(0.85, 0.92, 0.95))

	# Les villageois ; celui qui attend une mission rendue clignote.
	if habitants != null:
		for k in habitants.habitants.size():
			var r: Vector3 = habitants.habitants[k]["racine"].global_position
			var c := vers_carte(r.x, r.z)
			var a_rendre: bool = Habitants.PNJ[k]["metier"] != "marchand" and habitants.acceptee and _mission_prete()
			var rayon := 4.0 + (2.0 * absf(sin(Time.get_ticks_msec() * 0.006)) if a_rendre else 0.0)
			draw_circle(c, rayon + 1.5, ENCRE)
			draw_circle(c, rayon, Color(0.98, 0.8, 0.3))
			_ecrire(police, c + Vector2(22.0, 0.0), Habitants.PNJ[k]["nom"], 11, ENCRE)   # a droite : les deux sont proches

	# Le dragon : un point bleu (s'il n'est pas sous le joueur).
	var o: Node3D = joueur.oiseau
	if o != null and o.visible and not joueur.monte:
		var c := vers_carte(o.global_position.x, o.global_position.z)
		draw_circle(c, 6.0, ENCRE)
		draw_circle(c, 4.5, Color(0.4, 0.75, 1.0))

	# Le joueur : une fleche dans la direction du regard.
	var devant := -joueur.global_basis.z
	var f := Vector2(devant.x, devant.z).normalized()
	var cote := Vector2(-f.y, f.x)
	var c := vers_carte(joueur.global_position.x, joueur.global_position.z)
	var fleche := PackedVector2Array([c + f * 11.0, c - f * 7.0 + cote * 7.0, c - f * 3.0, c - f * 7.0 - cote * 7.0])
	draw_colored_polygon(fleche, Color(1.0, 0.85, 0.2))
	fleche.append(fleche[0])
	draw_polyline(fleche, ENCRE, 1.5, true)

	# Le nord et l'echelle, en bas a gauche.
	var n := Vector2(28.0, COTE - 58.0)
	draw_colored_polygon(PackedVector2Array([n + Vector2(0, -14), n + Vector2(-7, 6), n + Vector2(7, 6)]), Color(0.8, 0.25, 0.2))
	_ecrire(police, n + Vector2(0, -22.0), "N", 14, ENCRE)
	var debut := Vector2(18.0, COTE - 22.0)
	var longueur := 50.0 / ETENDUE * COTE
	draw_line(debut, debut + Vector2(longueur, 0), ENCRE, 3.0)
	draw_line(debut + Vector2(0, -4), debut + Vector2(0, 4), ENCRE, 2.0)
	draw_line(debut + Vector2(longueur, -4), debut + Vector2(longueur, 4), ENCRE, 2.0)
	_ecrire(police, debut + Vector2(longueur / 2.0, -8.0), "50 m", 12, ENCRE)

	# Le titre et la touche pour fermer.
	_ecrire(police, Vector2(COTE / 2.0, 18.0), "Carte de l'île", 18, ENCRE)
	_ecrire(police, Vector2(COTE - 70.0, COTE - 14.0), "M ou Échap : fermer", 12, ENCRE)


func positions_troupeaux() -> Array[Vector3]:
	var l: Array[Vector3] = []
	var faune: Node = monde.get_node_or_null("Faune")
	if faune != null:
		for t: Dictionary in faune.troupeaux:
			l.append(faune.position_troupeau(t))
	return l


func _mission_prete() -> bool:
	var m: Dictionary = habitants.mission()
	return joueur.sac.compte(m["objet"]) >= m["nombre"]


func _ecrire(police: Font, centre: Vector2, texte: String, taille: int, couleur: Color) -> void:
	# Texte centre sur "centre", detoure de papier pour rester lisible sur
	# le relief.
	var largeur := police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x
	var p := centre + Vector2(-largeur / 2.0, police.get_ascent(taille) / 2.0 - 2.0)
	draw_string_outline(police, p, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 4, Color(PAPIER, 0.75))
	draw_string(police, p, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, couleur)
