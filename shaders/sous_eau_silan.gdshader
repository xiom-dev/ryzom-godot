shader_type spatial;
// Essai 5 : passe plein ecran sous l'eau (niveaux 1 et 2, camera dans une Eau,
// couche 2). Teinte et assombrissement avec la distance (profondeur lue dans
// la texture de profondeur), ondulation legere de l'image au niveau 2.
// Le quad est place par le shader ; rien n'existe hors de l'eau (le script
// detruit le nud). Rendu Compatibility (OpenGL 3.3).
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix, fog_disabled;

uniform sampler2D profondeur : hint_depth_texture, filter_nearest;
uniform sampler2D reflet_dessous : filter_linear, repeat_enable;
uniform vec4 teinte : source_color = vec4(0.015, 0.09, 0.11, 1.0);
uniform float densite = 0.05;      // attenuation par metre sous l'eau
uniform float ondulation = 0.0;    // 0 au niveau 1, > 0 au niveau 2
uniform float distance_max = 120.0;
// Hauteur de la surface de l'eau qui contient la camera (posee par le script).
uniform float hauteur_surface = 0.0;

void vertex() {
	// Triangle plein ecran : la position ne depend pas de la camera.
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	if (ondulation > 0.0) {
		uv += vec2(sin(uv.y * 40.0 + TIME * 2.0), cos(uv.x * 36.0 - TIME * 1.7)) * ondulation;
	}
	float d = texture(profondeur, uv).r;
	// Convention OpenGL du rendu Compatibility (comme brouillard_silan).
	vec4 vue = INV_PROJECTION_MATRIX * vec4(vec3(uv, d) * 2.0 - 1.0, 1.0);
	vue.xyz /= vue.w;
	vec3 cible = (INV_VIEW_MATRIX * vec4(vue.xyz, 1.0)).xyz;
	vec3 regard = cible - CAMERA_POSITION_WORLD;
	float dist = length(regard);
	// La surface n'ecrit pas la profondeur : vers le haut, on s'arrete a elle.
	if (regard.y > 0.0) {
		dist = min(dist, (hauteur_surface - CAMERA_POSITION_WORLD.y) * dist / regard.y);
	}
	dist = clamp(dist, 0.0, distance_max);
	float a = 1.0 - exp(-densite * dist);
	// Legere variation de teinte avec le reflet " dessous ".
	vec3 reflet = texture(reflet_dessous, uv * 3.0 + vec2(TIME * 0.01)).rgb;
	ALBEDO = mix(teinte.rgb, teinte.rgb * reflet * 2.0, 0.25);
	ALPHA = a * 0.9;
}
