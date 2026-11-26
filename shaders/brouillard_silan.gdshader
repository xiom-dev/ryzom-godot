shader_type spatial;
// Essai 2 du banc d'essai (Winch Gate) : brouillard dynamique et dense.
// Une seule passe sur toute l'image, apres le decor opaque : la profondeur
// donne la position de chaque pixel dans le monde, puis quelques pas le long
// du rayon cumulent un brouillard qui s'epaissit pres du sol et forme des
// nappes poussees par le vent. Rendu Compatibility (OpenGL 3.3).
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix, fog_disabled;

uniform sampler2D profondeur : hint_depth_texture, filter_nearest;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.74, 0.78, 0.77);
uniform vec3 couleur_soleil : source_color = vec3(1.0, 0.93, 0.78);
uniform vec3 vers_soleil = vec3(0.0, 0.7, 0.7);
// Densite par metre au niveau du sol de reference.
uniform float densite = 0.09;
// Altitude du fond du brouillard et epaisseur de la couche (m).
uniform float hauteur_base = 4.0;
uniform float epaisseur = 14.0;
uniform float distance_max = 320.0;
// Vent (m/s) et taille des nappes (1 / m).
uniform vec2 vent = vec2(1.2, 0.5);
uniform float echelle_nappes = 0.012;
uniform float contraste = 0.75;
// Pas le long du rayon : 3 en reglage bas, 6 en haut.
uniform int pas = 6;

void vertex() {
	// Triangle plein ecran : la position ne depend pas de la camera.
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float d = texture(profondeur, SCREEN_UV).r;
	// Convention OpenGL du rendu Compatibility (verifiee le 17/11).
	vec4 vue = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, d) * 2.0 - 1.0, 1.0);
	vue.xyz /= vue.w;
	vec3 cible = (INV_VIEW_MATRIX * vec4(vue.xyz, 1.0)).xyz;
	vec3 oeil = CAMERA_POSITION_WORLD;
	vec3 rayon = cible - oeil;
	float longueur = min(length(rayon), distance_max);
	vec3 dir = rayon / max(length(rayon), 0.001);
	// Epaisseur selon l'altitude, calculee exactement le long du rayon
	// (densite * exp(-(y - base) / epaisseur)) : ni pas ni bandes.
	float depart = exp(-(oeil.y - hauteur_base) / epaisseur);
	float hauteur = abs(dir.y) > 0.0001
		? depart * (1.0 - exp(-longueur * dir.y / epaisseur)) * epaisseur / dir.y
		: depart * longueur;
	// Nappes : bruit lu en quelques points repartis A L'INTERIEUR du rayon,
	// sans ponderation. Pour le sol, ces points glissent en douceur d'un pixel
	// a l'autre. Les essais precedents faisaient des rideaux (points a distance
	// fixe, souvent sous le sol) ou des halos (ponderation par la profondeur).
	// Vers le haut, les points s'arretent au sommet de la couche : le bruit est
	// lu sur un plan, comme un plafond, et non en etoile autour de l'oeil.
	float longueur_nappes = longueur;
	if (dir.y > 0.0001) {
		longueur_nappes = min(longueur, max((hauteur_base + 2.0 * epaisseur - oeil.y) / dir.y, 1.0));
	}
	float somme = 0.0;
	for (int i = 0; i < 8; i++) {
		if (i >= pas) {
			break;
		}
		vec3 p = oeil + dir * longueur_nappes * ((float(i) + 0.5) / float(pas));
		vec2 uv = (p.xz + vent * TIME) * echelle_nappes;
		float n = texture(bruit, uv).r * 0.65 + texture(bruit, uv * 2.7 + vec2(0.37, 0.11) * TIME * echelle_nappes).r * 0.35;
		somme += mix(1.0, smoothstep(0.3, 0.75, n) * 1.8, contraste);
	}
	float optique = densite * hauteur * somme / float(pas);
	float soleil = pow(max(dot(dir, normalize(vers_soleil)), 0.0), 6.0);
	ALBEDO = mix(couleur, couleur_soleil, soleil * 0.6);
	ALPHA = 1.0 - exp(-optique);
}
