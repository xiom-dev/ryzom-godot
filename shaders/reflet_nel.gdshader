shader_type spatial;
render_mode cull_back, specular_disabled;

uniform sampler2D diffuse : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform samplerCube reflet : source_color, filter_linear_mipmap;
uniform float intensite_reflet : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 couleur = texture(diffuse, UV);
	ALBEDO = couleur.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	vec3 direction_reflet = reflect(-normalize(VIEW), normalize(NORMAL));
	// Specular NeL : l'alpha de la diffuse module l'ajout de la cubemap.
	// Aucune ecriture de ALPHA : la surface reste opaque et recoit les ombres.
	EMISSION = texture(reflet, direction_reflet).rgb * couleur.a * intensite_reflet;
}
