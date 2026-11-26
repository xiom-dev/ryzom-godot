# Silan — suivi du projet

Dossier du projet : `/home/ludo/jeu/ryzom/ryzom-godot`.

Mis à jour le 17 novembre 2026. Objectif : recréer toute la carte de Silan
et ses systèmes de jeu dans Godot. Les cases cochées décrivent une étape
réalisée ; elles ne signifient pas que le portage est fidèle et complet.

## Faune : remise en etat du 17 novembre

- [x] Corriger le script de groupe contenant des blocs Python try/except et
  les scenes Bodoc/Capryni contenant du GDScript dans un fichier .tscn.
- [x] Remplacer les faux imports Arma par les vrais Bodoc (chbfa1) et Capryni
  (chcfa1), avec modeles, textures, squelettes et clips natifs verifies.
- [x] Produire les vitesses natives au format attendu par le controleur ;
  controler les fichiers invalides et charger chaque espece separement.
- [x] Conserver les trois Yubos et ajouter Arma, Bodoc et Capryni dans le
  meme groupe F10, avec recherche de place adaptee a chaque gabarit.
- [x] Controler les imports Godot contre les poses natives et verifier
  les six animaux, les allures, le ciblage, H et F10 sur la carte ; zero echec.
  Verifier aussi qu'une scene incompatible n'efface pas les Yubos.
- [x] Ajouter Gingo (ccafa1), Ragus (ccefa1), Mektoub (chhfa3) et Izam
  (cbbda1) avec modeles, textures, squelettes et clips natifs verifies.
- [x] Etendre le groupe F10 et les verificateurs a dix animaux.
- [x] Ajouter Yelk (chlfa3), Javing (ccjja1) et Rendor (chpdc1) : shader NeL 4
  (Specular) accepte, rendu en diffuse opaque provisoire ; groupe et
  verificateurs etendus a treize animaux.
- [ ] Places naturelles (cercles de 12 à 88 m, 6 m entre animaux) — à vérifier par Ludo.
- [ ] Valider visuellement les treize animaux dans la demo normale.
- [ ] Populations de Silan : 129 groupes / 812 animaux posés — converti,
  à valider visuellement par Ludo.
- [ ] Lot 5 : sept espèces importées (Slaveni et Cratcha immobiles via
  `plante_silan.gd` ; Cray dominant tolérance 3,5 mm sur une pose) — à
  valider visuellement par Ludo.

## Sources des bâtiments — confirmation du 16 novembre

- [x] Prendre en compte la confirmation d'Ulukyn transmise par Ludo :
  le contenu de Silan a été libéré ; les positions des bâtiments sont
  normalement portées par les groupes d'instances, pas envoyées par le serveur.
  Ulukyn les désigne comme les « .igs » ; l'importeur lit déjà les fichiers
  `.ig` de `newbieland_ig.bnp` avec `parse_CInstanceGroup`.
- [ ] Auditer la couverture des groupes d'instances pour les bâtiments et
  tentes manquants : références de modèles, groupes présents ou exclus,
  origine du groupe, transformations des instances et sous-instances.
  Chercher les données publiques/client manquantes avant de supposer
  qu'un placement nécessite un accès privé au serveur.

## Diffusion des mods et textures HD

Retour d'Ulukyn transmis le 16 novembre : intégration directe possible
dans Ryzom Core, ou distribution comme mods installables depuis Ryztart.
Les textures HD doivent rester optionnelles. Conserver l'objectif de deux
instances du jeu sur une carte disposant de 4 Go de mémoire vidéo ; il
reste à mesurer ce budget en conditions réelles. L'accord de Paduana
reste à obtenir pour une diffusion officielle de PadUI.

## Dragon : passage de la jambe gauche

- [x] Ajouter un sifflement sur F pour l'appel, avec geste index/majeur à
  la bouche à pied et mains libres ; synchroniser le son et empêcher les doublons.
- [x] Corriger l'étirement du bras et le geste figé : rotations progressives
  sans changer les longueurs, restauration des os à l'arrêt et minuteur
  indépendant de la pause du contrôleur. Contrôler les transitions et répétitions.
- [x] Raccourcir l'approche du dragon : environ 4,8 s depuis l'appel dans
  le contrôle sur sol plat, contre 6,6 s auparavant ; vol monté inchangé.
- [ ] Ludo : écouter le sifflement et valider le geste ainsi que l'arrivée.
- [x] Ajouter une marche au sol rythmée par la distance réellement parcourue,
  avec appuis et levée alternée des pattes arrière, arrêt et recul.
- [x] Ajouter une course distincte à 10 m/s avec Maj, plus rapide que le
  personnage (8 m/s), avec foulées plus longues, suspension et corps incliné.
  Résoudre aussi le jarret pour conserver les appuis sans étirer les os.
