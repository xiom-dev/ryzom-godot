// Brin d'algue qui ondule : le pied reste fixe, la pointe se balance.
// Le mouvement est calcule par la carte graphique, comme une animation CSS
// (@keyframes) qui tournerait toute seule sans JS.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 couleur_pied : source_color = vec3(0.10, 0.22, 0.08);
uniform vec3 couleur_pointe : source_color = vec3(0.38, 0.56, 0.16);
uniform float hauteur = 2.0;   // hauteur du brin dans le maillage, en m

varying float niveau;

void vertex() {
	// niveau : 0 au pied, 1 a la pointe.
	niveau = clamp(VERTEX.y / hauteur, 0.0, 1.0);
	// Le brin s'affine vers la pointe.
	VERTEX.x *= 1.0 - niveau * 0.7;
	// Chaque brin a son propre decalage (tire de sa position dans le monde),
	// sinon toutes les algues bougeraient ensemble comme un seul bloc.
	vec3 origine = MODEL_MATRIX[3].xyz;
	float decalage = origine.x * 0.8 + origine.z * 0.6;
	float souplesse = niveau * niveau;
	VERTEX.x += sin(TIME * 1.1 + decalage) * 0.35 * souplesse;
	VERTEX.z += sin(TIME * 0.8 + decalage * 1.7) * 0.25 * souplesse;
}

void fragment() {
	ALBEDO = mix(couleur_pied, couleur_pointe, niveau);
	ROUGHNESS = 0.8;
}
