// Herbe dense qui ondule (voir scripts/herbe.gd).
//
// Un seul MultiMesh de touffes, place entierement par la carte graphique :
// chaque exemplaire a une case fixe dans une grille de cote "cote" metres.
// La grille se repete a l'infini (comme une image de fond CSS en
// "repeat"), et chaque touffe prend la copie de sa case la plus proche de
// la camera : en avancant, les touffes laissees derriere reapparaissent
// devant, sans jamais glisser sur le sol. Le processeur n'a rien a faire
// d'une image a l'autre.
//
// Pour chaque touffe : hauteur du sol lue dans l'image des hauteurs du
// terrain, pas d'herbe sur le sable, la roche (pente) et les zones
// reservees ; moins de touffes au loin (mais plus larges), et elles
// rapetissent jusqu'a disparaitre au bord du cercle. Le vent : une grande
// vague (les rafales) qui avance sur la prairie, plus un frisson. Ce qui
// marche dedans (le perso, le dragon pose) couche les brins.

shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, diffuse_lambert_wrap;

uniform sampler2D hauteurs : filter_linear, repeat_disable;
uniform float taille_terrain = 401.0;       // pixels par cote (1 px = 1 m)
uniform vec3 centre;                        // la camera
uniform float pas = 0.5;                    // ecart entre touffes (m)
uniform int par_cote = 144;                 // touffes par cote de la grille
uniform float rayon = 36.0;                 // au-dela : plus d'herbe
uniform float hauteur_herbe = 1.0;          // les saisons la font varier
uniform vec4 pousseurs[2];                  // x, y, z, rayon
uniform vec4 sans_herbe[8];                 // x, z, rayon (rayon 0 : inutilise)
uniform vec4 rectangle_sans_herbe;          // x min, z min, x max, z max
uniform vec2 vent_direction = vec2(0.8, 0.6);
uniform float vent_force = 0.5;
// Couleur moyenne de l'image d'herbe du sol, teintee comme lui (les
// teintes suivent les saisons) : les brins se fondent dans le sol.
uniform vec3 couleur_sol : source_color = vec3(0.601, 0.523, 0.359);
uniform vec3 teinte_1 : source_color = vec3(0.55, 0.95, 0.6);
uniform vec3 teinte_2 : source_color = vec3(0.68, 1.0, 0.55);

varying float v_haut;        // 0 au pied du brin, 1 a la pointe
varying vec3 v_couleur;
varying vec3 v_normale;      // en espace vue

// Memes fonctions de hasard que sol.gdshader : les taches de couleur et
// de sable tombent aux memes endroits que sur le sol.
float hasard(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hasard2(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), u.x),
			mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), u.x), u.y);
}

float sol(vec2 xz) {
	// Pixel i <-> x = i - 200 (centre du pixel), comme dans terrain.gd.
	vec2 uv = (xz + (taille_terrain - 1.0) * 0.5 + 0.5) / taille_terrain;
	return textureLod(hauteurs, uv, 0.0).r;
}