- [x] Réduire les pas trop nombreux : cycle porté de 3,2 à 6,4 m, appuis
  plus courts, pattes levées à 52 cm et bonds plus marqués. Cadence divisée
  par deux ; réglage actuel à 8 m/s conservé. Contrôles des appuis et transitions réussis.
- [ ] Ludo : valider les grandes enjambées et le rendu de la course montée.
- [x] Corriger la rigidité signalée par Ludo : transfert de poids du bassin,
  compensation du buste et du cou, balancement des bras et de la queue ;
  recaler le cavalier après le mouvement du dos, puis résoudre les appuis.
- [x] Replier les ailes au sol et les déployer au décollage ; attendre le
  contact du sol pour les replier à l'atterrissage. Couper les sons d'ailes au sol.
- [ ] Ludo : valider le rendu de la marche et du repli des ailes en jeu.
- [x] Conserver le Zoraï sur la monture au sol et en vol, avec une animation
  native de cavalier et le bassin calé sur le dos animé ; contrôler la descente.
- [ ] Ludo : valider le rendu du Zoraï en selle et en vol.
- [x] Affiner localement la membrane à l'attache gauche ; préserver le côté
  droit et vérifier la stabilité sur les trois animations.
- [ ] Ludo : comparer le passage de la jambe gauche à celui de droite,
  dragon monté au repos et en vol, après la capture de 02:42:57.

## Sol HD : correctifs et validation

- [x] Examiner la capture à 08:50 et comparer F8/F9. Ludo confirme que
  l'ancien sol est sans les défauts signalés ; le nouveau doit être corrigé
  en conservant les textures HD. Le correctif de filtrage du shader n'est
  pas considéré comme une résolution validée.
- [x] Remplacer le shader de tables par des matériaux standards, comme
  ceux de l'ancien sol, avec des textures complètes par patch. Conserver
  les tuiles HD à 128 pixels, les triangles, les UV et les collisions.
- [x] Vérifier l'assemblage exact des tuiles et quarts aux coordonnées de
  la capture, les textures compressées, F8/F9 et la libération mémoire.
  Limite initiale : 24 patches proches, environ 27 Mio avec le compresseur
  de l'éditeur. Le correctif des exécutables ci-dessous remplace cet upload.
- [x] Ludo confirme à 09:55 que les carrés noirs ont disparu du sol HD.
- [x] Restaurer les deux couches de transition et leurs rotations : 36 masques
  alpha natifs, appliqués aux 236 zones en HD et dans le sol simplifié de F9.
  Les chemins de terre/vase restent ceux de la carte ; leurs bords ne sont
  plus composés uniquement de la diffuse de base. Comparaison aux DDS de
  trois patches du camp dans les deux profils, sans toucher au relief.
- [x] Assortir le sol simplifié et lointain au profil F8 : les 236 zones
  utilisent aussi les textures HD/créatives réduites, avec leurs transitions.
  F9 conserve le profil choisi. Atlas lointains compressés : environ 91 Mio
  supplémentaires ; le détail proche reste à 128 pixels par tuile.
- [x] Examiner les captures à 11:59 et 12:07 : des fentes restent présentes
  en mode détaillé et avec F9. L'ancien import ignorait les liaisons natives
  un vers deux/quatre ; ouvertures mesurées jusqu'à 14 cm près du camp.
- [x] Lire `CPatchConnect` et `CBorderVertex`, raccorder les 3 226 bords
  multiples et souder les bords communs des zones. Conserver les sommets
  intérieurs, les UV et les couleurs existants. Désactiver les LOD et la
  compression automatiques du terrain pour préserver ces raccords.
- [x] Contrôler les 414 128 segments de bord du glTF corrigé : écart nul.
  Dans Godot, vérifier les 5 192 positions importées de `74_cm` et 480 rayons
  physiques autour des raccords signalés, avec les textures HD et F8/F9.
- [x] Ludo confirme que les raccords du maillage sont bons après correction.
- [x] Contrôler les données du sol sous les bâtiments, barrières et caisses :
  50 emplacements, deux profils, moyennes des tuiles proches/lointaines et F9.
  Parcours de 400 m puis retour au camp : fond visible, budget mémoire et
  libération des patches vérifiés, sans erreur. Aucun rendu GPU validé ici.
- [x] Confirmer visuellement les textures du sol sous ces éléments et le
  passage au rendu lointain : validés par Ludo après essai en jeu le
  15 novembre 2026, avec comparaison F8/F9.

## Correctif des démos exportées : lenteur persistante

- [x] Identifier l'erreur du binaire Linux : 4 704 échecs répétés de
  compression S3TC dans le journal. L'éditeur fournit le compresseur,
  l'exécutable officiel ne le fournit pas ; le sol recommençait à chaque image.
