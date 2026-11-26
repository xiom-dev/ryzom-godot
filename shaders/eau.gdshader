// Surface de l'eau : vagues qui bougent, petites rides, couleur selon
// l'epaisseur d'eau (claire et transparente pres du bord, bleu profond au
// large), et vue d'en dessous quand on plonge.
shader_type spatial;
// cull_disabled : la face se voit aussi d'en dessous (par defaut une face
// n'est dessinee que d'un seul cote).
render_mode cull_disabled;

uniform vec3 couleur_claire : source_color = vec3(0.12, 0.58, 0.58);
uniform vec3 couleur_profonde : source_color = vec3(0.02, 0.20, 0.30);
// Vue d'en dessous : le ciel a travers la "fenetre" au-dessus de soi, et
// ailleurs le reflet sombre du fond (voir plus bas).
uniform vec3 couleur_fenetre : source_color = vec3(0.75, 0.92, 0.95);
uniform vec3 couleur_reflet : source_color = vec3(0.05, 0.22, 0.27);
// Rides fines (carte de relief en bruit, donnee par monde.tscn), vues
// seulement d'en dessous.
uniform sampler2D rides : hint_normal, filter_linear_mipmap, repeat_enable;
// Clarte du jour (donnee par ciel.gd via eau.gd) : la nuit, le dessous de
// la surface ne doit plus briller.
uniform float clarte = 1.0;
uniform float amplitude = 0.08;   // hauteur des vagues, en m
// La profondeur de la scene deja dessinee derriere l'eau : sert a mesurer
// l'epaisseur d'eau traversee par le regard.
uniform sampler2D profondeur_ecran : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 pos_monde;
varying vec3 normale_monde;     // penchee par les vagues, dans le repere du monde

// Un train de vagues : rend (hauteur, pente en x, pente en z).
vec3 onde(vec2 p, float t, vec2 direction, float longueur, float amp) {
	float k = 6.2831 / longueur;
	vec2 d = normalize(direction);
	// Vitesse d'une vague en eau profonde : plus elle est longue, plus elle
	// va vite.
	float phase = k * (dot(d, p) - t * sqrt(9.8 / k));
	return vec3(amp * sin(phase), amp * k * cos(phase) * d);
}

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 v = onde(pos_monde.xz, TIME, vec2(1.0, 0.3), 16.0, amplitude)
			+ onde(pos_monde.xz, TIME, vec2(-0.4, 1.0), 11.0, amplitude * 0.6)
			+ onde(pos_monde.xz, TIME, vec2(0.7, -0.8), 10.0, amplitude * 0.4);
	VERTEX.y += v.x;
	NORMAL = normalize(vec3(-v.y, 1.0, -v.z));
	normale_monde = NORMAL;
}

void fragment() {
	// Petites rides : on penche un peu la normale, sans ajouter de sommets.
	vec2 p = pos_monde.xz;
	float t = TIME;
	vec2 ride = vec2(sin(p.x * 1.7 + t * 1.9) + sin((p.x + p.y) * 2.9 - t * 2.3) * 0.5,
			sin(p.y * 1.9 - t * 1.6) + sin((p.x - p.y) * 3.1 + t * 2.1) * 0.5) * 0.05;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(ride.x, 0.0, ride.y, 0.0)).xyz);

	if (FRONT_FACING) {
		// Vue d'au-dessus : epaisseur d'eau = distance entre la surface et le
		// fond vu a travers elle.
		float d_scene = texture(profondeur_ecran, SCREEN_UV).r;
		vec4 vue = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d_scene, 1.0);
		vue.xyz /= vue.w;
		float epaisseur = max(VERTEX.z - vue.z, 0.0);
		float f = 1.0 - exp(-epaisseur * 0.3);
		ALBEDO = mix(couleur_claire, couleur_profonde, f);
		// Ecrire ALPHA rend le materiau transparent (comme opacity en CSS).
		ALPHA = mix(0.3, 0.9, f);
		SPECULAR = 0.6;
	} else {
		// Vue d'en dessous, comme sous une vraie surface : le ciel ne se voit
		// qu'a travers une "fenetre" au-dessus de soi. Au-dela de 49 degres de
		// la verticale, la lumiere ne sort plus de l'eau : la surface fait
		// miroir et renvoie le bleu sombre du fond. Les vagues et les rides
		// penchent la surface par endroits, alors la fenetre se decoupe en
		// taches claires et sombres qui bougent, d'autant plus grandes que la
		// surface est proche : c'est ce motif qui montre a quelle distance
		// elle est (comme le grain d'un mur dit s'il est pres ou loin).
		vec2 r1 = texture(rides, p / 7.0 + t * vec2(0.020, 0.013)).xy * 2.0 - 1.0;
		vec2 r2 = texture(rides, p / 2.5 - t * vec2(0.017, 0.031)).xy * 2.0 - 1.0;
		vec2 pente = (r1 + 0.6 * r2) * 0.35 + ride;
		vec3 n = normalize(normale_monde + vec3(pente.x, 0.0, pente.y));
		vec3 regard = normalize(pos_monde - CAMERA_POSITION_WORLD);
		// c = cosinus de l'angle entre le regard et la verticale de la
		// surface : 1 droit au-dessus, 0,66 au bord de la fenetre.
		float c = dot(regard, n);
		float fenetre = smoothstep(0.60, 0.70, c);
		float bord = exp(-pow((c - 0.66) / 0.05, 2.0));    // filet clair au bord
		// Couleur "lumineuse" (EMISSION) : elle ne depend pas du soleil, qui
		// eclaire l'autre face.
		ALBEDO = vec3(0.0);
		EMISSION = (mix(couleur_reflet, couleur_fenetre * 1.6, fenetre) + couleur_fenetre * bord * 0.5) * clarte;
		ALPHA = mix(0.95, 0.45, fenetre);
		SPECULAR = 0.0;
	}
	ROUGHNESS = 0.04;
}
