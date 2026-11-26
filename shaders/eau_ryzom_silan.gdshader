shader_type spatial;
// Essai 5, niveau 1 " comme Ryzom " : reproduction du CWaterShape NeL lu dans
// ryzomcore main/atys-live (water_shape.cpp, water_model.cpp) :
// - reflet R = 2(N.V)N - V, uv d'envmap centree et mise a l'echelle
//   (water_shape.cpp : MAD o[TEX2], R0, c[8], c[8] -> uv = R.xz * echelle + 0.5) ;
// - deux cartes de vagues (bumpMap0/1) qui defilent en sens opposes et
//   decalent la lecture du reflet ;
// - envmap jour/nuit melangees (CTextureBlend), envmap " dessous " quand la
//   camera est sous l'eau (water_model.cpp : isAbove = obsPos.z > zHeight) ;
// - transparence srcalpha/invsrcalpha. Rendu Compatibility (OpenGL 3.3).
render_mode cull_disabled, blend_mix;

uniform sampler2D envmap_jour : filter_linear_mipmap, repeat_enable;
uniform sampler2D envmap_nuit : filter_linear_mipmap, repeat_enable;
uniform sampler2D envmap_dessous : filter_linear_mipmap, repeat_enable;
uniform sampler2D bump0 : filter_linear_mipmap, repeat_enable;
uniform sampler2D bump1 : filter_linear_mipmap, repeat_enable;
uniform sampler2D deplace : filter_linear_mipmap, repeat_enable;
uniform float facteur_nuit = 0.25;
uniform bool camera_sous_eau = false;
uniform vec3 couleur_profonde : source_color = vec3(0.02, 0.12, 0.13);
uniform float echelle_uv = 0.05;       // UV monde -> UV texture (1 / 20 m)
uniform float echelle_reflet = 0.5;    // uv envmap = R.xz * echelle + 0.5
uniform float distorsion = 0.06;       // decalage du reflet par les vagues
uniform float amplitude_vagues = 0.25; // deplacement vertical (m)
uniform vec2 vitesse_deplacement = vec2(0.013, 0.021);
// Position et normale dans le monde, du vertex au fragment.
varying vec3 position_monde;
varying vec3 normale_monde;

void vertex() {
	// Vagues : la carte de deplacement defile (chez NeL elle alimente la
	// CWaterHeightMap lue au sommet ; ici lecture directe).
	vec2 uv = UV + vitesse_deplacement * TIME;
	float h = textureLod(deplace, uv, 0.0).r;
	VERTEX.y += (h - 0.5) * amplitude_vagues;
	position_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 V = normalize(CAMERA_POSITION_WORLD - position_monde);
	vec3 N = normalize(normale_monde);
	// Deux lectures de la carte de vagues, en sens opposes (bumpMap0/1).
	vec2 uv0 = UV * echelle_uv + vec2(TIME * 0.021, TIME * 0.013);
	vec2 uv1 = UV * echelle_uv * 1.7 + vec2(-TIME * 0.017, TIME * 0.026);
	float h0 = texture(bump0, uv0).r;
	float h1 = texture(bump1, uv1).r;
	vec2 delta = vec2(h0 - texture(bump0, uv0 + vec2(0.01, 0.0)).r,
	                  h1 - texture(bump1, uv1 + vec2(0.0, 0.01)).r);
	// Reflet : uv d'envmap centree, mise a l'echelle, distordue par les vagues.
	vec3 R = reflect(-V, N);
	vec2 env_uv = R.xz * echelle_reflet + 0.5 + delta * distorsion;
	vec3 reflet;
	if (camera_sous_eau) {
		reflet = texture(envmap_dessous, env_uv).rgb;
	} else {
		reflet = mix(texture(envmap_jour, env_uv).rgb, texture(envmap_nuit, env_uv).rgb, facteur_nuit);
	}
	// Melange reflet / couleur de l'eau selon l'angle de vue (rasant = reflet).
	float rasant = 1.0 - max(dot(N, V), 0.0);
	ALBEDO = mix(couleur_profonde, reflet, clamp(0.25 + rasant, 0.0, 1.0));
	ROUGHNESS = 0.15;
	ALPHA = 0.85;
}