- [x] Envoyer les textures HD avec leurs mipmaps sans compression à
  l'exécution, en conservant 128 pixels par tuile, transitions et raccords.
  Limiter à 24 patches et 256 Mio estimés sur le GPU ; le contrôle du camp
  mesure 162 Mio d'images RGB avec mipmaps. Aucun recalcul à l'arrêt.
- [x] Ajouter un contrôle prolongé du vrai binaire Linux à l'exporteur,
  avec une option de sortie séparée pour préserver les archives existantes.
- [ ] Valider la fluidité en affichage réel après reconstruction des ZIP.

## Éclairage retenu pour le bâtiment

- [x] Retenir l'éclairage dynamique par défaut, lightmaps désactivées.
  Ludo préfère ce rendu le 14 novembre : les ombres se projettent sur les
  bâtiments et les caisses. F7 conserve la comparaison avec les lightmaps.
- [x] Corriger aussi les matériaux de base : les murs `g_maisonbase2` et
  leurs variantes doivent être opaques selon NeL, au lieu du MASK généralisé
  par l'ancien convertisseur. Les 105 bases sont corrigées sur les instances,
  puis F7 conserve ces états. Régression sur les quatre combinaisons F7/F8.
- [x] Préparer une inspection ciblée des trois bâtiments dans
  `scenes/silan_murs.tscn` : touches 1/2/3, caméra orbitale et comparaison F7/F8.
- [x] Confirmer que tous les murs du bâtiment signalé sont visibles avec
  l'éclairage dynamique retenu : Ludo valide l'inspection ciblée des trois
  bâtiments le 15 novembre 2026, après le correctif d'opacité.

## Déjà en place

- [x] Importer le relief natif : 236 zones, avec collisions.
- [x] Charger 6 032 instances statiques aux poses natives : végétation,
  bâtiments et ruines, à partir de 34 modèles convertis.
- [x] Importer les deux plans d'eau et y permettre la nage.
- [ ] Essai 5 du banc d'essai (touche U) : eau « comme Ryzom » puis « améliorée »,
  rendu sous l'eau — captures et mesures à lancer par Ludo (`essai.sh --compat eau`).
- [x] Intégrer les lightmaps des 91 surfaces concernées du village ; elles
  restent désactivées par défaut et accessibles sur F7 pour comparaison.
- [x] Rendre la carte explorable : marche, course, saut, caméra et vol.
- [x] Brancher l'inventaire et le forage du prototype.
- [x] Préparer les outils de conversion et le chargeur des objets du camp.
- [x] Fabriquer les ZIP Windows/Linux et l'archive des sources.
- [x] Vérifier les deux paquets et le démarrage Linux sans affichage.

L'avatar, le dragon et les systèmes du prototype restent provisoires.
Le rendu GPU et le fonctionnement sur les machines des testeurs restent
à valider ; Windows n'a pas encore été exécuté sur un PC Windows.

## 1. Priorité actuelle : compléter le camp de Silan

- [x] Exécuter `outils/preparer_camp_silan.py --convertir` pour produire
  le catalogue et convertir les modèles statiques disponibles.
  Catalogue étendu après lecture des primitives publiques : 27 fiches,
  11 références de modèles statiques, dont 10 retrouvées et converties.
  Lot actuel : 7 modèles de tentes, un stand, un feu éteint et une tour de
  garde ; 40 textures diffuses distinctes, aucune texture diffuse absente.
- [x] Importer les dix modèles dans Godot, vérifier le chargement des textures,
  la géométrie, les collisions et la navigation, puis corriger la transparence.
  Vue : `scenes/silan_objets_camp.tscn`. Ludo confirme le 14 novembre que
  les tentes sont bien visibles après correction, y compris la Karavan.
- [x] Brancher les reflets de la tente Karavan : six faces natives de
  `spec_caravan.dds`, alpha diffus utilisé comme poids du reflet, surface
  opaque conservée. F6 compare les reflets dans la vue d'inspection.
- [x] Ludo valide le rendu des reflets Karavan ; l'éclairage diffus reste
  celui de Godot.
- [x] Comparer la géométrie locale des dix modèles au lecteur natif Pynel :
  8 371 sommets, normales et triangles identiques après changement d'axes.
  Corriger l'échelle artiste du stand, conservée par `setRelativeScale` dans
  le client : environ 4,63 × 4,48 m au sol et 4,06 m de haut. Préserver les
  buffers et prévoir cette correction lors des futures conversions du camp.
- [x] Ajouter les dimensions, une grille d'un mètre et les axes natifs à la
  vue d'inspection du camp : S ouvre le stand, G masque/affiche les repères.
- [x] Valider visuellement le stand corrigé : Ludo confirme le 15 novembre
  2026 son rendu dans la vue d'inspection.
- [ ] Comparer les orientations et dimensions avec les objets réellement
  présents dans le client actuel. La géométrie native ne prouve pas leur
  placement sur Silan.
