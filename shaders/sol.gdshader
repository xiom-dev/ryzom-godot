// Sol de l'ile : herbe, sable des plages, roche des pentes raides, et sous
// l'eau la "lumiere dansante" (les reflets du soleil a travers les vagues).
//
// Chaque matiere vient de 3 photos (textures libres, voir
// textures/SOURCES.md) :
//   - couleur : la photo elle-meme ;
//   - relief  : une "normal map", qui dit dans quelle direction penche chaque
//               pixel ; la lumiere s'y accroche comme sur de vraies bosses ;
//   - ARM     : 3 cartes rangees dans les canaux rouge/vert/bleu de la meme
//               image (R = creux sombres, G = rugosite, B = metal).
// Le melange depend de la hauteur et de la pente de chaque point, un peu
// comme une regle CSS qui choisirait un background selon la position.
shader_type spatial;

group_uniforms herbe;
uniform sampler2D herbe_couleur : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D herbe_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D herbe_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float herbe_taille = 3.0;         // metres couverts par une image
uniform vec3 herbe_teinte_1 : source_color = vec3(0.55, 0.95, 0.6);
uniform vec3 herbe_teinte_2 : source_color = vec3(0.68, 1.0, 0.55);

group_uniforms sable;
uniform sampler2D sable_couleur : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sable_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sable_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float sable_taille = 4.0;
uniform vec3 sable_teinte : source_color = vec3(1.25, 1.2, 1.1);

group_uniforms roche;
uniform sampler2D roche_couleur : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roche_taille = 6.0;

group_uniforms;
uniform float force_relief = 1.0;
uniform float niveau_eau = -1.0;
uniform float force_reflets = 0.6;

varying vec3 pos_monde;
varying vec3 normale_monde;

// Nombre pseudo-aleatoire entre 0 et 1, toujours le meme pour un point donne.
float hasard(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hasard2(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Bruit doux : des taches qui varient progressivement.
float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), u.x),
			mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Reseau de cellules qui bougent : on eclaire les frontieres entre cellules,
// ce qui dessine des lignes claires entrelacees, comme les reflets du
// soleil sur un fond marin.
float reseau(vec2 p, float t) {
	vec2 cellule = floor(p);
	vec2 local = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 voisin = vec2(float(x), float(y));
			vec2 h = hasard2(cellule + voisin);
			vec2 point = voisin + 0.5 + 0.4 * sin(t + 6.2831 * h);
			float d = length(point - local);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return 1.0 - smoothstep(0.0, 0.15, d2 - d1);
}

// Lit une normal map et rend sa "pente" (rouge = vers la droite de l'image,
// vert = vers le haut de l'image). Le bleu est recalcule : l'import
// compresse les normal maps en 2 canaux seulement.
vec2 pente_image(sampler2D carte, vec2 uv) {
	return texture(carte, uv).rg * 2.0 - 1.0;
}

// Une matiere vue de dessus : l'image est posee a plat, comme un carrelage.
// Pour casser la repetition du carrelage, on melange la meme image a une
// echelle 3,7 fois plus grande (decalee).
vec3 couleur_dessus(sampler2D carte, vec2 p, float taille, float loin) {
	vec3 pres = texture(carte, p / taille).rgb;
	vec3 large = texture(carte, p / (taille * 3.7) + 0.37).rgb;
	return mix(pres, large, mix(0.25, 0.6, loin));
}

