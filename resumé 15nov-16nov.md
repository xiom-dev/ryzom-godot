# Ryzom-Godot — résumé des avancées de la démo

Période : du 15 novembre 2026 à 06h27 au 16 novembre 2026.

Ce résumé présente les fonctionnalités ajoutées et les correctifs réalisés
dans la démo Godot de Silan. Les comportements de démonstration sont distingués
des données et animations issues de Ryzom.

## Décor et rendu

- Vérification du sol détaillé sous les bâtiments, barrières et caisses,
  dans les deux profils de textures et lors du passage au rendu lointain.
- Vérification des murs de trois bâtiments avec l'éclairage dynamique retenu.
- Correction de l'échelle du stand à la conversion : conservation de
  l'échelle de placement native. Ses dimensions sont désormais d'environ
  4,63 × 4,48 m au sol et 4,06 m de haut, contre 6,31 m auparavant.
- Contrôle des repères de dix modèles du camp : positions, normales et
  triangles comparés aux données natives sur 8 371 sommets.
- Préparation d'une inspection des reflets de huit matériaux du village,
  avec sélection des surfaces et comparaison des éclairages et textures.

## Personnage zoraï

- Le Zoraï est devenu le personnage principal au lancement de la démo.
  L'arme de départ est rangée ; F11 permet de revenir au personnage du prototype.
- Intégration des déplacements natifs : repos, marche, course, pas latéraux
  gauche/droite et marche arrière. Orientation et cadence des animations
  suivent le déplacement réellement effectué.
- Ajout d'une bascule marche/petit trot sur Verr. Maj. La marche est à
  environ 1,667 m/s, le petit trot à 4 m/s et la course avec Maj à 8 m/s.
- Conservation du personnage zoraï pendant la nage : repos dans l'eau,
  nage avant, rapide et arrière. Les animations natives conservent leur
  hauteur et leur rotation ; les transitions eau/terre ont été contrôlées.
- Onze clips sont accessibles dans l'inspection du personnage.
- Adaptation du saut à partir des poses natives d'entrée dans l'eau.
  Correction de l'aperçu qui s'arrêtait avant la fin du mouvement : lecture
  aller-retour, retour à la pose initiale et possibilité de rejouer le saut.
- Ajustement du saut jouable : phase du mouvement adoucie au sommet,
  réglage de la hauteur et de la gravité pour le franchissement d'obstacles.
- Portage des reflets natifs sur neuf surfaces du personnage : trois
  cubemaps, variantes de la fiche et alpha de la diffuse comme poids du
  reflet. Aucun aspect métallique ajouté. F6 permet la comparaison des
  reflets du décor et du personnage. Le rendu des reflets a été validé visuellement.

## Yubos et interactions

- Extension du système de démonstration des Yubos : promenade, marche,
  course et arrêt devant les obstacles, avec cadence liée aux vitesses
  mesurées dans les clips natifs.
- Ajout de protections contre les bords du terrain et les nappes d'eau.
- Ajout du ciblage par clic ou Tab, avec anneau de sélection et panneau
  indiquant le nom, la distance et l'activité. Le relief et les murs bloquent
  le pointage ; la sélection est nettoyée lorsque la cible est retirée.
- Ajout d'une réaction à l'approche : orientation vers le personnage et
  aboiement animé, sans son, avec réarmement après éloignement.
- Ajout de cinq clips natifs supplémentaires : deux variantes de repos,
  aboiement, réaction à un coup et mort. La mort est disponible en inspection,
  sans ajout de système de combat.
- Trois Yubos apparaissent au village dès le lancement. Les emplacements
  sont recherchés sur un sol libre, hors eau et obstacles. F10 masque ou
  réaffiche le groupe au village, indépendamment de la position du personnage.
- Ajout d'un panneau de performances sur F3 : fréquence d'affichage,
  temps CPU, appels de dessin, mémoire et état du sol détaillé.

## Dragon, cavalier et appel

Le dragon de glace est une monture expérimentale du prototype, fondée sur
un modèle externe ; il ne s'agit pas d'une créature native de Ryzom.

- Maintien de l'apparence zoraï sur la monture au sol et en vol, avec une
  animation native de cavalier adaptée au dragon.
- Calage du bassin sur le dos animé : le cavalier suit les battements,
  la respiration et les inclinaisons de la monture.
- Retouche locale de l'attache gauche de l'aile pour dégager la jambe du
  cavalier, sans modifier les UV, les poids ou les pistes d'animation.
- Ajout d'une marche calculée sur les deux pattes arrière, synchronisée
  à la distance réellement parcourue, avec levée des pieds et appuis au sol.
- Animation coordonnée du bassin, du buste, du cou, des bras et de la queue
  pour accompagner les pas et les transferts de poids.
- Ajout d'un repli progressif des ailes au sol et de leur déploiement au
  décollage. Le repli a été redessiné pour décoller les coudes des flancs,
  relever les poignets et ouvrir les doigts en éventail, afin de donner
  davantage de volume aux membranes.
- Ajout d'une course distincte avec de plus grandes enjambées, une levée
  des pattes de 36 cm, une brève suspension et le corps incliné vers l'avant.
  Le jarret participe à la résolution des appuis, sans allonger les os.
- Vitesse au sol : marche à 2 m/s et course avec Maj à 10 m/s, contre
  8 m/s pour le personnage. Le recul monté reste à la marche.
- Ajout d'un sifflement original à deux notes sur F, synchronisé avec un
  geste portant l'index et le majeur à la bouche, à pied et mains libres.
- Correction de l'étirement du bras et du geste qui restait figé : rotations
  progressives conservant les longueurs et les échelles, restauration des
  poses à la fin ou à l'interruption, y compris en vue libre.
- Réduction du délai d'arrivée du dragon : environ 4,8 secondes depuis
  l'appel sur sol plat, contre 6,6 secondes auparavant. Les appuis répétés
  ne multiplient pas les appels ; monter ou descendre ne déclenche pas de sifflement.
- Suppression des bruits de battement lorsque le dragon est au sol.

## Vérifications réalisées et portée des résultats

- Comparaison du personnage importé avec le skin natif : 7 392 comparaisons,
  avec un écart maximal mesuré de 0,0764 mm pour le lot comprenant la nage.
- Contrôles des textures, variantes, reflets, instances, orientations,
  vitesses et transitions des déplacements du personnage.
- Contrôles des Yubos : placement, sol, eau, obstacles, ciblage et retrait.
- Contrôles de la monture : marche/course, amplitude des pas, suspension,
  appuis, retour à la marche, repli des ailes, décollage, atterrissage et selle.
  Sur sol plat, l'excursion longitudinale des pieds mesurée passe d'environ
  0,867 m en marche à 1,152 m en course, sans glisse mesurée à la précision affichée.
- Contrôles du sifflement sur les deux apparences : synchronisation,
  répétitions, conservation des longueurs et échelles, retour des os au repos,
  interruptions et animation de base en pause.

Ces contrôles automatisés ne remplacent pas la validation du rendu en jeu.
Les derniers ajustements de course, de repli des ailes et de sifflement
restent à confirmer visuellement. Les placements et réactions des animaux
sont des comportements de démonstration ; les populations et l'IA serveur
n'ont pas été reconstituées. Certaines actions et certains équipements
utilisent encore le personnage du prototype.