- [ ] Retrouver des données de placement originales : primitives serveur
  ou autre source documentée. Identifier les objets réellement présents
  sur Silan, puis leurs positions, rotations et échelles.
  Dépôt public examiné : `ryzom/ryzomcore_leveldesign`, branche `core4`,
  commit `6d84700b91113a7d2147e2c738f41de19b052ad7`. Les huit primitives
  de Newbieland ne contiennent aucun placement des tentes préparées.
- [x] Importer la tour de garde à la position et à l'angle de
  `botobjects_newbieland.primitive`. Modèle natif, hauteur tirée du terrain,
  collisions et provenance vérifiées dans la carte complète.
- [x] Générer `donnees/silan/placements_camp.json` : une tour pour ce lot.
- [ ] Comparer visuellement la tour et son emplacement avec le client actuel.

**Dépendance connue :** les placements des tentes et les données complètes
du camp actuel restent absents. Les données publiques récupérées sont une
référence partielle. Pynel est installé dans RyzTart et son lecteur fonctionne ;
il ne fournit pas ces données manquantes.
Les modèles candidats ne prouvent pas à eux seuls leur présence dans le camp.
Ne pas poser des tentes au hasard en présentant le résultat comme fidèle.
Les 102 `.ig` personnalisés de `~/.local/share/Ryzom/0/user` correspondant
aux groupes importés de Silan ont aussi été lus : aucun placement de tente.

Au contrôle du 14 novembre : le catalogue et le premier lot de placements
sont produits. `ge_mission_lesson.shape` n'a pas été retrouvé ; le feu allumé
`ge_feudecamp.ps` et le dispositif Karavan `ge_mission_ringate_teleport.ps`
restent des effets de particules à porter.
Recherche complémentaire : les 249 archives `.bnp` du client ont été indexées.
Les 43 primitives trouvées concernent les sons et les effets ; aucune primitive
de placement du camp n'a été retrouvée dans ce lot.

## 2. Fiabiliser la carte et son rendu

- [x] Préparer et appliquer les textures HD et créatives du décor depuis les deux
  dossiers sources suivants :
  `/home/ludo/jeu/ryzom/xiom-dev/site-domaine/padui/textures`
  et `/home/ludo/.local/share/Ryzom/0/user`.
  181 textures converties dans un profil séparé, branchement sur les bâtiments,
  les lightmaps et la végétation MultiMesh. Le client local est en mode créatif.
  F8 compare les textures personnalisées et d'origine dans la carte jouable.
- [ ] Valider visuellement ce profil avec Ludo, puis résoudre l'ambiguïté
  `ma_portail_matis2` (deux DDS différents, texture d'origine conservée).
- [x] Porter les diffuses détaillées du sol à proximité : 236 zones,
  126 textures de base, dont 98 remplacements PadUI et 28 d'origine.
  Textures complètes par patch, en matériaux standards, avec 128 pixels
  par tuile. F8 bascule aussi le sol ; relief et collisions sont conservés.
  Les 24 patches proches sont détaillés progressivement, le sol simplifié
  reste affiché au loin et F9 permet la comparaison.
- [x] Valider visuellement ce sol détaillé dans le camp et ses environs,
  notamment les bords des tuiles et le passage au rendu lointain : Ludo
  confirme après l'essai en jeu du 15 novembre 2026.
- [ ] Améliorer le rendu des lightmaps conservées sur F7 et recueillir les
  retours des testeurs Linux/Windows sur l'éclairage dynamique par défaut.
- [x] Porter les reflets des huit matériaux concernés du village depuis
  leur cubemap native `g_envmap.dds`. F6 les compare dans la carte et la vue
  du village ; F7 conserve l'éclairage choisi et F8 les sept diffuses HD
  disponibles. Couleurs et masques alpha importés sans perte, murs opaques
  et faces visibles conservés. Contrôles des huit combinaisons F6/F7/F8.
  Carte complète et PCK vérifiés sans affichage ; exécutables et ZIP non
  reconstruits pour ce lot.
- [ ] Valider visuellement ces nouveaux reflets du village avec
  Ludo ; les reflets Karavan sont déjà validés. Vue ciblée préparée :
  `scenes/silan_reflets_village.tscn`, 1 à 8 ou flèches pour choisir la
  surface, F6 pour comparer les reflets, F7/F8 pour l'éclairage et les textures.
- [ ] Mesurer les performances et les temps de chargement.
- [x] Composer les transitions et rotations des tuiles du terrain en conservant
  les textures HD ; même correction des atlas simplifiés et lointains.
- [x] Mesurer les bords géométriques appariés un vers un près du camp :
  456 patches examinés dans un rayon de 200 m, 628 raccords comparés,
  écart maximal 2,06 cm. Aucune modification du relief.
- [x] Raccorder et vérifier les jonctions natives un vers deux/quatre,
  y compris le maintien des positions à l'import et les collisions du camp.
- [x] Faire valider visuellement les raccords du maillage par Ludo.
- [ ] Porter l'éclairage du sol.
- [ ] Étudier des LOD de terrain qui conservent des bords communs. Les LOD
  automatiques par zone restent désactivés pour ne pas rouvrir les fentes.
- [x] Ajouter les obstacles natifs PACS de la végétation : 6 022 instances,
  24 modèles et 28 formes partagées, dont les racines à deux boîtes.
  Parois latérales seules, poses et échelles des instances conservées,
  feuillage traversable et requêtes de hauteur du terrain indépendantes.
  Contrôles physiques du personnage et de 12 obstacles proches du camp.
- [x] Ludo valide les collisions en jeu le 14 novembre.
- [ ] Gérer les LOD de la végétation ; leurs obstacles restent indépendants
  de la distance d'affichage.
- [ ] Compléter l'herbe, les cascades, les particules et les flares.
- [ ] Porter les variations d'éclairage et le cycle jour/nuit.

## 3. Remplacer les éléments provisoires par ceux de Ryzom

- [ ] Réussir l'import d'un personnage Ryzom : modèle, squelette,
  matériaux et animations, puis le brancher au contrôleur existant.
- [x] Préparer un premier gabarit humanoïde natif en inspection séparée :
  fiche `company_of_the_drill_loge_master_z_h_b1.creature`, sept pièces,
  13 surfaces, 12 textures et trois clips de repos/marche/course.
  Squelette natif de 79 os, 53 utilisés conservés en poses globales pour
  respecter UnheritScale ; visage MeshMRM à poids flottants pris en charge.
  Avec saut, pas chassés et recul : 4 704 comparaisons Godot, écart maximal
  0,0764 mm, aucun échec.
- [x] Corriger les défauts signalés sur la capture du 15 novembre à 05:45 :
  cuir chevelu rasé natif ajouté (coiffure d’inspection issue de HairItemList),
  présentation recalée sur le minimum des semelles pour chaque animation.
  Les semelles sont contrôlées au-dessus du plancher sur les trois clips.
- [x] Rétablir le rebond natif du bassin : conserver la verticale de la piste
  d'instance `pos` en jouant les clips sur place (25,8 cm en course, 4,3 cm en
  marche). Contrôle Godot sur 417 poses de course et 2 016 points du skin.
  Course du personnage zoraï validée visuellement par Ludo le 15 novembre 2026.