// Relief vu de dessus : le droite de l'image = +x du monde ; Godot lit les
// images de haut en bas, donc le haut de l'image = -z du monde.
vec3 relief_dessus(sampler2D carte, vec2 p, float taille) {
	vec2 r = pente_image(carte, p / taille);
	return vec3(r.x, 0.0, -r.y);
}

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(normale_monde);
	float pente = 1.0 - n.y;
	// 0 de pres, 1 au-dela de 60 m : de loin, moins de relief (sinon ca
	// scintille) et plus de grande echelle (sinon le carrelage se voit).
	float loin = smoothstep(10.0, 60.0, length(pos_monde - CAMERA_POSITION_WORLD));
	float b = bruit(pos_monde.xz * 0.05) * 0.65 + bruit(pos_monde.xz * 0.21) * 0.35;

	// Herbe et sable : images posees a plat.
	vec3 herbe = couleur_dessus(herbe_couleur, pos_monde.xz, herbe_taille, loin)
			* mix(herbe_teinte_1, herbe_teinte_2, b);
	vec3 sable = couleur_dessus(sable_couleur, pos_monde.xz, sable_taille, loin) * sable_teinte;
	// Sable mouille (plus sombre) pres de l'eau et dessous.
	sable *= mix(1.0, 0.7, smoothstep(niveau_eau + 0.4, niveau_eau - 0.3, pos_monde.y));
	vec3 arm_herbe = texture(herbe_arm, pos_monde.xz / herbe_taille).rgb;
	vec3 arm_sable = texture(sable_arm, pos_monde.xz / sable_taille).rgb;
	vec3 rel_herbe = relief_dessus(herbe_relief, pos_monde.xz, herbe_taille);
	vec3 rel_sable = relief_dessus(sable_relief, pos_monde.xz, sable_taille);

	// Sable sous 0 m (plages et fonds), avec un bord irregulier.
	float k_sable = 1.0 - smoothstep(-0.5, -0.15, pos_monde.y + (b - 0.5) * 0.3);
	vec3 c = mix(herbe, sable, k_sable);
	vec3 arm = mix(arm_herbe, arm_sable, k_sable);
	vec3 relief = mix(rel_herbe, rel_sable, k_sable);

	// Roche sur les pentes raides : l'image est projetee sur les 3 axes et
	// les 3 projections sont melangees selon l'orientation du sol, sinon
	// elle serait etiree sur les pentes (projection "triplanaire").
	float k_roche = smoothstep(0.22, 0.4, pente);
	if (k_roche > 0.0) {
		vec3 w = pow(abs(n), vec3(4.0));
		w /= w.x + w.y + w.z;
		vec2 uv_x = vec2(pos_monde.z, -pos_monde.y) / roche_taille;
		vec2 uv_y = pos_monde.xz / roche_taille;
		vec2 uv_z = vec2(pos_monde.x, -pos_monde.y) / roche_taille;
		vec3 roche = texture(roche_couleur, uv_x).rgb * w.x
				+ texture(roche_couleur, uv_y).rgb * w.y
				+ texture(roche_couleur, uv_z).rgb * w.z;
		vec3 arm_roche = texture(roche_arm, uv_x).rgb * w.x
				+ texture(roche_arm, uv_y).rgb * w.y
				+ texture(roche_arm, uv_z).rgb * w.z;
		vec2 rx = pente_image(roche_relief, uv_x);
		vec2 ry = pente_image(roche_relief, uv_y);
		vec2 rz = pente_image(roche_relief, uv_z);
		vec3 rel_roche = vec3(0.0, rx.y, rx.x) * w.x
				+ vec3(ry.x, 0.0, -ry.y) * w.y
				+ vec3(rz.x, rz.y, 0.0) * w.z;
		c = mix(c, roche * (0.85 + 0.3 * b), k_roche);
		arm = mix(arm, arm_roche, k_roche);
		relief = mix(relief, rel_roche, k_roche);
	}

	ALBEDO = c;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = arm.g;
	// Le relief penche la normale du terrain ; NORMAL attend une direction
	// vue depuis la camera, d'ou la conversion par VIEW_MATRIX.
	vec3 n_finale = normalize(n + relief * force_relief * mix(1.0, 0.3, loin));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_finale, 0.0)).xyz);

	// Sous l'eau : reflets dansants, plus faibles en profondeur, nuls au
	// bord (sur les 50 premiers centimetres).
	float profondeur = niveau_eau - pos_monde.y;
	if (profondeur > 0.0) {
		float k = reseau(pos_monde.xz * 0.45, TIME * 0.9) * 0.6
				+ reseau(pos_monde.xz * 0.8 + 3.1, TIME * 1.2) * 0.4;
		EMISSION = vec3(0.55, 0.85, 1.0) * k * force_reflets
				* exp(-profondeur * 0.12) * smoothstep(0.0, 0.5, profondeur);
	}
}