void vertex() {
	// 1) Ou est cette touffe ?
	float cote = float(par_cote) * pas;
	vec2 grille = vec2(float(INSTANCE_ID % par_cote), float(INSTANCE_ID / par_cote));
	vec2 place = (grille + 0.5) * pas - cote * 0.5;
	vec2 ici = place + cote * round((centre.xz - place) / cote);
	vec2 cellule = floor(ici / pas);            // numero de case, stable
	vec2 h2 = hasard2(cellule);
	vec2 pied = ici + (h2 - 0.5) * pas * 0.9;
	float h = sol(pied);

	// 2) Y en a-t-il ici, et de quelle taille ?
	float b = bruit(pied * 0.05) * 0.65 + bruit(pied * 0.21) * 0.35;
	float pente = length(vec2(sol(pied + vec2(0.7, 0.0)) - sol(pied - vec2(0.7, 0.0)),
			sol(pied + vec2(0.0, 0.7)) - sol(pied - vec2(0.0, 0.7)))) / 1.4;
	float densite = smoothstep(-0.3, -0.08, h + (b - 0.5) * 0.3)     // pas sur le sable
			* (1.0 - smoothstep(0.55, 0.8, pente))                   // ni sur la roche
			* mix(0.6, 1.0, smoothstep(0.3, 0.7, b));                // prairie plus ou moins drue
	for (int k = 0; k < 8; k++) {
		vec4 z = sans_herbe[k];
		if (z.z > 0.0) {
			densite *= smoothstep(z.z, z.z + 0.6, distance(pied, z.xy));
		}
	}
	vec4 r = rectangle_sans_herbe;
	if (pied.x > r.x && pied.x < r.z && pied.y > r.y && pied.y < r.w) {
		densite = 0.0;
	}
	// Au loin : une touffe sur trois a peine, mais plus large.
	float d = distance(pied, centre.xz);
	float garde = mix(1.0, 0.35, smoothstep(rayon * 0.3, rayon, d));
	float garder = step(hasard(cellule + 17.3), densite * garde);
	float largeur = inversesqrt(garde);
	float taille = garder * hauteur_herbe * mix(0.75, 1.25, b) * mix(0.8, 1.2, h2.y)
			* (1.0 - smoothstep(rayon * 0.8, rayon, d));

	// 3) Le brin : tourne, a la taille de la touffe, plie par le vent.
	float a = h2.x * 6.2832;
	mat2 tourne = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec3 v = VERTEX;
	v.xz = tourne * v.xz * largeur;
	v *= vec3(taille, taille, taille);
	vec3 n = NORMAL;
	n.xz = tourne * n.xz;
	float haut = max(v.y, 0.0);
	vec2 vd = normalize(vent_direction);
	float rafale = bruit(pied * 0.07 - vd * TIME * 1.4);
	float frisson = sin(TIME * 2.6 + dot(pied, vec2(1.7, 1.1)) + UV.x * 6.2832);
	vec2 courbe = vd * vent_force * (0.15 + rafale * 0.85)
			+ vec2(-vd.y, vd.x) * frisson * 0.12 * vent_force + vd * frisson * 0.08 * vent_force;
	// Ce qui marche dans l'herbe la couche, en l'ecartant.
	float couche = 0.0;
	for (int k = 0; k < 2; k++) {
		vec4 p = pousseurs[k];
		vec2 ecart = pied - p.xz;
		float dp = length(ecart);
		if (p.w > 0.0 && dp < p.w && abs(h - p.y) < 1.5) {
			float f = 1.0 - dp / p.w;
			courbe += ecart / max(dp, 0.01) * f * 1.6;
			couche = max(couche, f);
		}
	}
	// Plier : la pointe part de cote (au carre de la hauteur), et le brin
	// baisse d'autant, pour garder a peu pres sa longueur.
	float k_haut = haut * haut / max(0.6 * taille, 0.05);
	vec2 decale = courbe * k_haut;
	v.xz += decale;
	v.y -= min(dot(decale, decale) / max(2.0 * haut, 0.05), haut * 0.7);
	v.y *= 1.0 - couche * 0.6;

	vec3 monde = vec3(pied.x, h - 0.03, pied.y) + v;
	VERTEX = (VIEW_MATRIX * vec4(monde, 1.0)).xyz;
	// Normale tiree vers le ciel : l'herbe s'eclaire comme le sol qu'elle
	// couvre (sinon des brins noirs selon leur orientation).
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), 0.65));
	v_normale = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	NORMAL = v_normale;
	v_haut = UV.y;
	v_couleur = couleur_sol * mix(teinte_1, teinte_2, b) * mix(0.85, 1.12, hasard(cellule + 5.1));
}

void fragment() {
	// Meme normale des deux cotes du brin (Godot retourne celle du dos).
	NORMAL = normalize(v_normale);
	vec3 c = v_couleur * mix(0.45, 1.2, v_haut);
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	AO = mix(0.4, 1.0, v_haut);
	AO_LIGHT_AFFECT = 0.4;
	// Le soleil traverse un peu les brins (contre-jour).
	BACKLIGHT = c * 0.35 * v_haut;
}