- [x] Préparer le laboratoire de déplacement du zoraï au clavier : marche,
  course et repos natifs, vitesses mesurées dans la piste `pos` (1,667 et
  6 m/s), orientation et cadence liées au mouvement réel, capsule d'essai,
  obstacles, pause et retour au départ. Contrôles physiques réussis.
- [x] Valider visuellement les déplacements du zoraï dans
  `scenes/silan_personnage_deplacements.tscn`, notamment les changements
  d'allure et les appuis au sol : validés par Ludo le 15 novembre 2026.
  L'avatar de Silan reste celui du prototype.
- [x] Brancher le zoraï dans la carte jouable avec F11 : apparence chargée à
  la demande sur le contrôleur existant, orientation et cadence natives,
  retour temporaire au prototype pour les animations non portées.
  Ajouter « Ranger l'arme » dans l'inventaire pour essayer le zoraï mains nues.
  Contrôles de F11, du saut, des gestes, de l'équipement et de F2 réussis.
- [x] Corriger F11 avec l'épée équipée au départ : la ranger automatiquement
  pendant l'essai, puis rétablir arme et qualité au retour au prototype.
  Préserver une nouvelle arme choisie et ne pas restaurer un objet retiré.
  Appliquer aussi la sélection du zoraï en vue aérienne F2. Contrôles réussis.
- [x] Ajouter une vraie marche sur la carte : Verr. Maj pour activer ou
  désactiver, environ
  1,667 m/s et animation de marche native avec F11, marche du prototype
  avec l'autre apparence. Marche désactivée : petit trot à la vitesse
  réglée par Ludo ; Maj : course. Marche prioritaire à pied, sans consommation
  d'endurance de course. Relâchement et répétition de Verr. Maj sans rebascule.
  Contrôle ciblé réussi : deux apparences, cadence, diagonales, arrêt
  au mur, priorité des touches, nage et monture.
- [ ] Valider visuellement la marche avec Verr. Maj et ses changements d'allure.
- [x] Garder le zoraï pendant le saut, la chute et la réception : poses de
  `fy_hom_jumpinwater.anim` adaptées à la trajectoire physique du prototype,
  sans translation ajoutée ni boucle en chute longue. Ce n'est pas un saut
  terrestre natif retrouvé dans la fiche. Quatrième clip inspectable,
  contrôle du skin et du parcours physique complet réussis.
- [x] Valider visuellement ce saut adapté et son retour à la locomotion :
  Ludo confirme son fonctionnement le 15 novembre 2026.
