// Contrat LightMap de NeL : UV0 diffuse, UV1 lightmaps, texture * somme.
// Les couleurs de sommets et l'eclairage dynamique ne sont pas reappliques.
uniform sampler2D diffuse : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D lightmap_0 : filter_linear, repeat_enable;
uniform sampler2D lightmap_1 : filter_linear, repeat_enable;
uniform sampler2D lightmap_2 : filter_linear, repeat_enable;
uniform vec3 facteur_0 = vec3(1.0);
uniform vec3 facteur_1 = vec3(1.0);
uniform vec3 facteur_2 = vec3(1.0);
uniform vec3 lmc_ambient_0 = vec3(0.0);
uniform vec3 lmc_ambient_1 = vec3(0.0);
uniform vec3 lmc_ambient_2 = vec3(0.0);
uniform vec3 lmc_diffuse_0 = vec3(1.0);
uniform vec3 lmc_diffuse_1 = vec3(1.0);
uniform vec3 lmc_diffuse_2 = vec3(1.0);
uniform float gain = 1.0;
uniform bool alpha_test = false;
uniform float seuil_alpha = 0.5;
uniform float facteur_alpha = 1.0;

void fragment() {
	vec4 couleur = texture(diffuse, UV);
	if (alpha_test && couleur.a * facteur_alpha < seuil_alpha) {
		discard;
	}
	vec3 lumiere = (lmc_ambient_0 + lmc_diffuse_0 * texture(lightmap_0, UV2).rgb) * facteur_0
		+ (lmc_ambient_1 + lmc_diffuse_1 * texture(lightmap_1, UV2).rgb) * facteur_1
		+ (lmc_ambient_2 + lmc_diffuse_2 * texture(lightmap_2, UV2).rgb) * facteur_2;
	ALBEDO = couleur.rgb * clamp(lumiere * gain, vec3(0.0), vec3(1.0));
}
