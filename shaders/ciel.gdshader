// Le ciel : degrade du zenith a l'horizon, soleil et lune avec leur halo,
// etoiles la nuit, nuages (texture). Les couleurs et la place des astres
// sont changees au fil de la journee par scripts/ciel.gd.
// Pas de TIME ici : le ciel ne change que quand ciel.gd le demande, et Godot
// ne recalcule la lumiere qu'il renvoie sur la scene qu'a ce moment-la.
shader_type sky;

uniform vec3 haut : source_color = vec3(0.24, 0.44, 0.75);        // zenith
uniform vec3 horizon : source_color = vec3(0.7, 0.8, 0.9);
uniform vec3 sous_horizon : source_color = vec3(0.5, 0.62, 0.7);  // vers le bas
uniform float courbe = 0.15;      // petit = horizon clair etroit, vite bleu au-dessus
uniform sampler2D nuages : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 couleur_nuages : source_color = vec4(1.0, 0.98, 0.95, 0.85);
uniform vec3 vers_soleil = vec3(0.0, 0.6, 0.8);
uniform vec3 couleur_soleil : source_color = vec3(1.0, 0.96, 0.9);
uniform float eclat_soleil = 1.2;
uniform vec3 vers_lune = vec3(0.0, -0.6, -0.8);
uniform vec3 couleur_lune : source_color = vec3(0.75, 0.82, 1.0);
uniform float eclat_lune = 0.0;
uniform float etoiles = 0.0;      // 0 le jour, 1 la nuit
uniform float couverture = 0.0;   // 0 nuages epars, 1 ciel tout couvert (meteo)

// Nombre pseudo-aleatoire entre 0 et 1, toujours le meme pour un meme point.
float hasard(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

// Un astre : disque a bord net, et halo qui s'eteint en s'eloignant.
vec3 astre(vec3 ciel, vec3 oeil, vec3 vers, vec3 couleur, float eclat, float taille, float halo, float disque_max) {
	float a = acos(clamp(dot(normalize(vers), oeil), -1.0, 1.0));
	float disque = 1.0 - smoothstep(taille * 0.85, taille, a);
	vec3 autour = ciel + couleur * eclat * exp(-a / halo);
	return mix(autour, couleur * disque_max, disque * step(0.001, eclat));
}

void sky() {
	vec3 oeil = EYEDIR;
	vec3 ciel;
	if (oeil.y >= 0.0) {
		// Meme calcul que le ciel "procedural" de Godot : 0 a l'horizon, 1 au
		// zenith, avec une courbe.
		float c = 1.0 - acos(clamp(oeil.y, -1.0, 1.0)) / (PI * 0.5);
		ciel = mix(horizon, haut, clamp(1.0 - pow(1.0 - c, 1.0 / courbe), 0.0, 1.0));
	} else {
		float c = clamp(-oeil.y * 4.0, 0.0, 1.0);
		ciel = mix(horizon, sous_horizon, c);
	}

	vec4 n = texture(nuages, SKY_COORDS);
	// Par temps couvert, les trous entre les nuages se bouchent.
	float voile = mix(n.a, 1.0, couverture * 0.9) * couleur_nuages.a;   // les nuages cachent les etoiles

	// Etoiles : le ciel est decoupe en petits cubes ; un cube sur 70 environ
	// contient une etoile, placee au hasard dedans, plus ou moins brillante.
	if (etoiles > 0.0 && oeil.y > 0.0) {
		vec3 p = oeil * 220.0;
		vec3 cube = floor(p);
		float h = hasard(cube);
		if (h > 0.985) {
			vec3 centre = cube + vec3(hasard(cube + 1.7), hasard(cube + 3.1), hasard(cube + 5.3));
			float eclat = (h - 0.985) / 0.015;
			float point = smoothstep(0.38, 0.0, length(p - centre));
			ciel += vec3(0.85, 0.92, 1.0) * point * (0.3 + 1.7 * eclat) * etoiles
					* (1.0 - voile) * smoothstep(0.0, 0.12, oeil.y);
		}
	}

	ciel = astre(ciel, oeil, vers_lune, couleur_lune, eclat_lune, 0.022, 0.05, 1.3);
	ciel = astre(ciel, oeil, vers_soleil, couleur_soleil, eclat_soleil, 0.012, 0.12, 4.0 * eclat_soleil);
	// Nuages epars : ils s'ajoutent au ciel. Ciel couvert : une nappe grise
	// qui le recouvre, soleil compris.
	ciel += n.rgb * couleur_nuages.rgb * voile * (1.0 - couverture);
	ciel = mix(ciel, couleur_nuages.rgb * 0.85, couverture * 0.9);
	COLOR = ciel;
}