- [x] Traiter le retour du 16 novembre : saut en jeu trop lent, peu naturel
  et de trop grande portée. Impulsion propre à Silan réduite de 5,5 à
  3,3 m/s ; phase des poses adoucie au sommet. Sur sol plat : 0,70 s au
  lieu de 1,15 s, hauteur 0,58 m, portée en marche 2,10 m et en course
  5,60 m au lieu de 9,20 m. Contrôle ciblé réussi sans changer les allures,
  la gravité, la nage ni les paramètres des autres scènes du prototype.
- [ ] Faire valider le ressenti du saut raccourci et lancer le contrôle
  complet fourni à Ludo : `outils/tests/verifier_apparence_zorai_silan.gd`.
- [x] Importer les pas gauche/droit et le recul natifs (états 129/130/146),
  conserver le zoraï dans ces déplacements, régler cadence et orientation
  sur le trajet réel. Limiter le recul natif à 1,62 m/s, y compris avec Maj.
  Contrôler les diagonales, l'arrêt au mur et les vitesses après F11.
  Échantillonnage à 960 Hz pour ces trois clips ; autres clips à 480 Hz.
- [ ] Valider visuellement les pas de côté et la marche arrière du zoraï.
- [ ] Valider visuellement le zoraï sur le terrain de Silan avec F11,
  notamment les pentes et les passages entre les deux apparences.
- [x] Conserver le zoraï à la nage avec F11 : quatre clips du jeu natif
  `fy_hom_swim__.animation_set` (repos, avant, rapide et arrière), hauteur
  et rotation d'instance natives incluses. Cadence liée au déplacement
  réel ; vitesse, flottaison et plongée restent celles du prototype.
  Contrôles sur le vrai joueur : entrée/sortie de l'eau, directions,
  allures, plongée verticale, F11 et suspension/reprise réussis.
  Onze clips inspectables ; 7 392 comparaisons du skin importé, écart
  maximal 0,0764 mm. Les sept clips précédents sont inchangés.
- [ ] Valider visuellement la nage du zoraï et ses transitions dans Silan.
- [x] Corriger le saut dans l'inspection après le retour de Ludo :
  lecture aller-retour du saut adapté, retour à la pose de départ et
  rejeu avec Espace. Pause/reprise du retour et sélection depuis t=0
  contrôlées ; saut physique de F11 inchangé.
- [x] Porter les reflets des neuf surfaces concernées du zoraï :
  `spec_luxe`, `spec_base` et `spec_eye_tryker`, six faces identiques par
  cubemap, variantes des pièces issues de la fiche et alpha diffus comme
  poids du reflet. Pixels conservés sans perte ni correction de frange,
  surfaces opaques, maillage et onze animations inchangés. F6 compare
  les reflets en inspection, au laboratoire et sur la carte avec F11.
  Contrôles des variantes, pixels, instances et F6 avant/après chargement
  réussis ; dix tests Python et régressions du personnage/Yubo réussis.
- [x] Valider visuellement les reflets du zoraï : Ludo confirme le
  16 novembre 2026, après observation du léger éclaircissement de l'armure.
- [ ] Comparer les reflets du zoraï au client actuel.
- [ ] Comparer ce gabarit au client : convention des teintes Panoply,
  reflets à confirmer, maquillage et morphs du visage à compléter avant
  son intégration.
  Scène : `scenes/silan_personnage.tscn`. F11 permet l'essai du zoraï au sol
  dans Silan, ainsi qu'un saut adapté et la nage ; monture, gestes et
  équipement utilisent encore le prototype.
- [ ] Étendre aux équipements et au personnage modulaire.
- [x] Convertir le premier Yubo natif, `chdfa1.creature` : modèle
  `tr_mo_dag.shape`, 42 os, quatre matériaux et variante de texture 2 ;
  clips natifs de repos, marche et course. Scène séparée d'inspection :
  `scenes/silan_creature.tscn`. Conversion et skin importé contrôlés contre
  le lecteur Pynel, sans placement ajouté dans Silan.
- [x] Ludo valide visuellement le Yubo et ses trois animations (repos,
  marche et course) le 14 novembre 2026, dans la scène d'inspection.
- [x] Préparer un contrôleur de démonstration du Yubo : repos, promenade,
  marche et fuite, gravité, collision et arrêt devant un obstacle. Cadence
  des pattes réglée sur le déplacement réel et les vitesses des clips natifs
  à l'échelle du modèle (marche 1,43 m/s, course 4,598 m/s).
  Scène d'essai séparée : `scenes/silan_yubo_deplacements.tscn`.
  Simulation physique, arrivées, territoire et pause vérifiés sans affichage.
- [x] Ludo valide les déplacements des Yubos le 15 novembre 2026.
  Le comportement serveur du Yubo reste à porter ; cette validation
  ne couvre pas les cinq clips supplémentaires et leurs transitions.
