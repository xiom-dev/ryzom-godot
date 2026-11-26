// Sol en damier : sans repere au sol, on ne voit pas qu'on avance.
// Un shader est un petit programme execute par la carte graphique pour
// chaque pixel ; ici il choisit l'une des deux couleurs selon la case.
shader_type spatial;

uniform vec3 couleur_a : source_color = vec3(0.34, 0.47, 0.27);
uniform vec3 couleur_b : source_color = vec3(0.29, 0.41, 0.23);
uniform float taille_case = 2.0;

varying vec3 position_monde;

void vertex() {
	// Position dans le monde (et pas sur le maillage) : les cases restent
	// fixes meme si on agrandit ou deplace le sol.
	position_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 caseXY = floor(position_monde.xz / taille_case);
	float alterne = mod(caseXY.x + caseXY.y, 2.0);
	ALBEDO = mix(couleur_a, couleur_b, alterne);
	ROUGHNESS = 0.9;
}
