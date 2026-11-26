shader_type spatial;
// Essai 5, niveau 2 " ameliore " : a partir des memes textures natives.
// Normales tirees des deux cartes de vagues (defilement en sens differents),
// melange reflet / couleur de l'eau selon l'angle de vue (Fresnel), reflet du
// soleil, eau plus transparente vue de pres et de haut, plus opaque en rasant.
// Rendu Compatibility (OpenGL 3.3).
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
uniform vec3 couleur_soleil : source_color = vec3(1.0, 0.95, 0.8);
uniform vec3 vers_soleil = vec3(0.0, 0.7, 0.7);
uniform float echelle_uv = 0.05;
uniform float echelle_reflet = 0.5;
uniform float distorsion = 0.08;
uniform float force_normale = 2.5;
uniform float amplitude_vagues = 0.25;
uniform vec2 vitesse_deplacement = vec2(0.013, 0.021);
// Position et normale dans le monde, du vertex au fragment.
varying vec3 position_monde;
varying vec3 normale_monde;
uniform float distance_transparence = 60.0;

void vertex() {
	vec2 uv = UV + vitesse_deplacement * TIME;
	float h = textureLod(deplace, uv, 0.0).r;
	VERTEX.y += (h - 0.5) * amplitude_vagues;
	position_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 V = normalize(CAMERA_POSITION_WORLD - position_monde);
	// Normales depuis les deux cartes de vagues, defilant en sens opposes.
	vec2 uv0 = UV * echelle_uv + vec2(TIME * 0.021, TIME * 0.013);
	vec2 uv1 = UV * echelle_uv * 1.7 + vec2(-TIME * 0.017, TIME * 0.026);
	vec2 e = vec2(0.008, 0.0);
	vec2 g0 = vec2(texture(bump0, uv0).r - texture(bump0, uv0 + e).r,
	               texture(bump0, uv0 + e.yx).r - texture(bump0, uv0 + e.yx + e).r);
	vec2 g1 = vec2(texture(bump1, uv1).r - texture(bump1, uv1 + e).r,
	               texture(bump1, uv1 + e.yx).r - texture(bump1, uv1 + e.yx + e).r);
	vec2 g = (g0 + g1) * force_normale;
	vec3 N = normalize(normale_monde + vec3(-g.x, 0.0, -g.y));
	// Fresnel : reflet dominant en rasant, couleur de l'eau de face.
	float fresnel = pow(1.0 - max(dot(N, V), 0.0), 5.0);
	fresnel = mix(0.04, 1.0, fresnel);
	vec3 R = reflect(-V, N);
	vec2 env_uv = R.xz * echelle_reflet + 0.5 + g * distorsion;
	vec3 reflet;
	if (camera_sous_eau) {
		reflet = texture(envmap_dessous, env_uv).rgb;
	} else {
		reflet = mix(texture(envmap_jour, env_uv).rgb, texture(envmap_nuit, env_uv).rgb, facteur_nuit);
	}
	// Reflet du soleil (Blinn).
	vec3 H = normalize(V + vers_soleil);
	float spec = pow(max(dot(N, H), 0.0), 64.0);
	ALBEDO = mix(couleur_profonde, reflet, fresnel) + couleur_soleil * spec * 0.8;
	// Transparente vue de haut et de pres, opaque en rasant.
	float distance_vue = length(CAMERA_POSITION_WORLD - position_monde);
	float haut = max(dot(N, V), 0.0);
	float pres = clamp(1.0 - distance_vue / distance_transparence, 0.0, 1.0);
	ALPHA = mix(0.95, 0.35, max(haut, pres * 0.5));
	ROUGHNESS = 0.08;
}