- [x] Ajouter au laboratoire trois Yubos sélectionnables : clic ou Tab,
  anneau de sélection, destination avec Maj + clic au sol, pause collective
  et remise à zéro du groupe. Contrôles des entrées et de la physique réussis.
- [x] Protéger les déplacements contre les bords du terrain et les nappes
  d'eau transmises au contrôleur ; conserver l'arrêt devant les obstacles.
- [x] Ajouter F10 dans Silan pour créer/retirer au plus trois Yubos d'essai
  sur un sol libre et hors de l'eau. Depuis la demande de Ludo du 16 novembre,
  ils apparaissent au lancement au village ; F10 masque/réaffiche le groupe
  à ces emplacements, sans suivre le joueur. Placement de démo.
- [x] Ajouter le ciblage des Yubos dans Silan : clic, Tab / Maj + Tab,
  anneau, nom, distance et activité ; Échap libère la cible. Les murs et
  le relief bloquent le pointage, la vue aérienne et F10 nettoient la sélection.
  Portée du prototype : 30 m, sans statistiques ou combat inventés.
- [ ] Faire valider visuellement le ciblage sur la carte jouable.
- [x] Ajouter une réaction d'essai à l'approche sur Silan : Yubo au repos,
  joueur visible à moins de 2 m, regard vers lui et aboiement animé sans son.
  Réarmement après éloignement à 4 m ; marche, pause, nage, monture et vue
  aérienne respectées. Distances provisoires, sans comportement serveur affirmé.
- [ ] Valider visuellement la réaction à l'approche et son retour au repos.
- [x] Ajouter un panneau F3 : FPS, temps CPU, appels de dessin, mémoire,
  carte graphique et état du sol. Aucun réglage de qualité modifié.
- [x] Ajouter cinq clips natifs supplémentaires sans remplacer le Yubo validé :
  deux variantes de repos, aboiement animé, réaction à un coup et mort.
  Repos variés pendant la promenade ; touches 4/5 dans le laboratoire pour
  aboyer/réagir. Mort uniquement en inspection, sans système de combat.
  Les huit clips sont accessibles avec les flèches dans l'inspection.
  Contrôle du skin importé sur 20 poses : écart maximal 0,028 mm.
- [ ] Valider visuellement ces cinq clips et leurs transitions en jeu.
- [ ] Faire valider visuellement ce lot du 15 novembre. Il est dans les
  sources ; les anciennes archives ne contiennent pas encore ces ajouts.
- [ ] Retrouver et confirmer les populations et placements de la faune.
- [ ] Ajouter les PNJ natifs avec leurs identités et emplacements sourcés.

## 4. Porter les systèmes de Silan

- [ ] Adapter l'inventaire, l'équipement, les caractéristiques et les objets.
- [ ] Reproduire le forage et les ressources de Silan.
- [ ] Adapter le combat, les comportements des créatures et l'expérience.
- [ ] Ajouter dialogues, marchands et missions à partir des données originales.
- [x] Ajouter un repère d'exploration persistant : F5 mémorise un emplacement
  libre sur le sol natif et la caméra ; Maj + F5 y revient. Un seul JSON dans
  les données Godot, remplacé à chaque enregistrement. Contrôles sur la carte :
  persistance, caméra, documents invalides, eau, obstacles et actions en cours.
- [ ] Valider visuellement le repère et le retour de caméra.
- [x] Étendre F5 / Maj + F5 à la progression du prototype : sac, équipement,
  coquilles, niveaux et XP, en plus de l'emplacement et de la caméra.
  Même fichier JSON, version 2 ; anciens repères version 1 encore lisibles.
  Validation complète avant tout changement ; fichiers invalides ou destination
  bloquée ne changent ni la position ni l'inventaire. Contrôles sur Silan réussis.
- [ ] Valider visuellement cette sauvegarde de progression.
- [ ] Compléter la sauvegarde avec les futurs systèmes natifs de Silan :
  missions, ressources/populations et autres états du monde. Les jauges,
  gestes et objets temporaires du monde ne sont pas restaurés par ce lot.

Les données client et publiques couvrent déjà une partie importante des
besoins ; le portage restant ne doit pas être présenté comme un manque
d'accès aux données serveur.

- [x] Auditer les sources disponibles : 13 374 chemins du dépôt public,
  dont 16 contenus récupérés localement, 249 BNP et 45 BNPE indexés,
  34 caches clients compilés. Décodage de 28 649 fiches de créatures,
  799 items, 8 762 sitems et 665 jeux d'animations ; paramètres de Silan
  et références de navigation également disponibles.
- [x] Vérifier les gabarits et références des huit primitives publiques
  Newbieland, et réduire la demande à Ulukyn aux versions/couches actuelles.
- [ ] Récupérer et lire les contenus publics encore absents du checkout,
  notamment les parents et définitions des fiches, scripts et traductions.
  Le téléchargement ciblé a échoué dans l'environnement Codex (réseau) ;
  ces fichiers publics ne nécessitent pas un accès privilégié au serveur.
- [x] Obtenir une confirmation générale sur la disponibilité de Silan :
  Ulukyn indique que tout a été libéré et renvoie aux groupes d'instances
  pour les bâtiments. Ce retour ne donne pas de commit précis.
- [ ] Identifier la version et les fichiers correspondant aux éléments
  encore manquants, en priorité dans les données publiques et client.

Demande réduite après audit : identification de la version actuelle,
placements/populations et contenus de Silan non retrouvés dans la référence.
Les fiches publiques et données clients déjà lisibles ne sont plus demandées
globalement. Le retour transmis par Ludo doit désormais guider la recherche
dans les données disponibles ; aucun accès supplémentaire n'est présumé nécessaire.

## Répartition du travail

Consigne de Ludo, confirmée le 15 novembre 2026 pour économiser Codex :
Une validation de Ludo donne le feu vert pour poursuivre l'étape suivante ;
ne pas attendre un nouveau « continue » après chaque validation.
**Codex fait le diagnostic, les correctifs ciblés et les consignes ; Vibe
fait les constructions, les archives et les vérifications des exports.**
Codex ne lance plus l'exporteur, de fabrication de PCK/ZIP ni de contrôle
des exécutables exportés, sauf demande explicite de Ludo.

Consigne complémentaire de Ludo, le 16 novembre : pour économiser le forfait
Codex, fournir les commandes à exécuter dans son terminal lorsqu'une économie
de tokens est possible, en particulier pour les opérations longues ou
répétitives. Commandes prêtes à copier, avec les chemins absolus complets ;
Codex conserve le diagnostic et les correctifs nécessaires.

Codex garde l'intégration des formats, les importateurs, les scènes et les
systèmes de jeu. Vibe peut recevoir un lot d'assets bien délimité, livré dans
`collaboration/` avec provenance et rapport ; l'intégration suit sa vérification.
Son lot d'extraction des lightmaps est terminé et accepté.

Consigne de rangement de Ludo : **un seul prompt courant**, dans
[`collaboration/PROMPT.md`](collaboration/PROMPT.md). Les corrections se font dans
ce fichier. Pour Vibe et les commandes a copier, toujours ecrire les chemins
absolus complets, y compris dans les messages a Ludo. Après validation d'une tâche, supprimer son ancien contenu avant
de mettre le prochain prompt ; aucun autre fichier de prompt, retour ou historique.
Les anciens prompts de lightmaps, textures, exports et corrections ont été supprimés.
Les scripts, mesures et images utiles restent dans leurs dossiers de livraison.

Lot Yubo clôturé après corrections finales par Codex : 22 clips et 30 usages
vérifiés, catalogue et rapport calculé reproductibles ; erreur de lecture
simulée correctement isolée, 21 autres mesures conservées.
Inventaire Vibe des PNJ clôturé après corrections finales : trois références,
six pièces équipées et un squelette commun ; tête vide explicitement conservée.
Sept sources avec empreintes vérifiées ; coordonnées, angles et listes comparés
au XML ; sorties reproductibles et référence manquante simulée refusée sans
écraser les sorties valides. Référence publique ancienne, sans confirmation
des apparences actuelles ni placement dans le jeu ; overrides bruts conservés.
Contrôle sur la carte : les trois points ont un sol natif, retrouvé aussi par
les rayons physiques à moins de 0,3 mm. Leurs hauteurs sont d'environ
5,09 / 7,30 / 5,20 m, et non le Z=0 brut des primitives. Aucun PNJ ajouté.

Nouvelle tâche Vibe : extraire les menus, boutiques et la mission de cette
référence publique ; anciens chemins prévus : `promptvibe/pnj/menus_missions.py`
et `menus_missions.json` (dossier absent, ne pas le recréer ; utiliser
`collaboration/` pour les prochaines livraisons).
Python standard uniquement ; aucun nouveau rapport ou prompt supplémentaire.

Autres suivis : le rapport et les planches textures dans
`collaboration/vibe-textures/` restent à vérifier avant intégration.
Les constructions futures restent confiées à Vibe selon [PARTAGER.md](PARTAGER.md).
Après construction et vérifications réussies, l'exporteur copie maintenant
les trois ZIP dans `/home/ludo/jeu/ryzom/xiom-dev/site-domaine/ryzom-godot/`.
Les dossiers d'export horodatés restent conservés ; aucun nouvel export
n'a été lancé par Codex pour cette modification.
La fluidité en affichage réel reste à valider par Ludo.

Détails techniques et commandes : [SILAN.md](SILAN.md).
Fabrication et partage de la démo : [PARTAGER.md](PARTAGER.md).
