# Silan dans Godot — etat du portage, 16 novembre 2026

Objectif : recreer toute la carte de Silan et ses systemes (personnage,
PNJ, missions, mobs, combat, inventaire, forage, nage, course et vol).
Le portage n'est pas termine. La vue de quelques batiments n'etait que
l'inspection d'un seul asset, pas la carte.

Le suivi des priorites et des etapes realisees est dans [TODO.md](TODO.md),
mis a jour le 15 novembre 2026. Les exports Windows/Linux ont depuis ete
fabriques ; voir [PARTAGER.md](PARTAGER.md).

## Premier Yubo natif anime — inspection validee

`chdfa1.creature` est maintenant convertie depuis les donnees client :
`tr_mo_dag.shape`, `TR_MO_Dag.skel`, diffuse `ju_mo_dag.dds` (variante 2),
et trois clips du jeu `dag_default__.animation_set`. La fiche d'apparence
ne comporte qu'un modele de corps ; les autres items indiquent `none.shape`.
Il s'agit d'une inspection d'asset, sans population ajoutee dans la carte.

```bash
flatpak run org.godotengine.Godot --path /home/ludo/jeu/ryzom/ryzom-godot res://scenes/silan_creature.tscn
```

1 : repos ; 2 : marche ; 3 : course ; fleches : changer de clip ;
Espace : pause/reprendre ; clic + souris : tourner ; molette : zoom ; R : recadrer.
Cette vue joue les pistes des os sur place ; la piste native de deplacement
de l'instance n'y est pas appliquee.
Ludo valide le Yubo et ses trois animations le 14 novembre 2026.
Les comportements serveur, sons, combat et effets de pas ne sont pas encore
portes pour cet animal.

Reproduction de la conversion (numpy, Pillow et Pynel/RyzTart installes) :

```bash
cd /home/ludo/jeu/ryzom/ryzom-godot
python3 outils/importer_creature_silan.py              # lecture et controle, sans ecriture
python3 outils/importer_creature_silan.py --convertir  # assets du projet seulement
```

L'importateur conserve les SHA-256 des caches, modele, squelette, clips et
DDS dans `donnees/silan/creatures/chdfa1.json`. Il ne modifie pas le client.
Le maillage utilise le LOD le plus fin, apres resolution des geomorphs :
710 sommets references, 1 042 triangles, quatre surfaces. Les poids et
inverse-bind restent natifs ; la palette de 29 os est associee au squelette
complet de 42 os. Les axes suivent la conversion commune `(x,z,-y)` et
l'echelle de la fiche (1,3) est appliquee une seule fois.

Les poses Pynel conservent pivots et UnheritScale, puis sont echantillonnees
a 120 Hz et converties en TRS locaux. La racine au repos est restituee par
le lecteur natif ; les inverse-bind cisaillees de deux Dummy non utilises
ne servent pas a fabriquer leur pose locale. Les nouvelles configurations
d'import desactivent LOD, compression de geometrie et optimisation des
animations pour cet asset. L'optimiseur Godot reduisait les cles et
introduisait un ecart de 1,4 mm sur les poses de controle ; sa desactivation
ramene cet ecart sous 0,03 mm. Voir les options de
[l'import avance Godot](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/advanced_import_settings.html).
Le PNG conserve la diffuse et son alpha, avec mipmaps ; le culling propre
a chaque materiau reste intact, dont une surface double face.

Au premier import dans une copie depourvue des fichiers `.import`, ouvrir
le projet avec l'editeur Godot pour les creer, relancer `--convertir` pour
appliquer les reglages limites a ces deux assets, puis reimporter. Les UID
et chemins de cache sont toujours generes par Godot.

Controles techniques : quatre tests Python de conversion et
`outils/tests/verifier_creature_silan.gd`. La conversion compare les 710
sommets a 12 poses natives, dont des instants entre echantillons ; l'oracle
independant `outils/tests/fixtures/chdfa1_oracle.json` permet de comparer
48 sommets apres import Godot, sur ces memes poses (tolerance 0,1 mm).
La scene d'inspection controle aussi le changement de clip, les boucles
et la pause. Cela ne remplace pas le controle visuel du rendu GPU.

### Premier gabarit humanoide natif — inspection du 15 novembre

```bash
flatpak run org.godotengine.Godot --path /home/ludo/jeu/ryzom/ryzom-godot res://scenes/silan_personnage.tscn
```

1 : repos ; 2 : marche ; 3 : course ; fleches : onze clips, dont les pas
gauche/droit, le recul, le saut et les quatre clips de nage ;
Espace : pause ; souris/molette/R : vue. Le clip `saut` montre maintenant
l'aller-retour complet de l'adaptation, depuis les poses natives d'entree
dans l'eau. Il revient a sa pose de depart ; Espace le rejoue une fois termine.
Sept pieces natives (torse, jambes, bras, mains, bottes, cuir chevelu et visage) sont assemblees
sur un seul squelette. La fiche est
`company_of_the_drill_loge_master_z_h_b1.creature` : il s'agit du gabarit de la
reference publique, pas d'une identite ou apparence serveur actuelle confirmee.
La scene n'ajoute aucun PNJ dans Silan et ne remplace pas l'avatar jouable.

Conversion : `python3 outils/importer_personnage_silan.py --convertir` ;
sans `--convertir`, le controle reste en lecture seule. Sources et empreintes
dans `donnees/silan/personnage_reference.json`, modele dans
`modeles/silan/personnages/gabarit_zorai/`. Les cinq vetements utilisent
MeshMRMSkinned ; le visage MeshMRM conserve ses poids floats, sans quantification.

Les 79 os natifs comprennent 53 os references par les palettes. Seuls ces
derniers sont exportes. Les matrices globales natives sont echantillonnees
a 480 Hz (960 Hz pour les pas chasses et le recul) sur une hierarchie a plat :
cela conserve l'annulation des echelles
parentes NeL (UnheritScale), dont les matrices relatives peuvent cisailler.
Les noms, inverse-bind et parents natifs sont conserves dans les donnees ;
ce rig ne constitue pas un rig de retargeting ou un portage des accessoires.
Les 26 os hors palettes, notamment un Dummy non representable en TRS, ne sont
pas utilises pour le skin de ces sept pieces. Le chemin d'import du Yubo garde
sa hierarchie et son echantillonnage precedemment valides.

Correctif de la capture du 15 novembre a 05:45 : la partie du crane manquante
vient de la piece HairItemList non importee, pas d'une opacite du materiau.
La variante native rasee `zo_cheveux_shave01.item` complete maintenant le visage.
C'est un choix de presentation du gabarit ; la coiffure d'un PNJ reel depend
notamment des donnees d'apparence. Ce mecanisme est visible dans
[character_cl.cpp](https://raw.githubusercontent.com/ryzom/ryzomcore/core4/ryzom/client/src/character_cl.cpp).

Les semelles descendaient sous le plancher de l'inspection. L'importateur
mesure leur minimum sur toutes les images exportees, rebond de l'instance
compris. La scene applique un rehaussement constant par clip avec une marge
de 2 mm, sans annuler les variations de hauteur pendant le mouvement.
Le test verifie les semelles importees sur les trois clips, y compris apres
changement d'animation. Ce calage concerne la presentation d'inspection.

Correctif du rebond de course : la piste native `pos` de l'instance melange
progression horizontale et mouvement vertical. Elle etait entierement ecartee
pour jouer l'animation sur place, laissant le bassin a hauteur constante.
Le parent du rig conserve maintenant le delta vertical natif depuis t=0
(NeL Z vers Godot Y), sans progression horizontale. L'amplitude mesuree est
de 25,796 cm en course et 4,285 cm en marche ; aucune oscillation artificielle
n'est ajoutee. L'oracle inclut cette translation dans les positions attendues.
La course du personnage zorai est validee visuellement par Ludo le 15 novembre 2026.

Les 12 DDS proviennent des archives natives et sont convertis en PNG sans
changer les pixels. Les suffixes Panoply sont selectionnes pour la peau zorai
et les indices de couleur interpretes a partir de la fiche ; la correspondance
exacte des teintes reste a confirmer dans le client. Les materiaux speculaires
conservent leur diffuse opaque. Leurs reflets sont maintenant branches avec
F6 ; le maquillage et les morphs du visage restent a porter. Les roles de
l'alpha et de la texture de reflet sont
documentes dans [material.h NeL](https://raw.githubusercontent.com/ryzom/ryzomcore/core4/nel/include/nel/3d/material.h).

`outils/tests/verifier_personnage_silan.gd` compare les sept pieces importees
a 33 poses natives de 32 points chacune : 7 392 comparaisons, ecart maximal
0,0764 mm (tolerance 0,1 mm). Sept pieces, 13 surfaces opaques, textures,
squelette unique et inspection des onze clips controles. Le rebond du bassin
en course et l'absence de derive horizontale sont controles sur 417 poses.
Suite Python :
46 tests reussis. Les tests de base et des complements du Yubo passent aussi.
Course validee visuellement ; teintes et effets des materiaux restent a valider.
Aucune archive reconstruite pour ce lot.

### Deplacements du zorai — laboratoire du 15 novembre

```bash
flatpak run org.godotengine.Godot --path /home/ludo/jeu/ryzom/ryzom-godot res://scenes/silan_personnage_deplacements.tscn
```

ZQSD / WASD / fleches deplacent le personnage selon la camera ; Maj fait
courir. Clic + souris : orbite, molette : zoom, R : recadrer. Espace met en
pause la physique et l'animation ; Retour arriere revient au depart.

Les trois clips et le modele valides sont reutilises. L'importateur mesure
la progression horizontale de la piste native `pos` et l'inscrit dans
`personnage_reference.json` : 1,667 m/s en marche, 6 m/s en course. La capsule
se deplace par `move_and_slide` ; le visuel tourne dans la direction du
deplacement, avec le +Z natif comme avant. La vitesse de lecture suit la
distance reellement parcourue, y compris contre les murs ; l'arret repasse
au repos. La verticale de `pos` reste dans le modele et conserve le rebond.

`scripts/personnage_mobile_silan.gd` utilise une capsule provisoire de
0,35 m de rayon et 2 m de hauteur ; elle ne represente pas les PACS natifs.
Le terrain ferme et ses obstacles servent uniquement aux essais. La scene
ne remplace pas l'avatar par defaut de Silan ; saut, nage, combat et monture
restent a porter sur le personnage natif.

`outils/tests/verifier_deplacements_personnage_silan.gd` controle les entrees,
le sol, les deux vitesses, la cadence, l'orientation, l'arret au mur, les
diagonales, la pause/reprise, les bords et le retour au depart : aucun echec.
Le controle des 2 016 points du skin et du rebond passe encore, ainsi que
les 46 tests Python. Deplacements, changements d'allure et appuis au sol
valides visuellement par Ludo le 15 novembre 2026 dans le laboratoire.

### Zorai sur la carte jouable — bascule F11

Dans `scenes/silan_jeu.tscn`, le Zoraï est le personnage par défaut au
lancement. F11 permet de passer au prototype et de revenir au Zoraï.
L'activation range automatiquement l'arme tenue et
la remet au retour au prototype, avec sa qualite, si elle est toujours dans
le sac et qu'aucune autre arme n'a ete choisie. Aucun objet n'est retire du
sac. Cela corrige le cas ou l'epee de depart maintenait le prototype affiche
alors que le mode zorai etait actif. L'inventaire conserve aussi sa commande
« Ranger l'arme · mains nues » pour un choix manuel.
Le controleur et sa capsule restent ceux du joueur existant. Verr. Maj
active/desactive une vraie marche a environ 1,667 m/s ; le petit trot
conserve la vitesse reglee par Ludo et Maj donne la course lorsque la
marche est desactivee. En mode zorai
mains nues, le recul au sol
est limite aux 1,62 m/s mesures dans son clip natif (pas de course arriere
disponible dans ce lot). F11 retablit les vitesses du prototype. Le visuel adapte sa cadence a la distance
reellement parcourue et garde le rebond natif. Le repos/marche/course est
choisi selon la vitesse reelle ; le modele +Z est tourne dans le sens du trajet.

`scripts/apparence_zorai_silan.gd` conserve automatiquement l'apparence et les
animations du prototype pour gestes,
equipement tenu et garde. Le HUD indique la raison.
Le zorai revient lorsque les conditions permettent ses clips disponibles.

Sur le dragon, le Zoraï garde maintenant son apparence au sol et en vol.
`selle_zorai.tres` porte les poses natives de
`fy_hom_idle_in0_monture.anim`, sur le squelette Zoraï existant, à 120 Hz.
`outils/preparer_selle_zorai_silan.py --convertir` reproduit cet asset sans
reconstruire le modèle, ses textures ni ses autres animations. Les empreintes
des deux sources et leur licence figurent dans la ressource.
Le visuel devient enfant de `Corps` en selle pour suivre le dos animé et
ses inclinaisons. Le bassin reste calé au point d'assise de l'ancien cavalier ;
le trajet vient du dragon. La descente restitue le parent et le calage à pied.
Le contrôle d'apparence couvre les trois animations du dragon, F11 en vol,
la suspension et le retour à pied. Le rendu en jeu reste à valider par Ludo.

Le dragon de glace possède maintenant une marche et des ailes repliées au
sol (`scripts/dragon_sol.gd`). Ce modificateur complète le repos d'origine :
appuis des deux pattes arrière, levée alternée et cadence liée au trajet réel,
avec arrêt et recul. Les pieds sont calés malgré le mouvement du repos natif.
Le cycle avance à chaque pas physique, indépendamment de la fréquence d'affichage.
Après le retour de Ludo sur la rigidité du corps, le cycle anime également
le transfert de poids et la hauteur du bassin, la contre-rotation du buste
et du cou, les bras en opposition et une onde retardée dans la queue.
Les ailes repliées suivent le thorax. Les appuis sont résolus après ces
mouvements pour conserver le contact des pieds ; le cavalier suit le dos
mémorisé pendant le signal `modification_processed` du squelette.
Les allures montées au sol sont actuellement de 2 m/s, ou 8 m/s avec Maj, dans
`scripts/oiseau.gd`. Les allures du personnage et le vol restent inchangés.
La course possède son propre cycle, allongé de 3,2 à 6,4 m après le retour
sur les pas trop nombreux : cadence divisée par deux à vitesse identique,
levée des pattes à 52 cm au lieu de 36 cm, appui sur 22 % du cycle par patte
et phase de bond plus longue. Le rebond du bassin atteint 32 cm, avec des
transitions verticales adoucies. À 8 m/s : 1,25 cycle, soit 2,5 appuis par seconde.
La marche conserve son cycle de 1,4 m et sa levée de 20 cm. Bassin abaissé à
la poussée, buste
incliné vers l'avant et bras plus actifs. La transition marche/course est
progressive ; le recul monté reste à la marche. Le jarret est résolu avec
la hanche et le genou pour conserver les appuis des grandes enjambées,
sans modifier les longueurs ni les échelles des os. Le contrôle vérifie
la vitesse, l'amplitude des pas, la levée, la suspension et la glisse au sol.
Les ailes se déploient progressivement au décollage et se replient après
le contact du sol à l'atterrissage ; aucun son de battement au sol.
Le repli a été redessiné après deux retours de Ludo sur les membranes trop
plaquées : coudes décollés des flancs, poignets relevés et doigts en éventail
dans trois directions. Les bouts d'ailes repliés sont espacés d'environ
2,79 m, contre 1,83 m dans la pose précédente ; le vol reste plus ouvert.
`outils/tests/verifier_dragon_sol.gd` contrôle ces états, les appuis physiques,
les mouvements des différentes parties du corps et le contact du cavalier.
La pose est calculée dans le jeu ; aucun cycle de marche n'existe dans la
source artistique et aucun clip ni maillage validé n'est remplacé.

Sur F pour appeler le dragon, `scripts/appel_dragon.gd` joue un sifflement
original de 0,96 s, synchronisé à 0,35 s avec un geste de main à la bouche.
`scripts/geste_sifflement.gd` anime l'index et le majeur droits sur les deux
avatars, à pied, mains libres et hors combat. Avec une arme, l'appel sonore
reste possible sans lever la main armée. Le geste revient progressivement
à la pose courante à 1,65 s. Il est calculé après les animations existantes,
sans remplacer les déplacements. Les appuis répétés n'empilent pas les appels.
F pour monter ou descendre n'émet aucun sifflement.
Après le défaut signalé sur la capture de 04:46:41, le geste est interpolé
par rotations rigides, sans fondu indépendant des translations du rig à plat.
Les os conservent leur échelle et la longueur des segments. La fin du geste
et les interruptions restaurent explicitement les poses locales de départ ;
le minuteur continue en vue libre pour que la main ne reste pas à la bouche.
L'approche démarre avec le son ; le dragon apparaît à 36 m derrière et
24 m au-dessus, et arrive à 20 m/s au maximum. Le contrôle sur sol plat
mesure environ 4,8 s depuis F, contre 6,6 s auparavant, sans changer le vol
monté. Contrôle dédié : `outils/tests/verifier_appel_dragon.gd`.

F2 suspend/reprend sa lecture avec le controleur du joueur ; une selection
F11 effectuee en vue aerienne s'applique aussi immediatement. Le choix F11
n'est pas enregistre ; chaque lancement commence avec le Zoraï.

`outils/tests/verifier_apparence_zorai_silan.gd` controle le vrai joueur sur
un sol d'essai puis F11/F2 sur la carte complete : cadence, orientation,
saut/reception, pas chasses, marche arriere, conditions de nage/monture,
geste, arme, mains nues, camera, capsule, vitesses et inventaire : aucun echec.
Le test demarre avec l'epee equipee, sans preparation manuelle. Il controle
aussi le retour de sa qualite, la conservation d'une nouvelle arme choisie,
l'absence de restauration d'un objet retire et la selection pendant F2.
Le rendu des pentes et des changements d'apparence reste a valider visuellement.

Le saut garde maintenant le zorai affiche, y compris en chute et pendant la
reception. Le jeu d'animations de la fiche ne contient pas de saut terrestre ;
les poses de `fy_hom_jumpinwater.anim` sont adaptees a la demonstration.
Le clip est importe sur le meme rig et controle contre Pynel, sans retargeting.
Sa translation d'instance est supprimee pour laisser la capsule gerer la
trajectoire. La phase va de 0 a la pose repliee avec la montee puis revient
a 0 en descente, selon `sin(PI*clamp((1-velocity.y/force_saut)/2, 0, 1))`.
La tangente nulle au sommet evite l'inversion brutale du mouvement. Une chute
plus longue garde la pose etendue, sans boucle. Le calage du repos est
conserve en vol : le minimum de semelles du clip entier sert uniquement
a son inspection statique et ne doit pas ajouter de hauteur au saut physique.
La reception revient aux clips de locomotion sur le modele natif.
Ludo valide le fonctionnement du saut adapte le 15 novembre 2026.

Retour du 16 novembre : Ludo juge le saut en jeu lent, peu naturel et
trop long en distance. `jeu_silan.gd` applique maintenant une impulsion de
3,3 m/s au lieu des 5,5 m/s du prototype. Le reglage concerne Silan avec
les deux apparences ; les autres scenes gardent leur valeur initiale.
Les vitesses horizontales et la gravite sont conservees. Le controle cible
`outils/tests/verifier_saut_silan.gd` mesure sur sol plat 0,70 s et 0,58 m
de haut, 2,10 m en marche et 5,60 m en course, contre 1,15 s / 9,20 m en
course precedemment. Il couvre aussi le saut sur place, la pose haute,
le changement de sens adouci et la chute longue : aucun echec.
Ces reglages sont ceux de la demonstration, pas des valeurs serveur natives.
Le ressenti et le controle complet du personnage restent a refaire par Ludo.

Les pas chasses et le recul utilisent maintenant les etats natifs 129
(`fy_hom_strafe_gauche.anim`), 130 (`fy_hom_strafe_droite.anim`) et 146
(`FY_HOM_marche_arriere.anim`) du jeu de la fiche. Leurs vitesses mesurees
sont respectivement 2,42, 2,42 et 1,62 m/s. Seule leur verticale d'instance
est conservee, comme pour marche/course. Le deplacement physique reel
selectionne le cote ou le recul et regle la cadence ; le torse reste face
a l'avant pour les pas chasses. En recul diagonal, le corps reste tourne
vers l'oppose du trajet. Un mur lateral arrete les pas et ramene au repos.

Ces trois clips exigent 960 Hz pour tenir la tolerance du skin de 0,1 mm
(le premier essai a 480 Hz atteignait 0,1034 mm sur les bottes). Les quatre
clips precedents gardent leur echantillonnage source a 480 Hz. Les tests
controlent le sens du mouvement avec le vecteur de translation natif,
les deux cotes, le recul diagonal, Maj, la cadence, le mur lateral et le
retour aux vitesses du prototype apres F11 : aucun echec. Rendu a valider.

Le test suit toutes les images d'un saut et de sa reception, verifie les
poses synchronisees et le mouvement des jambes, puis une chute de 5 m.
Le prototype ne reapparait pas pendant ce parcours. Les controles du modele
(4 704 points, 0,0764 mm) et les 46 tests Python passent. Le Yubo de base
reste conforme (0,0253 mm). Aucune archive reconstruite.

#### Marche sur la carte — 16 novembre

Retour de Ludo : le joueur pouvait trottiner et courir, mais la carte ne
proposait pas de marche. Le clip natif etait deja importe ; a 3 m/s,
le chargeur selectionnait le clip de course. L'action `marcher` (Verr. Maj
physique) bascule maintenant `marche_active`, qui commande
`vitesse_marche_lente`, 1,667 m/s par defaut. Une pression active la marche,
la suivante la desactive ; le relachement et la repetition sont ignores.
A cette vitesse, le zorai joue son clip `marche` a sa cadence native, et
l'autre apparence utilise la marche du prototype. Desactiver Verr. Maj
retrouve le petit trot ; Maj donne alors la course. La marche prime a pied,
sans depense d'endurance de course. La vitesse des diagonales est conservee,
et la vitesse reelle ramene l'animation au repos devant un obstacle.
Nage, monture et vol ne sont pas ralentis par cette touche.

`outils/tests/verifier_marche_silan.gd` controle sur le vrai joueur les
deux apparences, les trois vitesses, la cadence, les diagonales, le mur,
la priorite des touches et l'endurance : aucun echec. Le controle complet
du personnage comprend maintenant un passage en marche native ; commande
fournie a Ludo pour execution dans son terminal. Le laboratoire natif
separe conserve sa marche deja disponible sans cette bascule.
Les reglages de saut presents au debut de ce lot sont conserves, sans
modification. Rendu et transitions de la marche a valider visuellement.

#### Aperçu du saut — correctif du 16 novembre

Correctif de l'inspection du saut, signale par Ludo le 16 novembre : le
clip natif d'entree dans l'eau (0,9 s) etait lu une seule fois, puis restait
sur sa pose finale repliee. L'option `apercu_saut_complet` de l'inspection,
activee seulement pour le personnage, lit maintenant le clip puis son
retour. La pause/reprise conserve le sens de lecture et Espace rejoue le
cycle termine. Choisir une animation la reprend toujours depuis t=0,
y compris si elle etait deja selectionnee. Les tests suivent la lecture
reelle, son retour, la pause et le rejeu, en plus des poses du skin.
Le saut physique de F11 et les assets natifs restent inchanges.

#### Nage du zorai — 16 novembre

F11 conserve maintenant le zorai dans l'eau. Les quatre animations viennent
du jeu `fy_hom_swim__.animation_set`, derive de la meme base que la fiche :
`fy_hom_swim_idle.anim` (etat 0), `fy_hom_swim_front.anim` (etat 2),
`fy_hom_swim_front_speed.anim` (etat 1) et `fy_hom_swim_back.anim` (etat 146).
Les vitesses horizontales mesurees dans les pistes natives sont de
1,1 / 2,2 / 0,6615 m/s. Le controleur garde ses vitesses de 3/5 m/s ;
la cadence suit le trajet horizontal reel. Maj choisit la nage rapide,
le recul choisit son clip et le lateral oriente la nage avant dans le trajet.
L'arret revient au repos dans l'eau. La plongee verticale conserve ce repos.

Ces clips dependent de la hauteur `pos.Z` et de l'inclinaison `rotquat`
de l'instance. Le client les applique dans
[CCharacterCL::updateDisplay](https://github.com/ryzom/ryzomcore/blob/core4/ryzom/client/src/character_cl.cpp#L6795-L6992).
Pour la nage, l'importateur explicite les valeurs natives des racines,
afin de desactiver la reconstruction du repere de bind de l'aperçu Pynel,
puis inclut hauteur et rotation natives dans les poses globales des os.
La translation horizontale reste fournie par la capsule. Il n'y a pas de
seconde application du rebond ou du calage terrestre des semelles.
Le calage de l'inspection isolee reste distinct, pour garder les pieds
au-dessus de son plancher. Les sept animations preexistantes, les donnees
de geometrie et les douze PNG ont des empreintes identiques au lot precedent.

Le controle du skin importe couvre maintenant 7 392 comparaisons sur
33 poses : ecart maximal 0,0764 mm, aucun echec. Deux tests Python couvrent
les racines explicites sans mutation des sources et le maintien de la
hauteur/rotation sans trajet horizontal. Le test du vrai joueur couvre
l'entree/sortie d'un volume d'eau, les quatre clips, leur cadence, le sens
du mouvement, l'inclinaison du corps, la plongee verticale, la pause/reprise,
F11 dans l'eau et le retour au calage terrestre. Les autres controles de
F11, du saut, de l'equipement et de F2 sur Silan passent toujours.

Le rendu de la nage et des transitions reste a valider visuellement.
La flottaison et la plongee 3D restent celles du prototype ; ces clips
de nage de surface ne constituent pas un portage des regles natives de nage.
Aucun export ou ZIP reconstruit par Codex pour ce lot.

#### Reflets du zorai — 16 novembre

L'importateur du personnage conserve maintenant les references de cubemap
des neuf surfaces Specular dans les metadonnees glTF et dans la section
`reflets` de `donnees/silan/personnage_reference.json`. Les variantes des
six CTextureMultiFile sont selectionnees avec l'indice `texture` de chaque
piece de la fiche : sept surfaces utilisent `spec_luxe.dds`, une utilise
`spec_base.dds` (`legs_0`), une `spec_eye_tryker.dds` (`face_0`). Le nom
de cette derniere texture est conserve tel qu'il figure dans le modele,
sans le reinterpreter a partir du peuple du personnage.
Le client selectionne la variante via
[SInstanceCL::createLoading](https://github.com/ryzom/ryzomcore/blob/core4/ryzom/client/src/entity_cl.cpp#L194-L204).
La comparaison visuelle avec le client reste necessaire.

Les trois images de 64 x 64 pixels viennent de `characters_maps_hr.bnp`.
Elles sont repetees sur les six faces, comme dans leurs cubemaps natives.
Leur RGB est conserve meme lorsque l'alpha de la cubemap source est nul.
Sources, empreintes et variantes sont dans la fiche existante. Les trois
PNG sont ranges avec le modele dans `modeles/silan/personnages/gabarit_zorai/` ;
aucun nouveau dossier de livraison ou de metadonnees n'est necessaire.

Le chargeur de reflets deja utilise pour le camp pose des overrides prives
sur les neuf surfaces. Son shader ajoute la cubemap modulee par l'alpha
diffus sans rendre la surface transparente. Les quatre autres surfaces,
le maillage, le squelette et les onze animations sont conserves ; le binaire
glTF et les douze diffuses PNG ont les memes empreintes qu'avant ce lot.
L'import sans perte et sans correction de frange preserve les couleurs
opaques et les masques de reflet. Le diffuse reste eclaire par Godot.

F6 compare les reflets dans l'inspection du personnage et le laboratoire
de deplacement. Sur Silan, la meme touche commande le decor et le zorai,
y compris si F6 est presse avant le premier F11. L'etat est conserve
pendant les changements d'animation et les bascules d'apparence.

`outils/tests/verifier_reflets_personnage_silan.gd` controle les neuf
surfaces sur deux instances, trois cubemaps partagees, les dix-huit images
transmises, les neuf diffuses avec leur alpha, les variantes, l'opacite,
les onze clips, F6, le laboratoire et la liberation des surfaces. Le controle
du vrai joueur passe aussi F6 avant/apres F11 et toutes les regressions
de locomotion/nage. Skin importe : 7 392 comparaisons, 0,0764 mm maximum.
Le Yubo de base reste conforme. Dix tests Python des reperes/reflets passent.
Les controles du paquet ont ete etendus pour Vibe ; aucun PCK ou ZIP n'a
ete fabrique ou teste par Codex pour ce lot. Ludo valide visuellement les
reflets du zorai le 16 novembre ; leur comparaison au client reste ouverte.

### Inventaire des PNJ publics — controle du 15 novembre

L'inventaire de `promptvibe/pnj/pnj.json` est verifie : trois references,
sept sources avec SHA-256, six pieces equipees et un squelette commun.
Les listes equipment/chat_parameters, les positions et les angles concordent
avec les PROPERTY/PT/ANGLE directs de la primitive. La tete vide est conservee,
sans attribuer a ces PNJ la coiffure choisie pour l'inspection du gabarit.
Les sorties sont reproductibles ; une shape manquante simulee dans l'index
en memoire fait echouer la generation sans ecraser les sorties precedentes.

Un controle sans affichage sur la carte complete retrouve du terrain sous
les trois positions publiques. Le Z=0 de la primitive n'est pas l'altitude
du sol Godot :

| Reference brute | X Godot | Z Godot | Hauteur du terrain |
| --- | ---: | ---: | ---: |
| bland_marchand_rm$fct_rm_merchant$ | 22,7129 | -31,2510 | 5,0911 m |
| chiang_the_strong$fct_ranger_leader$ | 26,7930 | -36,4805 | 7,2966 m |
| nbland_marchand_larmor$fct_larmor_merchant$ | 32,9707 | -32,6484 | 5,2004 m |

Les rayons verticaux sur les collisions retrouvent ces hauteurs a moins
de 0,3 mm. Ce sont des mesures de preparation, pas des placements ajoutes
au jeu ni une confirmation de l'etat actuel du camp. Les overrides
d'equipement restent bruts. Vibe prepare maintenant les declarations de
menus/boutiques et la mission WELCOME_RYZOM_CORE, sans inventer leurs
traductions ou les regles du serveur.

### Deplacements du Yubo — scene d'essai

Un controleur independant `scripts/yubo_silan.gd`, instancie par
`scenes/yubo_silan.tscn`, ajoute gravite, collision, promenade et fuite
au modele valide. Ces comportements sont ceux d'une demonstration :
aucune population ni IA serveur n'est recreee a partir de suppositions.

```bash
flatpak run org.godotengine.Godot --path /home/ludo/jeu/ryzom/ryzom-godot res://scenes/silan_yubo_deplacements.tscn
```

Trois Yubos alternent repos et promenade dans un petit terrain d'essai avec
obstacles. Un clic sur un animal ou Tab le selectionne ; Maj + Tab revient
au precedent. L'anneau jaune indique la selection. Maj + clic au sol donne
une destination a l'animal selectionne ; un glisser reste une rotation de
camera. Le point jaune marque la destination, dans la limite du territoire.
A active/desactive sa promenade automatique ; 1 l'arrete ; 2 le fait marcher ;
3 declenche une fuite. G commande la promenade pour tout le groupe.
4 joue l'aboiement anime (sans son) ; 5 joue une reaction a un coup,
sans infliger de degats. Les deux gestes suspendent la locomotion, puis
rendent le controle a la promenade ou au repos choisi.
Espace suspend/reprend physique et animations de tous les animaux.
Retour arriere replace le groupe au depart ; la camera suit la selection.
Clic + souris, molette et R restent disponibles. La selection fonctionne
aussi pendant la pause, les commandes de comportement attendent la reprise.
Ce laboratoire est separe de Silan.

Les fichiers NeL comportent une piste `pos` de l'instance, distincte des
os : elle parcourt environ 0,55 m en marche et 1,76846 m en course par
cycle de 0,5 s. A l'echelle graphique de 1,3, les vitesses de reference
sont 1,43 et 4,597993 m/s. Le controleur utilise ces references ; la
cadence de lecture suit la distance horizontale reellement parcourue.
Ce ne sont pas des valeurs de vitesse serveur affirmees pour la production.
Sources, empreintes et calculs : `donnees/silan/deplacements_yubo.json`.
Reproduction, sans modifier les assets valides ni les archives du client :

```bash
python3 outils/preparer_deplacements_yubo_silan.py --convertir
```

La capsule d'essai utilise un rayon de 0,32 m et une hauteur ajustee au
visuel (au moins 0,64 m) ; elle ne constitue pas un portage des collisions
PACS de l'animal. Le personnage physique suit le sol, atteint une cible,
reste dans un rayon de 3,5 m et abandonne un deplacement bloque. Le
contournement des obstacles et la navigation serveur restent a porter.
Les sondes de sol font maintenant arreter l'animal avant un bord ou une
pente trop forte. Lorsque les nappes du monde sont transmises au controleur,
leur polygone et leur transformation empechent aussi l'entree dans l'eau.
Il s'agit de protections du prototype, pas d'une reproduction des PACS serveur.

`outils/tests/verifier_deplacements_yubo_silan.gd` simule la marche, la
course, l'orientation, les arrivees, une fuite, un mur, 900 images de
promenade et les commandes de pause/reprise. Les controles physiques passent.
Ludo valide les deplacements des Yubos le 15 novembre 2026. Cette validation
ne couvre pas les cinq clips supplementaires et leurs transitions.

### Cinq clips natifs supplementaires — 15 novembre

Le complement vient du meme `dag_default__.animation_set`, lu directement
dans le cache client. Aucun chiffre d'exemple du catalogue Vibe n'est utilise.

| Clip | Source NeL | Duree | Usage |
| --- | --- | --- | --- |
| Repos 1 | `TR_MO_dag_idle1.anim` | 2 s | Repos autonome varie |
| Repos 2 | `TR_MO_dag_idle2.anim` | 2 s | Repos autonome varie |
| Aboyer | `TR_MO_dag_idle_aboie.anim` | 4 s | Touche 4 du laboratoire, sans son |
| Impact | `TR_MO_dag_impact.anim` | 0,866667 s | Touche 5, reaction sans degats |
| Mort | `TR_MO_dag_mort.anim` | 1,1 s | Inspection seulement |

Les fleches de `scenes/silan_creature.tscn` parcourent les huit clips.
Les gestes et la mort ne bouclent pas ; les variantes de repos bouclent.
La pause collective du laboratoire suspend aussi les gestes. Le controleur
refuse la mort comme commande de jeu : aucun combat n'est ajoute par ce lot.

`scripts/animations_yubo_silan.gd` copie les pistes du complement vers le
squelette du modele valide, apres verification des os et poses de repos.
Le modele de base, ses trois clips, ses materiaux et textures restent intacts ;
le maillage du complement n'est pas ajoute a la scene jouable.
Sources, empreintes et durees : `donnees/silan/animations_yubo.json`.

```bash
python3 outils/preparer_animations_yubo_silan.py             # controle en lecture seule
python3 outils/preparer_animations_yubo_silan.py --convertir # complement source uniquement
```

`outils/tests/verifier_animations_yubo_silan.gd` compare le skin du modele
de base anime par les nouvelles pistes a 20 poses natives de 48 points :
ecart maximal importe 0,0280 mm pour une tolerance de 0,1 mm.
Le controle couvre aussi le retour au repos, la pause, les commandes 4/5
et l'inspection des huit clips. Validation visuelle encore a faire par Ludo.

### Essais sur la carte et performances — ajouts du 15 novembre

Dans `scenes/silan_jeu.tscn`, **F5** sauvegarde l'exploration et les systemes
du prototype : sac, equipement tenu/porte, coquilles, niveaux et XP des quatre
branches. **Maj + F5** restaure cet etat, avec position, orientation et camera
(orbite, inclinaison et distance). Le fichier reste disponible entre sessions ;
il faut demander le retour, aucun chargement automatique ne change le depart.
Chaque enregistrement remplace `user://repere-silan.json`, dans les donnees
Godot de l'utilisateur ; aucun fichier de repere n'est cree dans le projet.
Le fichier du prototype `partie.json` est independant et reste intact.

Le repere exige un personnage a pied au sec, sans action ni extraction en
cours. La vue aerienne, la nage et la monture suspendent cette commande.
L'emplacement doit correspondre au relief natif ; les toits ne servent pas
de repere. Au retour, hauteur, eau et espace libre pour la capsule sont
verifies de nouveau. Un obstacle apparu depuis l'enregistrement empeche le
retour. Un document illisible/incompatible est conserve, sans deplacer le joueur.
Un fichier temporaire puis remplacement protegent le repere precedent.

`scripts/repere_silan.gd` ecrit le format version 2, identifie comme
`prototype_silan_1` pour la progression. Les anciens reperes version 1
restaurent uniquement emplacement et camera et conservent le sac courant.
Le format version 2 exige 24 cases coherentes, des objets connus, equipement
effectivement possede, quantites/qualites positives et niveaux/XP valides.
Tout est verifie avant de changer la position ou la progression. Les signaux
du sac et des competences actualisent l'interface sans accorder d'XP au chargement.
Les regles de ces systemes restent celles du prototype ; missions, jauges,
barre de gestes, Yubos et veines temporaires ne sont pas restaures par ce lot.
Les controles headless et
diagnostics d'export desactivent tout acces au vrai repere ; les tests doivent
fournir explicitement un chemin temporaire via la meta `repere_silan`.
`outils/tests/verifier_repere_silan.gd` controle F5/Maj+F5 dans le viewport,
persistance, camera, sac/equipement/coquilles, niveaux/XP, compatibilite v1,
JSON invalides, absence d'application partielle, sol/eau/obstacles et exclusions.
Validation visuelle encore a faire ; les archives existantes precedent cet ajout.

Dans `scenes/silan_jeu.tscn`, trois Yubos apparaissent au village dès le
lancement, à la demande de Ludo le 16 novembre. Ils se promènent dans un
rayon de 3 m autour de leurs emplacements. **F10** les masque ou les réaffiche
au village, même si le joueur s'est éloigné. Le placement cherche un sol libre
au nord du départ (24, 48), avec la hauteur du relief natif, hors de l'eau
et des obstacles. Le ciblage et les réactions à l'approche restent disponibles.
Ces positions sont des placements de démonstration, pas des populations
natives confirmées ; les animaux ne sont pas sauvegardés.
Le manifeste des 6 032 instances statiques reste intact.

Les Yubos sont selectionnables dans la carte jouable : clic gauche
bref sur un animal, Tab pour le prochain visible, Maj + Tab pour le precedent.
L'anneau jaune et la fiche en bas affichent le nom, la distance et l'activite.
Echap libere la cible et reste disponible pour fermer l'inventaire.
La portee de selection du prototype est de 30 m ; les murs et le terrain
bloquent le pointage et la recherche au clavier. Un glisser de camera
ne selectionne pas d'animal. Passer en vue aerienne, s'eloigner de plus de
30 m ou retirer le groupe par F10 libere la cible. Ce ciblage est independant
du combat du prototype et n'ajoute pas de caracteristiques de combat supposees.
Controles : `outils/tests/verifier_ciblage_silan.gd` (rayons physiques,
occultation, entrees, portee et nettoyage) et test d'integration F10 sur Silan.

Les Yubos temporaires reagissent aussi a l'approche du personnage : au repos,
a moins de 2 m et sans obstacle entre eux, ils se tournent vers le joueur
et jouent l'aboiement natif sans son. Le geste termine, ils reprennent le
repos puis leur promenade. La reaction est declenchee une seule fois par
approche ; s'eloigner d'au moins 4 m la rearme. La surveillance se fait cinq
fois par seconde pour les trois animaux au maximum. Elle laisse terminer
une marche ou une action, et ignore les animaux en pause ou sous commande
manuelle, le personnage en l'air, a la nage, sur le dragon ou en vue aerienne.
Ces regles et distances servent la demonstration, sans reproduire l'IA serveur.
`reactions_approche` sur le groupe permet de les desactiver pour un controle.
Test : `outils/tests/verifier_reactions_yubo_silan.gd` (approche, regard,
mur, pause/exclusions, absence de repetition, reprise et rearmement).
Le ciblage affiche alors « Aboiement anime (sans son) ». Rendu a valider en jeu.

**F3** affiche/masque un panneau de mesures : FPS, pire image de la periode,
temps CPU de traitement/physique, appels de dessin, primitives, memoires
retournees par Godot, carte/pilote et position du joueur. Il indique le
profil du sol et le nombre de patches HD. Les mesures sont rafraichies
deux fois par seconde quand le panneau est visible. Il n'ajuste pas la
qualite graphique, n'ecrit pas les preferences et ne mesure pas le temps GPU.
Sans affichage, cette limite est explicite dans le panneau.

Controle du lot sur les sources : `verifier_interactions_yubo_silan.gd`
verifie selection/pointage/pause/reset et un bord physique reel ;
`verifier_faune_essai_silan.gd` verifie obstacles/eau, F3 et activation/retrait
sur Silan, avec promenade prolongee et plusieurs cycles de nettoyage.
Les modeles, clips et textures precedemment valides ne sont pas remplaces.

Les archives `export/correctif-lenteur-20261114/` precedent ce lot. Leur
reconstruction et leurs controles restent confies a Vibe. La validation
du rendu GPU et de la fluidite appartient a Ludo.

Une diffuse locale `ju_mo_dag.dds` de 512 pixels existe dans le profil client,
mais aucune correspondance avec l'index PadUI n'a ete trouvee. Elle reste
non integree, en attente de confirmation de sa source ; details dans
`collaboration/CANDIDAT_TEXTURE_YUBO.json`. La diffuse native reste affichee.

## Populations de la faune — 19 novembre 2026

Les populations de Silan sont lues dans `donnees/silan/populations_faune.json`,
absent de ce depot ; `scripts/populations_faune_silan.gd` ne fait rien
sans lui. Apparition sous 150 m du joueur, disparition au-dela de 200 m,
120 animaux maximum, positions reproductibles (graines fixes par groupe).
Les deux Ocyx (cclfx3, cclfx7) ont ete importes nativement. Lot 5 ajoute les
sept dernieres fiches : slaveni cpdfx1 (ju_mo_sapenslaver.shape, 240 Hz),
cratcha cpefx3 (fo_carnitree.shape, 240 Hz) — plantes immobiles via
`plante_silan.gd` ; torbak ccdfx3 (tr_mo_jungler.shape, 480 Hz), kipesta
ckjfx4 (tr_mo_kitikil.shape, 480 Hz), cray_dominant chefx7
(tr_mo_estrasson_boss.shape, 480 Hz, tolerance 3,5 mm), kirosta_dominant
ckffx7 (tr_mo_kitinega_boss.shape, 240 Hz). Rendu a valider visuellement par
Ludo.

## Suite : elements manquants du camp

Les tentes des quatre peuples ne figurent pas dans les `.ig` importes.
Les donnees du client confirment notamment les associations
`object_tent_fyros.creature` -> `ge_mission_tente_fy.shape`, et les
equivalents Matis, Tryker et Zorai. Ces objets passent par les sheets des
entites du jeu. Leur modele est disponible ; leurs positions ne sont pas
contenues dans les fiches examinees.

`outils/preparer_camp_silan.py` utilise desormais les lecteurs complets de
Pynel pour `leveldesign.bnp/sheet_id.bin` et `creature.packed_sheets`.
L'ancienne extraction bornee par signatures a ete remplacee apres
localisation de la bibliotheque installee avec RyzTart.
L'inventaire actuel couvre 25 fiches et 10 modeles statiques distincts.
Neuf de ces modeles existent dans les BNP examines ; la reference
`ge_mission_lesson.shape` n'y a pas ete retrouvee. Elle est conservee
comme absente dans le catalogue, sans empecher la preparation des autres.
Ces modeles sont des candidats de camp, pas une liste prouvant leur
presence ni leur emplacement sur Silan.

Pynel 0.16.0 a ete trouve dans
`~/.local/share/Ryztart/lib/python3.12/site-packages/pynel/`.
Le Python de cette installation est `~/.local/share/Ryztart/bin/python`.
`outils/silan/environnement.py` permet aussi au Python systeme d'importer
les lecteurs Python purs de Pynel sans copier ni modifier l'installation.
La lecture complete du fichier reel a ete verifiee : les 25 associations
du catalogue sont retrouvees. L'echelle et le drapeau de traversabilite
de chaque fiche sont egalement conserves, puis appliques aux placements.
Pynel fournit le lecteur des donnees ; il ne fournit pas les positions
serveur absentes. Ludo confirme ne pas avoir recupere ces fichiers.

Conversion realisee le 14 novembre : les neuf modeles disponibles sont
convertis et importes dans Godot. Ils comprennent sept modeles de tentes,
un stand et un feu eteint. Les 33 textures diffuses distinctes sont presentes
et chargeables ; 29 nouvelles configurations de textures ont ete reglees
en compression VRAM avec mipmaps. La reference `ge_mission_lesson.shape`
reste absente, et `ge_feudecamp.ps` est un effet de particules non converti.
Le catalogue est ecrit ; le fichier de placements reste absent.

Vue d'inspection des dix modeles actuels, independante de la carte :

```bash
flatpak run org.godotengine.Godot --path /home/ludo/jeu/ryzom/ryzom-godot res://scenes/silan_objets_camp.tscn
```

Fleches gauche/droite : modele precedent/suivant ; clic + souris : tourner ;
molette : zoom ; R : recadrer ; F6 : activer/desactiver les reflets Karavan.
S ouvre directement le stand. G masque/affiche la grille de pas un metre et
les axes natifs de deux metres : X rouge, Y vert (Godot -Z), Z bleu (haut).
Les dimensions du modele courant sont affichees dans son repere, dans
l'ordre X / Y natifs / hauteur. Ces reperes ne servent pas au cadrage.
La vue demarre desormais sur cette tente. Les objets sont presentes un par un dans leur
repere de modele ; ce ne sont pas leurs placements sur Silan.
La geometrie, les textures importees, les collisions et la navigation sont
verifiees par `outils/tests/verifier_modeles_camp_silan.gd` : dix modeles,
40 textures diffuses, zero echec. Le 14 novembre, Ludo confirme que les tentes sont
bien visibles apres les corrections ci-dessous. La comparaison des dimensions
et de l'orientation avec le client d'origine reste a faire.
Les ZIP deja fabriques ne sont pas reconstruits par cette conversion.

Controle des reperes du 15 novembre :
`outils/tests/verifier_reperes_camp_silan.py` compare les dix glTF aux shapes
locales avec le lecteur independant Pynel. Les 8 371 positions, les normales,
l'ordre des triangles et les passes de materiaux sont identiques apres
conversion NeL (x,y,z) vers Godot (x,z,-y). L'echelle artiste est aussi
controlee sur les noeuds ; cette commande reste en lecture seule :

```bash
python3 /home/ludo/jeu/ryzom/ryzom-godot/outils/tests/verifier_reperes_camp_silan.py
```

Ce controle a revele l'oubli de `_DefaultScale` pour le stand : sa geometrie
brute de 4,2576 / 4,7753 / 6,3125 m (X/Y/hauteur natifs) doit recevoir les
facteurs 1,087902 / 0,937847 / 0,643729 de l'artiste. Ses dimensions deviennent
4,6319 / 4,4785 / 4,0635 m. Dans
[SInstanceCL::setScale](https://github.com/ryzom/ryzomcore/blob/core4/ryzom/client/src/entity_cl.cpp#L234-L243),
le client appelle `setRelativeScale`, qui conserve cette echelle artiste.
La position et la rotation sont en revanche remplacees lors de
[CCharacterCL::updateDisplay](https://github.com/ryzom/ryzomcore/blob/core4/ryzom/client/src/character_cl.cpp#L7052-L7068) ;
la rotation de modelage de 180 degres du stand n'est donc pas ajoutee.

`outils/preparer_camp_silan.py` applique maintenant cette echelle au noeud
glTF, avant que la fiche et le placement soient appliques par le parent.
Le correctif est idempotent ; seul le stand a une echelle non unitaire dans
ce lot. Ses positions, normales, indices, UV et materiaux ne sont pas
reecrits, et aucun placement du stand n'est ajoute a Silan. Le controle Godot
des dix modeles retrouve ces dimensions apres reimport, avec les 40 textures,
les collisions et la navigation ; le controle des reflets Karavan passe aussi.
Ludo valide visuellement le rendu du stand corrige le 15 novembre 2026.
La comparaison des dimensions, orientations et placements au client actuel
reste ouverte.

Correction du retour visuel du 14 novembre : le socle de la tente Fyros et
les pieds du stand etaient dans la geometrie, mais le convertisseur historique
forcait `alphaMode=MASK` sur tous les materiaux. L'alpha de la texture de
l'armature du stand ne depasse pas 78/255 : le seuil impose de 0,5 effacait
toute cette surface. La texture des elements Fyros contient aussi beaucoup
d'alpha nul, partage entre du bois opaque et des surfaces reellement decoupees.

`outils/silan/materiaux.py`, appele par l'importateur, respecte maintenant
les flags de surface du CMaterial NeL : test alpha 0x200, double face 0x100.
Le bois sans test alpha est opaque ; les cordes et autres decoupes gardent
leur seuil natif. Les neuf modeles du camp ont ete reconvertis et reimportes,
avec verification que tous les buffers binaires et primitives sont inchanges.
Le test Godot des modeles controle aussi la transparence, le seuil et le
culling par materiau. Deux regressions Python couvrent le partage d'une
texture entre bois opaque et decoupe, ainsi que les decoupes double face.
Ludo confirme ensuite que les tentes sont bien visibles.

Retour suivant : la tente Karavan n'affichait que quelques traits jaunes.
Son materiau utilise le shader NeL `Specular` : selon le contrat
[CMaterial](https://github.com/ryzom/ryzomcore/blob/core4/nel/include/nel/3d/material.h),
la texture du slot 0 est additionnee au reflet du slot 1 pondere par son
alpha. Cet alpha n'est donc pas une opacite diffuse glTF, meme si le flag
alpha test est present. L'application generique du flag ne suffit pas.
La conversion conserve maintenant la diffuse opaque pour ce shader et
signale explicitement le rendu provisoire dans `extras.nel_rendu`.
Ce premier correctif de visibilite ne reproduisait pas encore la cubemap.
Le modele Karavan a ete reconverti, sans changement de sa geometrie.
Le test Godot verifie son opacite ; un test Python couvre cette exception.
La vue d'inspection affiche des noms lisibles et ne liste plus toutes les
variantes de sheets sur une ligne qui deborde de la fenetre.
Ludo confirme la visibilite des tentes apres ce correctif.

Les reflets Karavan sont maintenant prepares par
`outils/preparer_reflets_camp_silan.py --convertir`. Le script lit le catalogue
et le materiau existant sans reconvertir le modele. La texture native
`characters_maps_hr.bnp/spec_caravan.dds` fournit les six faces identiques
de 64 x 64 pixels, comme le demande le `CTextureCube` du slot 1. Le PNG et sa
provenance sont dans `modeles/silan/reflets_camp/` et
`donnees/silan/reflets_camp.json`. L'exporteur controle l'empreinte du glTF.

`scripts/reflets_camp_silan.gd` construit la cubemap et pose un ShaderMaterial
sur chaque instance concernee. `shaders/reflet_nel.gdshader` garde la diffuse
eclairee et ajoute la cubemap modulee par son alpha, sans ecrire `ALPHA`.
La tente reste donc opaque et recoit les ombres dynamiques. Le vecteur de
reflexion est calcule en espace vue. Ludo valide le rendu Karavan le
14 novembre. Ce portage conserve l'eclairage diffus de Godot et ne pretend
pas reproduire tout l'ancien pilote NeL.

Les materiaux du maillage partage ne sont pas modifies ; les overrides sont
retires a la suppression du modele. La cubemap est reutilisee entre instances.
F6 ne change que son intensite, pour comparer au meme eclairage. Les futures
instances placees par le chargeur du camp recoivent aussi ce traitement.
Aucun placement de tente n'est ajoute.

La diffuse Karavan est importee sans perte et sans correction de frange
alpha : les pixels de poids nul sont tout de meme des pixels opaques dont
la couleur doit etre conservee. Le prepareur refuse les faces incompletes,
les matrices non portees et les cubemaps a six faces differentes, dont
l'orientation devra etre confrontee a une reference avant integration.

Cinq tests Python verifient ces garde-fous, les pixels, la provenance,
l'idempotence et la separation des lots camp/village.
`outils/tests/verifier_reflets_camp_silan.gd` controle les six
images envoyees a la cubemap, les dimensions, les pixels et l'alpha de la
diffuse importee, les instances privees, le changement de profil, F6 et la
navigation. Le serveur graphique dummy ne permet pas de relire la cubemap :
les pixels controles sont ceux transmis a sa creation, pas un rendu GPU.
La verification du PCK controle aussi la presence du shader et de sa cubemap.

Le lot village est prepare par `outils/preparer_reflets_village_silan.py
--convertir`. Les huit materiaux `g_grille_metal`, `g_boule_metal`,
`g_metal_grille2_feux`, `g_boule_metal2`, `g_tiboule_metal`, `g_metal_bombone`,
`g_plaque_metal` et `g_boule_metal4` utilisent chacun les six faces identiques
de `construction.bnp/g_envmap.dds`, en 32 x 32 pixels. Le manifeste
`donnees/silan/reflets_village.json` fixe leur provenance et l'empreinte du
glTF. Le modele, ses UV et la correspondance des lightmaps restent intacts.
Ludo rappelle que Ryzom n'a pas de metal. Les noms techniques contenant
`metal` sont conserves pour identifier les assets ; ils ne decrivent pas
la matiere dans l'univers du jeu. La cubemap est un effet de reflet du
materiau natif, pas une justification pour appliquer un rendu metallique.
`g_tuyau` et `g_gaine_tuyau` n'ont pas de texture au slot 1 : aucun reflet
n'est ajoute sur ces deux materiaux.

Le meme chargeur applique des overrides sur les huit surfaces, apres la
correction d'opacite du village. Il conserve le culling du materiau Godot
deja valide, y compris les faces doubles. F6 compare les reflets dans la
carte complete et `scenes/silan_village.tscn` ; F7 reste independant et F8
bascule sept diffuses personnalisees de ces surfaces, la huitieme conservant
sa texture native. Les deux profils sont importes sans perte, sans
correction de frange alpha, avec mipmaps. Le shader reste opaque.

`outils/tests/verifier_reflets_village_silan.gd` controle les huit
combinaisons F6/F7/F8, les quinze diffuses et leurs masques alpha exacts,
les dimensions de la cubemap partagee, les trois variantes de murs opaques,
la conservation des maillages, les controles de la vue village et le
nettoyage. La carte complete et le PCK verifient aussi ces huit reflets.
Leur rendu visuel reste a valider par Ludo. La vue ciblee
`scenes/silan_reflets_village.tscn` cadre les triangles de chaque surface
concernee, sans changer les poses ni les materiaux du village : touches
1 a 8 ou fleches pour choisir, clic + souris pour tourner, molette pour
zoomer, R pour recadrer et F6/F7/F8 pour comparer les profils. Les limites
sont calculees avec les indices de la surface, car les sommets sont partages
avec le reste du village.
Le demarrage sans affichage retrouve les huit surfaces sans erreur ; le
controle existant des reflets passe toujours ses huit combinaisons.
Les ZIP ne sont pas reconstruits
par la seule commande `--verifier-paquet`.

Pour refaire ce lot : preparation des reflets village, premier `--import`,
`python3 outils/optimiser_textures_silan.py --reflets`, puis second `--import`.

Commandes pour refaire la preparation :

```bash
cd /home/ludo/jeu/ryzom/ryzom-godot
python3 outils/preparer_camp_silan.py --convertir
python3 outils/preparer_reflets_camp_silan.py --convertir
flatpak run org.godotengine.Godot --headless --path "$PWD" --import
python3 outils/optimiser_textures_silan.py --camp
flatpak run org.godotengine.Godot --headless --path "$PWD" --import
```

Cette preparation produit `donnees/silan/catalogue_camp.json` et les glTF
manquants, sans reconstruire le terrain ni modifier `monde.json`.
Elle n'ajoute aucun objet a un emplacement arbitraire.

Le chargeur `scripts/objets_camp_silan.gd` est branche dans le monde et
accepte `donnees/silan/placements_camp.json` lorsqu'il existe. Il cree les
instances et leurs collisions, conserve la provenance des placements et
rejette doublons et coordonnees invalides. Sans fichier de placements,
le monde continue de fonctionner comme avant.

Des que les primitives de placement du camp sont disponibles, par exemple
`urban_newbieland.primitive` (nom pouvant varier selon la version du serveur) :

```bash
# Remplacer le chemin entre guillemets par le vrai fichier recupere.
python3 outils/importer_placements_silan.py "/chemin/urban_newbieland.primitive"
```

### Recherche des placements — 14 novembre

Aucune primitive de placement n'a ete trouvee dans les dossiers examines
`/home/ludo/jeu/ryzom`, `/home/ludo/jeu/ryzom/ryzom-decors` et `ryzom/` du projet.
L'indexation des 249 archives `.bnp` du client trouve 43 primitives de sons
et d'effets, dont `newbieland_audio.primitive`, mais pas celle du camp.

Le [depot public de reference Ryzom Core](https://github.com/ryzom/ryzomcore_leveldesign)
contient `primitives/newbieland` sur la branche `core4`. Il reste a verifier
si ses placements couvrent le camp actuel : la presence de ce dossier ne
prouve pas que les donnees du serveur commercial sont toutes publiees.
La documentation officielle du World Editor mentionne
`urban_newbieland.primitive` dans ce dossier.

Recuperation ciblee a lancer depuis le terminal de Ludo (le reseau de
l'environnement Codex ne permet pas ce telechargement) :

```bash
cd /home/ludo/jeu/ryzom/ryzom-godot
git clone --depth 1 --filter=blob:none --sparse --branch core4 https://github.com/ryzom/ryzomcore_leveldesign.git collaboration/ryzomcore_leveldesign
git -C collaboration/ryzomcore_leveldesign sparse-checkout set primitives/newbieland
python3 outils/analyser_primitives_silan.py
```

L'analyse conserve les poses et la provenance XML, signale les sheets non
resolues et classe les coordonnees par rapport au rectangle de la carte.
Cette verification geometrique ne remplace pas le controle sur le relief
ni la comparaison du camp avec le client. Le rapport est ecrit dans
`collaboration/recherche-placements/rapport.json` ; il ne cree ni ne modifie
`donnees/silan/placements_camp.json`. Deux tests synthetiques verifient cette
analyse, la distinction entre poses dans/hors carte et le signalement des
XML invalides.

Les fichiers publics ont depuis ete recuperes et examines, au commit
`6d84700b91113a7d2147e2c738f41de19b052ad7` : huit primitives, aucun
placement des tentes preparees. Le catalogue a ete etendu avec
`object_watch_tower.creature` (modele `ge_mission_tourgarde.shape`) et
`object_karavan_device_neutrl_sel.creature` (effet `ge_mission_ringate_teleport.ps`).
Ce dernier reste exclu de l'import statique.

La tour est convertie et ajoutee au monde via `placements_camp.json`,
sans modifier les groupes `.ig`. Coordonnees NeL source :
`(10302.816406, -11711.168945, 0)`, angle `-7.677267` radians, echelle 1.
L'option `--altitudes si-zero` la pose sur le relief natif : position Godot
mesuree `(25.8252, 8.309631, -44.12402)`. Ce choix de hauteur est conserve
dans le JSON. La primitive source est copiee a l'identique dans
`donnees/silan/sources_reference/`, avec URL du commit, licence et SHA-256.

Reconstruction du lot de placements actuellement active :

```bash
python3 outils/preparer_camp_silan.py --convertir
python3 outils/importer_placements_silan.py donnees/silan/sources_reference/botobjects_newbieland.primitive --altitudes si-zero --reference https://github.com/ryzom/ryzomcore_leveldesign/blob/6d84700b91113a7d2147e2c738f41de19b052ad7/primitives/newbieland/botobjects_newbieland.primitive
```

Le catalogue contient desormais 27 fiches, 10 modeles statiques convertis
sur 11 references, et 40 textures diffuses distinctes. La vue d'inspection
inclut la tour. `verifier_placements_reference_silan.gd` passe sur la carte
complete : une tour chargee, position/rotation, hauteur, provenance et collision
physique verifiees ; les 6 032 instances `.ig` et 91 surfaces eclairees du
village sont conservees. Le placement provient d'une reference publique
partielle ; sa comparaison visuelle avec le camp actuel reste a faire.
Les tentes restent dans la vue d'inspection, sans positions inventees.

L'importateur ne conserve que les objets statiques resolus dans le catalogue.
Les PNJ animes inconnus et effets de particules sont listes comme exclus,
pas remplaces par des objets factices. Il prend les positions NeL et angles
en radians du XML ; une option explicite `--altitudes si-zero` permet de
poser sur le relief les points dont l'altitude source vaut zero. Par defaut,
l'altitude source est conservee. Un fichier sans objet resolu ne remplace
pas les placements existants.

Verification courte : sept tests Python passes avec
`python3 -m unittest discover -s outils/tests -v`, puis test Godot
`outils/tests/verifier_camp_silan.gd` passe (axes, rotation, echelle, pose
sur sol, provenance et collisions ; deux avertissements attendus pour
des donnees invalides injectees par le test). Les neuf modeles disponibles
sont maintenant convertis et testes ; la validation visuelle reste a faire par Ludo.

Le lot Vibe des lightmaps est termine ; ses resultats sont conserves dans
`collaboration/vibe-lightmaps/`. Codex garde l'integration, les scenes,
les shaders et les importateurs. Le seul prompt Vibe courant se trouve
dans [promptvibe/PROMPT.md](promptvibe/PROMPT.md) ; les anciens prompts sont supprimes.

Derniere revue du lot Vibe : les trois PNG viennent maintenant de
`jungle_lightmaps.bnp`, mesurent 512 x 512 et conservent exactement les
pixels RGBA de la source TGA. Les facteurs ont retrouve leurs noms NeL,
et le choix UV non verifie est laisse a null.

La derniere livraison Vibe est maintenant validee : 91 materiaux couverts,
273 associations verifiees contre les metadonnees du glTF courant, facteurs
et LightMapsMulx2 conserves, trois PNG standard aux pixels exacts. L'empreinte
du glTF correspond a celle du mapping ; les chemins des PNG existent.
Les UV non confirmes sont laisses a null. Aucun nouveau retour correctif a
Vibe n'est necessaire pour cette extraction et ce mapping.

La revue est dans `collaboration/revue-codex-lightmaps/REVUE.md` et les
constats dans `verification.json`. Les UV et le principe de combinaison ont
ensuite ete confirmes dans le contrat CMaterial de NeL ; l'integration du
village est maintenant branchee, avec validation visuelle par Ludo a faire.
Les facteurs ne sont pas ajustes arbitrairement pour compenser un shader.
Verification reproductible : `python3 outils/verifier_lightmaps_vibe.py`.


## Textures HD et creatives du decor

Le dossier actif `~/.local/share/Ryzom/0/user` indique le profil PadUI
`creatif`, version `202611130925`. L'index des paquets est lu dans
`/home/ludo/jeu/ryzom/xiom-dev/site-domaine/padui/textures/textures.json`.
Il permet d'identifier les noms proposes en HD/creatif ; les images utilisees
viennent des fichiers actifs du client local. Aucun paquet tar.xz complet
n'est decompresse et aucun fichier du client n'est modifie.

`outils/preparer_textures_personnalisees_silan.py --convertir` prepare 181
remplacements dans `modeles/silan/textures_personnalisees/`, en conservant
leur resolution et leurs pixels RGBA. Le manifeste
`donnees/silan/textures_personnalisees.json` contient les correspondances,
dimensions, fichiers source, empreintes et paquets candidats. Les PNG natifs
restent inchanges. Les textures sans correspondance, celles repertoriees
uniquement pour un evenement et le portail Matis ambigu restent d'origine.

Deux DDS nommes `ma_portail_matis2.dds` et `MA_portail_matis2.dds` ont des
contenus et dimensions differents dans le dossier utilisateur. Le prepareur
ne choisit pas arbitrairement entre eux ; l'ambiguite est dans le manifeste.
Au total, 28 textures natives du dossier courant restent sans remplacement.

`scripts/textures_personnalisees_silan.gd` applique le profil dans la carte
jouable/aerienne aux materiaux standards, aux diffuses des shaders de lightmap
et aux MultiMesh de vegetation. Il prend aussi les objets du camp charges
apres le decor. F8 restaure les textures d'origine ou reactive le profil ;
les originaux sont egalement restaures a la sortie de scene. Les lightmaps,
UV, geometries, collisions et transparences des materiaux sont conserves.
F7 continue de comparer l'eclairage independamment du profil de textures.

Ces 181 remplacements concernent le decor. Le detail du sol dispose
desormais d'un profil separe, decrit ci-dessous. La validation visuelle
des profils reste a faire par Ludo.

Reconstruction du profil :

```bash
python3 outils/preparer_textures_personnalisees_silan.py --convertir
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot --import
python3 outils/optimiser_textures_silan.py --personnalisees
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot --import
```

Verification courte : `outils/tests/verifier_textures_personnalisees_silan.gd`
controle le village, 90 materiaux LightMap personnalises et 209 standards,
la vegetation MultiMesh, les bascules et la restauration des materiaux partages.
Trois tests Python couvrent la preservation des pixels/alpha, l'idempotence,
le mode d'inventaire, l'exclusion des evenements et les noms ambigus.
Le test de la carte complete verifie aussi F8 avec la tour et le relief.

La liste de ressources des presets d'export est regeneree avec les PNG du
profil. Les noms accentues sont ecrits directement en UTF-8 dans le fichier
de configuration : les echappements JSON `\\u00e9` rendaient le chemin de
`g_sol-ecurie` invalide dans le preset. Les tests de paquet controlent les
textures personnalisees et les objets du camp charges depuis les JSON.
Les ZIP deja distribues ne sont pas reconstruits par cette integration.

### Sol detaille, textures natives et PadUI

Le nouveau sol conserve les textures HD, en utilisant des materiaux
StandardMaterial3D comme l'ancien sol. Le shader de lecture des tables a
ete retire apres le retour de Ludo : F9 montre un ancien sol sans les defauts
signales sur le nouveau. L'ancien correctif de filtrage et de palette ne
constituait pas une resolution visuellement validee. Une execution logicielle
OSMesa des calculs GLSL n'a pas reproduit les carres noirs ; leur cause precise
dans le rendu Godot n'est donc pas declaree identifiee.

`outils/preparer_sol_detail_silan.py --convertir` conserve les 126 diffuses
natives de 128/256 pixels et les 98 remplacements PadUI disponibles. Les
28 autres diffuses gardent leurs pixels d'origine. Les images sont dans
`modeles/silan/sol_detail/tuiles_origine/` et `tuiles_personnalisees/` ; les
sources, leurs empreintes et les correspondances figurent dans
`donnees/silan/sol_detail.json` (version 4). Les anciens atlas partages du
shader et les palettes ne sont plus utilises ni generes.

Les tables RGBA8 dans `modeles/silan/sol_detail/indices/` indiquent la diffuse,
le quart de tuile 256, sa rotation et les dimensions du patch. Elles sont lues
sur le CPU, jamais par un shader. Le prepareur verifie les UV du terrain
existant avant de produire ces tables ; les empreintes du glTF et du buffer
empechent d'utiliser des donnees devenues obsoletes apres une reconversion.

`scripts/sol_detail_silan.gd` charge le detail a proximite du point observe.
Il copie les triangles des zones concernees dans des visuels par patch,
sans modifier les positions, les UV ni le maillage partage. Les collisions
restent celles du relief original. Le visuel de zone est masque pendant
l'affichage des patches pour eviter toute superposition ; les patches
eloignes utilisent le materiau simplifie du profil choisi sur F8.

Chaque patch HD recoit une texture complete, assemblee sur le CPU a partir
des diffuses, quarts, rotations et transitions natifs : 128 pixels par tuile,
contre 8 pour le sol natif simplifie et 4 pour le profil personnalise lointain.
L'assemblage ne laisse aucune case noire entre les patches. La transformation
`uv1_scale` / `uv1_offset` cadre les UV d'origine sur cette texture complete,
suivant le [calcul du materiau standard de Godot](https://github.com/godotengine/godot/blob/master/scene/resources/material.cpp).
Les mipmaps sont appliques a la texture du patch entier. L'image est
envoyee sans compression a l'execution : le compresseur S3TC disponible
dans l'editeur manque dans les modeles d'export officiels. L'eclairage et
les ombres restent ceux du materiau d'origine.

Le budget est de 24 patches HD dans un rayon maximal de 80 metres, avec
une fabrication par image pour etaler le chargement. A l'emplacement de la
capture (17, 2, 68), ces images RGB avec mipmaps occupent 162 Mio, au lieu
des 27 Mio compresses mesures auparavant dans l'editeur. La selection
respecte aussi un plafond de 256 Mio estimes en RGBA8 avec mipmaps sur le
GPU ; elle peut retenir moins de 24 patches s'ils sont tous tres grands.
Les patches sont liberes en s'eloignant, hors images sources et geometrie. Le rendu
simplifie reste utilise au loin. F8 change le profil natif/HD-creatif du
sol et du decor. Les zones lointaines et les patches encore en attente de
detail changent immediatement de profil ; les textures proches sont ensuite
reconstruites progressivement. F9 compare les resolutions en conservant le
profil F8 et les transitions natives, pour eviter de confondre une difference
de style avec un probleme de detail.

Les 236 atlas de `sol_detail/lointain_personnalise/` utilisent les memes
sources personnalisees et masques que les patches HD. Leur largeur est
divisee par deux par rapport aux atlas natifs, sans changer les UV normalises.
La composition remplit aussi les parties inutilisees des cases des petits
patches pour que les mipmaps ne prennent pas du noir dans ces marges.
Ces images sont compressees en VRAM avec mipmaps : 90,84 Mio supplementaires
pour toute la carte, en plus des atlas natifs deja charges. Le detail proche
conserve ses sources a pleine resolution. Les materiaux de zone sont des
copies privees ; les overrides d'origine sont restaures a la sortie de scene.

Apres disparition des carres noirs, Ludo a confirme que les zones marron
subsistaient aussi avec F9. L'ancien convertisseur omettait les deux couches
de transition. Le prepareur extrait maintenant les 36 masques utilises,
depuis le canal **alpha** des DDS de `jungle_tiles.bnp` (leur RGB est blanc).
Les tables `transitions_1/` et `transitions_2/` conservent les diffuses et les
rotations independantes de leur masque, y compris l'orientation supplementaire
de la banque. La composition suit les passes de
[CPatch::getTileUvInfo](https://github.com/ryzom/ryzomcore/blob/core4/nel/src/3d/patch.cpp)
et l'orientation alpha de [CTile](https://github.com/ryzom/ryzomcore/blob/core4/nel/include/nel/3d/tile_bank.h).
Le sens CCW a aussi ete confronte aux raccords des tuiles voisines du camp.
Les masques sont agrandis de 64 a 128 pixels par interpolation bilineaire,
puis les deux couches sont appliquees dans leur ordre sur le CPU. Les caches
de tuiles et superpositions sont limites a 256 et 128 images respectivement.
Le rendu reste opaque et en materiaux standards, avec l'eclairage dynamique.

Les 236 atlas simplifiés sont reconstruits avec la meme composition avant
reduction a 8 pixels par tuile. Le prepareur de textures conserve le rangement
UV et ne modifie pas la geometrie. La correction geometrique des raccords
est une etape distincte, decrite ci-dessous. Les plages de terre/vase voulues
par la carte restent presentes : le correctif restaure leurs contours, il
ne remplace pas ces chemins par une pelouse uniforme.

Les tables et les diffuses sources doivent etre importees sans perte ni
mipmaps, sans correction de bord alpha et sans compression 3D automatique.
Les textures completes fabriquees par le jeu et les atlas lointains sont
compresses et munis de mipmaps. Les lumels restent a porter. Les transitions manquantes expliquent les
contours carres partages avec F9 ; la cause GPU des anciens carres noirs
du shader retire n'est pas declaree etablie.

Reconstruction :

```bash
python3 outils/preparer_sol_detail_silan.py --convertir
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot --import
python3 outils/optimiser_textures_silan.py --sol
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot --import
```

Huit tests Python du sol couvrent les quarts contre l'ancien lecteur, les conflits
de sources, le refus d'UV modifies, la preservation des pixels et dimensions,
l'idempotence, l'inventaire sans ecriture, les deux couches alpha et les
rotations de quarts 256 et les UV des sommets ajoutes aux raccords. Avec
les quatre tests du maillage conforme, les cinq tests des reflets et
les trois tests des obstacles PACS et les quatre tests du Yubo, la suite compte 44 tests.
`outils/tests/verifier_sol_detail_silan.gd` controle les 24 patches proches
de la capture : pixels des tuiles et quarts, couleurs apres upload,
egalite des triangles et UV, materiaux standards,
eclairage, budget memoire, bascules F8/F9 et liberation apres deplacement.
Le controle couvre aussi les palettes lointaines, leur budget de 92 Mio,
les patches en attente et la restauration des materiaux en sortie de scene.
Il verifie aussi que 120 actualisations a l'arret conservent les memes
textures sans lancer de nouvelle composition.

Controle complementaire du 15 novembre :
`outils/tests/verifier_sol_sous_decor_silan.gd` sonde le terrain sous les
cinq surfaces de caisses, les deux barrieres et les trois variantes de murs
`g_maisonbase2` du village place dans la carte. Le centre et quatre points
interieurs de chaque emprise donnent 50 emplacements, controles dans les
deux profils. Les moyennes des tuiles HD sont comparees aux atlas importes,
composes par Python : ecart maximal de 6/255 en natif et 18/255 en HD-creatif,
sous la tolerance de 8 % utilisee pour ce controle de reduction/compression.
Ce sont des moyennes de couleur, pas une comparaison des details visibles.
F9 retrouve le meme fond. Un parcours de 400 m par pas de 8 m, avec une seule
fabrication par appel, puis le retour au camp verifient la couverture visible,
le budget GPU estime et la liberation des patches. Resultat : aucun echec.
Le controle du sol HD existant passe egalement. Ludo a ensuite lance la carte
jouable et valide visuellement les textures du sol sous le decor et le passage
au lointain, avec comparaison F8/F9, le 15 novembre 2026. Cette validation
ne couvre pas la fluidite des executables exportes ni tous les murs du village.

```bash
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot --script res://outils/tests/verifier_sol_sous_decor_silan.gd
```

Le 14 novembre, le journal de la demo Linux montrait 4 704 repetitions de
`_image_compress_bc_func is null` : l'ancien code recommencait un patch
apres chaque echec de compression. Ce probleme explique la lenteur
persistante constatee dans l'executable, alors que les controles utilisant
l'editeur passaient. Les images sont maintenant chargees sans cet appel.
`scripts/verification_export_silan.gd`, active seulement avec
`-- --verifier-demarrage-export`, controle la vraie scene de jeu apres
fabrication des patches puis pendant 120 images stables. L'exporteur
l'execute avec le binaire Linux natif ; les modeles officiels ignorent
`--script` et refusent `--path`, d'ou ce parametre utilisateur specifique.
Ce controle ne mesure pas le rendu GPU ; la fluidite reelle reste a valider.
Une reference independante des tables peut etre produite directement a
partir des DDS client et PadUI, puis confrontee aux images assemblees par
Godot : patches 28, 41 et 47 de `74_cm`, dans les deux profils. Un ecart
maximal de 3/255 est admis pour l'interpolation et l'arrondi des couleurs.

```bash
python3 outils/tests/preparer_oracle_sol_silan.py
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot --script res://outils/tests/verifier_sol_detail_silan.gd -- /tmp/silan-oracle-sol
```

Le test de carte complete conserve la tour et ses collisions physiques.
Le PCK est exporte et verifie hors du projet, y compris la fabrication des
textures de patches, des 36 masques et des 126 sources natives/personnalisees.
Les ZIP des executables ne sont pas reconstruits par cette verification.
Ludo a confirme la disparition des carres noirs, puis valide le sol detaille
dans le camp et le passage au lointain apres comparaison F8/F9.

Controle geometrique reproductible, en lecture seule :

```bash
python3 outils/auditer_raccords_sol_silan.py --x 17 --z 68 --rayon 200
```

Le rapport distingue les anciennes grilles natives non raccordees dans
le rayon demande et la verification du glTF actuel sur la carte entiere.
Le premier controle limite aux liaisons un vers un mesurait au maximum
2,06 cm ; il ne couvrait pas les ouvertures des jonctions un vers deux/quatre.

### Fermeture geometrique des raccords

Les captures de Ludo a 11:59 et 12:07 montrent des fentes qui restent avec
F9. Le premier import echantillonnait chaque patch sur sa propre grille de
8 x 8 cellules, sans exploiter ses voisins natifs. Un grand bord de 8 segments
ne rejoignait donc pas les 16 ou 32 segments des petits patches adjacents.
L'ecart atteignait 14,17 cm pres du camp et 43,45 cm sur la carte complete.

`outils/silan/nel.py` lit maintenant les liaisons `CPatchConnect` et les
equivalences de sommets `CBorderVertex` du
[format CZone de NeL](https://github.com/ryzom/ryzomcore/blob/core4/nel/src/3d/zone.cpp).
Le decodage de `74_cm` a aussi ete confronte au lecteur independant Pynel.
`outils/silan/raccords_terrain.py` utilise ces identifiants, sans soudure par
proximite arbitraire. Il ajoute les points manquants sur les grands bords et
retriangule les cellules concernees autour de leur centre Bezier natif.
Les copies des sommets communs recoivent une position identique ; les normales
des pentes continues sont moyennees. Les cassures franches gardent leurs normales.

Les 3 226 grands bords sont raccordes. Le fichier comporte 52 928 sommets
supplementaires et 1 851 792 triangles. Le deplacement maximal d'un sommet
existant de bord est de 2,88 cm. Toutes les positions interieures existantes,
les UV et les couleurs existants sont conserves. Les archives client restent
intactes. Les champs `extras.raccords_silan` du glTF decrivent les subdivisions
et les mesures ; la version actuelle de ce traitement est 2.

L'importeur applique automatiquement ce traitement apres export du relief.
Sur un ancien terrain encore non raccorde, il peut etre lance seul :

```bash
python3 outils/corriger_raccords_terrain_silan.py --convertir
python3 outils/preparer_sol_detail_silan.py --convertir
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot --import
```

Une seconde conversion du meme maillage est sans effet. Le prepareur de
textures doit etre relance apres correction car les empreintes du terrain
ont change ; il verifie aussi les UV des nouveaux bords. La preparation
conserve les pixels des textures natives et HD deja produits.

Dans `terrain.gltf.import`, les LOD automatiques sont desactives et
`meshes/force_disable_compression` vaut `true`. Des simplifications ou des
quantifications independantes par zone pourraient rouvrir les raccords.
Un futur LOD du relief devra conserver ses bords communs ; ses performances
GPU restent a mesurer. Les collisions sont construites sur le meme maillage
corrige que les rendus detaille et simplifie.

Validation du glTF : 414 128 segments compares, ecart nul apres raccordement.
`outils/tests/verifier_raccords_terrain_silan.gd` retrouve exactement les
5 192 positions de `74_cm` apres import Godot et lance 480 rayons sur les
deux cotes des anciens trous des patches 25 et 39. Ces controles passent,
comme les tests du sol HD, de F8/F9 et du budget memoire. Ludo confirme
ensuite que les raccords du maillage sont bons.

## Lightmaps du village integrees

L'eclairage dynamique est desormais actif par defaut dans la carte et la
vue d'inspection ; les lightmaps sont desactivees. Ludo prefere ce rendu
le 14 novembre, avec les ombres projetees sur les batiments et les caisses.
F7 permet toujours la comparaison avec les lightmaps. Les shaders LightMap
actuels sont sans eclairage dynamique : ils ne recoivent donc pas ces ombres.
Ludo a ensuite valide les murs des trois batiments dans l'inspection ciblee
du 15 novembre 2026, apres le correctif d'opacite decrit ci-dessous.

Le contrat LightMap est decrit dans le
[CMaterial officiel de NeL](https://github.com/ryzom/ryzomcore/blob/core4/nel/include/nel/3d/material.h) :
la texture diffuse utilise UV0, toutes les lightmaps utilisent UV1 ; la
couleur de la texture est modulee par la somme des couches. L'eclairage
materiel et les couleurs de sommets ne doivent pas etre rajoutes.
Dans Godot, UV1 NeL / TEXCOORD_1 glTF correspond a la variable shader UV2.

`outils/preparer_lightmaps_village.py` valide le mapping contre l'empreinte
du glTF et chaque PNG contre le TGA standard. Il copie les trois PNG dans
`modeles/silan/lightmaps/` et genere `donnees/silan/eclairage_village.json`.
La preparation refuse les donnees incompletes ou obsoletes avant d'ecrire
les fichiers de production ; une execution identique ne reecrit pas les fichiers.

`scripts/eclairage_village_silan.gd` prepare les ShaderMaterial, actives
sur F7, sur les instances du village dans la carte et la scene d'inspection. Les
maillages partages ne sont pas modifies. Les 91 materiaux LightMap
recoivent les trois couches et les facteurs serialises ; les 14 autres
materiaux gardent un materiau standard sans lightmap. Les shaders sont sans eclairage
dynamique supplementaire.

Les captures a 07:52 signalaient des morceaux manquants au changement F7.
Le premier correctif a conserve les faces du modele importe mais aussi son
alpha scissor generalise ; les captures a 08:06 montrent que des murs manquent
alors dans les deux modes. Ce premier correctif ne resolvait donc pas le fond.

Diagnostic precis : `g_maisonbase2` et ses deux variantes ne portent pas le
flag de decoupe NeL, mais etaient importes en MASK par le convertisseur
historique. Environ 74 % des pixels de leur texture native et HD ont un
alpha inferieur a 0,5. Recopier le MASK fautif faisait disparaitre les murs
dans les deux modes d'eclairage. Les trois surfaces doivent etre opaques.

Le prepareur genere maintenant `visibilite_materiaux` pour les 105 materiaux.
Le chargeur cree des bases StandardMaterial3D privees aux instances avant
de brancher les lightmaps : 102 opaques, une vraie decoupe et deux sols
en transparence alpha standard, d'apres les flags et le shader NeL. Les
materiaux du glTF partage, la geometrie et les textures ne sont pas reecrits.
Le culling du modele importe est conserve pour ne pas retirer des pans de
toiture ; seule sa classification alpha incorrecte est remplacee.

F7 alterne entre les bases corrigees et les shaders eclaires. Ceux-ci
reprennent le culling, le mode de decoupe, le seuil et le facteur alpha de
la base corrigee. F8 affecte aussi ces bases, meme lorsqu'elles sont masquees
par les shaders, pour que F7 ne change pas le profil de texture.
Le profil HD enregistre aussi les shaders inactifs au demarrage pour
conserver les memes textures lors de la premiere activation de F7.
Le fragment multiplie l'alpha de texture par le facteur alpha source avant
le test ; il n'execute aucun discard sur les trois surfaces de murs.

Les regressions verifient explicitement l'opacite de `g_maisonbase2`,
`g_maisonbase2#67` et `g_maisonbase2#85` dans les quatre combinaisons F7/F8,
ainsi que la vraie decoupe du feuillage et les deux sols transparents.
Les murs sont valides visuellement par Ludo le 15 novembre 2026. La scene
`scenes/silan_murs.tscn` cadre chacune des trois surfaces de murs sur les
batiments existants : 1/2/3 ou fleches pour choisir, clic + souris pour tourner,
molette pour zoomer et R pour recadrer. Elle conserve le village entier,
l'eclairage dynamique initial et les textures HD ; F7/F8 restent disponibles
et leur etat est affiche. Seule la camera est recadree, sans modifier les
materiaux, les poses ou les maillages. Son demarrage sans affichage et le
controle existant des lightmaps passent sans erreur.

```bash
flatpak run org.godotengine.Godot --path /home/ludo/jeu/ryzom/ryzom-godot /home/ludo/jeu/ryzom/ryzom-godot/scenes/silan_murs.tscn
```

Les PNG de lightmap sont lus comme donnees d'intensite ; la texture diffuse
reste declaree comme couleur sRGB. L'apparence finale, la colorimetrie et
la compilation GPU doivent etre verifiees sur l'ecran de Ludo. Les facteurs
des groupes de lumiere restent fixes : leur animation et le cycle jour/nuit
NeL ne sont pas encore portes. Le modele etudie n'utilise pas LightMapsMulx2 ;
un autre modele qui l'utiliserait est refuse par ce prepareur.

Apres une reconversion du modele, refaire la preparation :

```bash
cd /home/ludo/jeu/ryzom/ryzom-godot
python3 outils/preparer_lightmaps_village.py
```

Pour importer les nouveaux fichiers et verifier le resultat :

```bash
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot --import
flatpak run org.godotengine.Godot --path /home/ludo/jeu/ryzom/ryzom-godot
```

Test court, sans carte complete :

```bash
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot -s res://outils/tests/verifier_lightmaps_silan.gd
```

Resultat sans fenetre : 91 surfaces branchees, 14 materiaux preserves,
trois textures distinctes, facteurs verifies, maillages inchanges et
restauration/reactivation F7 reussie, y compris dans la scene d'inspection.
Les uniformes des trois variantes de shader sont reconnus par Godot. Quatre
tests Python valident la preparation et ses refus ; la suite complete compte
25 tests Python actuellement. Aucun rendu GPU n'est declare valide
sur la seule base des essais sans fenetre.

## Lancer la carte jouable

```bash
flatpak run org.godotengine.Godot --path /home/ludo/jeu/ryzom/ryzom-godot res://scenes/silan_jeu.tscn
```

ZQSD / fleches pour se deplacer ; Verr. Maj pour basculer marche/petit trot ;
Maj pour courir lorsque la marche est desactivee ; Espace pour sauter.
Clic droit + souris pour regarder ; molette pour la camera ; I pour le sac.
F appelle le dragon ; F pres de lui pour monter ; Espace pour decoller et
atterrir pres du sol ; F pour descendre une fois pose.
Dans l'eau : Espace pour remonter, C / Ctrl pour plonger.
F2 alterne personnage et camera aerienne ; R recentre cette derniere sur le camp.
F6 compare les reflets du village et du zorai d'essai, actifs par defaut.
F7 compare l'eclairage dynamique par defaut aux lightmaps integrees.
F8 compare les textures d'origine et HD/creatives du decor et du sol.
F9 alterne le rendu detaille et le rendu simplifie precedent du sol.
En camera aerienne, ZQSD / fleches deplacent le point observe ; la molette
permet de prendre assez de recul pour voir l'ensemble de la carte.

La scene `silan_monde.tscn` est la vue aerienne seule (F2 y cadre toute la carte).
L'ancienne inspection d'un seul modele reste dans `silan_village.tscn`.

## Collisions natives de la vegetation

`outils/preparer_collisions_vegetation_silan.py --convertir` lit les fichiers
XML `.pacs_prim` de `jungle_pacs_prim.bnp` et `lacustre_pacs_prim.bnp` pour
les seuls vegetaux effectivement places. Les noms des instances sont
normalises en minuscules, comme dans le chargeur visuel. Le lot couvre
6 022 instances, 24 modeles et 28 primitives distinctes ; aucun modele de
ce lot ne manque de source. Il inclut arbres, bambous, grosses racines et
pieds des autres vegetaux qui portent un obstacle natif.

Le prepareur conserve longueurs, hauteur, position locale NeL, orientation,
masques et provenance SHA-256 dans `donnees/silan/collisions_vegetation.json`.
`TYPE=1` utilise `LENGTH[0]` comme rayon ; `TYPE=0` utilise les deux longueurs
comme dimensions horizontales. Seuls les obstacles sans trigger dont le
masque d'occlusion contient le bit 1 sont portes. Un `COLLISION_MASK=0`
n'elimine pas un obstacle statique. Les autres types, versions et poses
inclinees/echelles non uniformes sont refuses plutot qu'approximes.

Selon le contrat [UMovePrimitive](https://github.com/ryzom/ryzomcore/blob/core4/nel/include/nel/pacs/u_move_primitive.h),
ces volumes ne bloquent que leurs cotes. `scripts/collisions_vegetation_silan.gd`
cree donc des parois ouvertes, sans toit/plancher et sans collision de
feuillage. Chaque cercle est approche par 64 segments : erreur radiale
maximale de 0,121 % avant l'echelle de l'instance. Les grosses racines
utilisent leurs boites natives orientees, egalement ouvertes.

Les 28 formes sont partagees entre les 6 022 corps statiques ; 6 085 formes
sont ainsi instanciees, car certains modeles ont deux primitives. Les poses
sont celles deja utilisees par les MultiMesh, sans reconvertir les glTF.
Les obstacles utilisent les couches Godot 1 et 4 ; le relief est interroge
sur la couche 3 et ne rencontre donc aucun tronc. Ils restent actifs
independamment du LOD visuel, qui n'est pas modifie par ce lot.

Trois tests Python couvrent le XML, les dimensions, les masques, la casse
des noms, la lecture seule, les empreintes et l'idempotence.
`outils/tests/verifier_collisions_vegetation_silan.gd` controle la pose sous
rotation/echelle, le rayon, la hauteur, les boites orientees, les deux cotes
des parois, leur ouverture verticale, le partage/nettoyage des formes et
le blocage d'une capsule de personnage avec un passage libre a cote.
Le test de la carte controle aussi 12 obstacles proches du camp et les
6 022 corps sans perturber F6/F7/F8/F9 ; le PCK teste la presence du manifeste
et la creation d'un obstacle natif. Ludo valide les collisions en jeu le
14 novembre. Les ZIP ne sont pas reconstruits par cette verification.

## Ce qui vient reellement de Ryzom

| Element | Etat |
| --- | --- |
| Relief | 236 zones `.zonel`, 13 855 patches Bezier lus depuis `newbieland_zones.bnp` |
| Etendue exportee | Environ 3,2 x 2,08 km, zones peripheriques comprises |
| Sol | Textures natives de `jungle.smallbank` / `jungle_tiles.bnp`, printemps, atlas a resolution reduite |
| Vegetation, ruines, village | 125 groupes `.ig` lus ; 6 032 instances statiques affichees aux positions, rotations et echelles natives |
| Modeles statiques | 34 modeles convertis, textures natives extraites ; seul le premier LOD est actif, pas de superposition des niveaux NeL |
| Eau | Deux CWaterShape : polygones et altitudes natifs, volumes de nage, rendu adapte dans Godot |
| Cascades | Deux modeles statiques convertis ; effets de particules encore absents |
| Village | Toutes les textures diffuses retrouvees, y compris `g_sol-ecurie` dont le nom reel contient un accent |

Le relief est echantillonne a 8 subdivisions par patch. Les lumels, le bruit
geometrique NeL et les corrections de raccords entre patches restent a porter.
Les atlas utilisent les trois couches diffuses avec leurs rotations et masques,
ainsi que les couleurs RGB565 du terrain.
Ils ne reproduisent pas encore tout le rendu du client original.

Le decor vegetal utilise des MultiMesh par modele et secteur de 256 m,
avec une distance d'affichage limitee. Les entrees `.ig` vides et les effets
`.ps` ne sont pas comptes parmi les 6 032 objets visibles. Deux flares du
village restent dans le rapport des formats non convertis.
Les collisions du relief et des batiments sont actives ; les arbres n'ont
pas encore leurs collisions de tronc.

## Systemes jouables, encore issus du prototype

- Personnage anime, marche, course, saut et camera.
- Inventaire utilisable et equipement des trois outils de depart.
- Nage dans les deux plans d'eau importes.
- Appel de la monture, monte et vol sur le dragon de la maquette.
- Prospection, extraction, apaisement et soin branches sur les systemes existants.

L'avatar, le dragon, les objets du sac, les ressources et les regles ne sont
pas encore ceux de Ryzom. Aucune ancienne partie sauvegardee n'est chargee
ou modifiee par cette scene. La progression Silan n'est pas encore sauvegardee.

## Confirmation sur les placements — 16 novembre 2026

Selon la réponse d'Ulukyn transmise par Ludo, tout le contenu de Silan a
été libéré et les positions des bâtiments ne sont normalement pas envoyées
par le serveur : elles se trouvent dans les groupes d'instances, désignés
« .igs » dans cet échange. L'importeur `outils/importer_silan.py` lit déjà
les fichiers `.ig` de `newbieland_ig.bnp` avec `parse_CInstanceGroup` et
conserve `_GlobalPos` et `_InstancesInfos` dans `donnees/silan/monde.json`.

Pour les bâtiments encore absents, la prochaine recherche doit donc porter
sur la couverture de ces groupes, leurs références et leurs transformations,
ainsi que sur les modèles non convertis ou exclus. L'examen des seules
primitives XML ne suffit pas à conclure que les positions sont privées ou
fournies par le serveur. La correspondance avec une version précise du
contenu actuel reste à vérifier ; aucun commit n'a été indiqué dans ce retour.

## Travail restant

1. Valider le rendu sur l'ecran de Ludo et mesurer les performances ; affiner
   les raccords, les transitions du sol, les reflets, l'herbe et les effets.
2. Importer les personnages modulaires, squelettes et animations Ryzom.
3. Importer les creatures Ryzom, leurs animations, populations et comportements.
4. Reproduire le forage, les objets et les caracteristiques de Silan.
5. Ajouter les PNJ, dialogues, marchands et missions exacts ; adapter le combat,
   l'experience, l'inventaire, la carte et la sauvegarde au monde de Silan.

Les archives du client contiennent les assets et les definitions client, mais
les comportements et missions serveur n'ont pas encore ete localises.
Pynel et Forgery sont deja installes dans RyzTart ; les definitions de
missions et comportements restent a retrouver dans les sources liberees.
Les positions statiques des batiments sont a rechercher dans les groupes
d'instances, selon la confirmation ci-dessus. Les missions ne sont pas
remplacees par celles, inventees, du village de l'ancienne maquette.

## Sources et reconstruction

Client lu uniquement dans `~/.local/share/Ryzom/ryzom_live/data/` : aucun
fichier du jeu installe n'a ete modifie. Origine locale Godot :
NeL `(10276.9912109375, -11755.29296875, 0)` ; axes `(x,y,z)` -> `(x,z,-y)`.
Les poses et le rapport de conversion sont dans `donnees/silan/monde.json`.
Les shapes intermediaires sont dans `donnees/silan/shapes/`, ignores par Godot.

```bash
# Python 3 + numpy + Pillow ; utilise aussi ~/jeu/ryzom/ryzom-decors/ et son importeur NeL.
python3 outils/importer_silan.py
# Seulement les modeles statiques, sans recalculer le terrain :
python3 outils/importer_silan.py --modeles-seulement
# Import natif Godot, puis optimisation des reglages des textures generees :
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot --import
python3 outils/optimiser_textures_silan.py
flatpak run org.godotengine.Godot --headless --path /home/ludo/jeu/ryzom/ryzom-godot --import
```

Lecteurs confrontes aux serialiseurs officiels de Ryzom Core :
[zone.cpp](https://github.com/ryzom/ryzomcore/blob/core4/nel/src/3d/zone.cpp),
[patch.cpp](https://github.com/ryzom/ryzomcore/blob/core4/nel/src/3d/patch.cpp),
[tile_bank.cpp](https://github.com/ryzom/ryzomcore/blob/core4/nel/src/3d/tile_bank.cpp),
[water_shape.h](https://github.com/ryzom/ryzomcore/blob/core4/nel/include/nel/3d/water_shape.h).

## Validation

Essai d'integration Godot 4.7.2 sans fenetre, `_essai_carte_silan.gd` :
236 zones et 6 032 instances, 111 points de collision a travers la carte,
personnage au sol, trois outils dans le sac, course, appel/atterrissage du
dragon, decollage et nage dans le lac natif. Dernier resultat : zero echec.
La capture graphique reste impossible dans l'environnement restreint de Codex ;
les textures, materiaux et geometries doivent encore etre controles visuellement.

Assets : Winch Gate Properties, Ryzom ; credits et licence des assets d'origine
conserves. Pas de musique importee. Aucun commit, envoi ou publication effectue.


## Bodoc et Capryni natifs — 17 novembre 2026

Les imports provisoires qui utilisaient des variantes d'Arma ont ete
remplaces. Le Bodoc utilise chbfa1.creature (ID 98089), tr_mo_bul.shape et
TR_MO_bul.skel ; le Capryni utilise chcfa1.creature (ID 102441),
tr_mo_capryni.shape et TR_MO_Capryni.skel. Les deux ont 37 os ; le maillage
importe contient respectivement 1 008 et 786 sommets. Les textures viennent
de leurs propres variantes de fiche, sans substitution HD.

Les clips du Bodoc sont ceux du jeu natif Pachyderme ; ceux du Capryni
sont Coureur_idle, Coureur_trot et Coureur_gallop. Les vitesses mesurees
sont 0,721274 / 2,736221 m/s pour le Bodoc et 2,630200 / 8,601398 m/s pour
le Capryni. Il s'agit des vitesses des clips, pas d'une IA serveur reproduite.
L'echantillonnage a 240 Hz respecte le controle du skin a 2 mm, sans
relacher cette tolerance. Le controle du maillage reimporte par Godot
mesure au maximum 0,0449 mm pour le Bodoc et 0,0674 mm pour le Capryni.

Le village cree trois Yubos, un Arma, un Bodoc et un Capryni dans le meme
groupe. F10 retire et recree les six au village. Les ajouts sont charges
separement pour qu'une scene supplementaire invalide ne bloque pas les
Yubos. Le controleur valide la structure des vitesses avant de l'utiliser.
Les scenes mobiles ne dupliquent ni collision ni lecteur d'animations :
le controleur cree la collision et utilise le lecteur du modele importe.

Les wrappers outils/importer_creature_bodoc.py et
outils/importer_creature_capryni.py utilisent maintenant l'importeur commun
outils/importer_creature_silan.py. Passer --fps 240 --convertir pour
reproduire ces conversions. Les ressources Yubo et Arma validees sont
conservees. Consignes et commandes de controle : collaboration/PROMPT.md.
L'affichage graphique reste a confirmer en jeu ; les tests sans affichage
ne constituent pas une validation visuelle.

## Gingo, Ragus, Mektoub, Izam natifs — 18 novembre 2026

Quatre especes ajoutees au groupe du village, avec la meme chaine que le
Bodoc et le Capryni du 17 novembre. Le Gingo utilise ccafa1.creature
(ID 2723625), tr_mo_chorani.shape et les clips natifs TR_MO_Chien_idle /
TR_MO_Chien_marche / TR_MO_Chien_course ; le Ragus ccefa1.creature
(ID 2724137), tr_mo_regus.shape, memes clips Chien ; le Mektoub
chhfa3.creature (ID 8962857), tr_mo_mektoub.shape et
TR_MO_mektoub_selle_idle / _marche / _course ; l'Izam cbbda1.creature
(ID 2699305), tr_mo_lightbird.shape et TR_MO_Yber_idle / TR_MO_Yber_Avance
(marche et course identiques dans son jeu natif
lightbird_default__.animation_set, conserve tel quel). Maillages importes :
782, 777, 848 et 369 sommets ; squelettes de 51, 51, 83 et 50 os ; echelles
de fiche 0,6 / 0,6 / 1,0 / 0,7. Textures natives, sans substitution :
ju_mo_chorani.png, ju_mo_regus.png + tr_mo_regus.png, ju_mo_mektoub.png,
fy_mo_lightbird.png.

Vitesses mesurees (piste pos des clips, echantillonnage 240 Hz) : Gingo
0,929032 / 4,270001 m/s, Ragus 0,929032 / 4,270001 m/s, Mektoub
3,111916 / 10,153125 m/s, Izam 2,276923 / 2,276923 m/s (marche = course,
clip natif unique). Ecarts max du skin exporte : 1,4298 / 1,4182 / 0,0046 /
0,0008 mm, sous la tolerance de 2 mm. Le village cree maintenant dix animaux
(trois Yubos, Arma, Bodoc, Capryni, Gingo, Ragus, Mektoub, Izam) ; F10 retire
et recree le groupe entier.

Wrappers outils/importer_creature_{gingo,ragus,mektoub,izam}.py ; passer
--fps 240 --convertir pour reproduire ces conversions. Les reglages
d'import Godot (.import) sont poses par Ludo apres l'etape 6. A valider
visuellement par Ludo dans la demo normale.

## Faune : places naturelles — 18 novembre 2026

Le placement du groupe F10 ne cherchait plus que sur une grille de 18 x 14 m
 devant le depart, avec vue imposee depuis le depart : sur 63 places, 23
 etaient dans un batiment, 24 cachees par un batiment et 16 trop proches d'un
 autre animal, donc aucune place libre pour l'Izam, et le Gingo restait cache
 depuis le depart (rayon de vue visant un point a 0,8 m au lieu du centre du
 modele, a 0,45 m). Decision : les animaux vont autour du village, dans le
 camp et en foret — 20 cercles de 12 a 88 m, 20 directions chacun, espacement
 minimal de 6 m entre animaux (les Yubos restent groupes), et la vue depuis le
 depart n'est plus exigee. Le verificateur de faune teste desormais la
 distance au village (<= 90 m) et l'espacement (>= 5,9 m) a la place de la
 visibilite depuis le depart.

Seuils du skin a l'import Godot : Gingo et Ragus (51 os) ont un ecart deja
 present a la conversion (1,4298 et 1,4182 mm), invisible a l'oeil ; le
 controle prend un seuil par animal (0,0015 m pour eux, 0,0001 m pour les
 autres). A valider visuellement par Ludo dans la demo normale.

## Yelk, Javing, Rendor natifs — 18 novembre 2026

Troisieme lot de faune, meme chaine que les lots 1 et 2. L'importeur de
creatures accepte maintenant le shader NeL 4 (Specular) en plus du shader 0 :
le materiau est exporte en diffuse opaque provisoire (alphaMode OPAQUE, extra
nel_rendu « diffuse opaque provisoire » pose par appliquer_surface_nel) ;
l'alpha NeL module en realite l'intensite du reflet, ce reflet et la texture
du slot 1 ne sont pas ports. Le Yelk utilise chlfa3.creature (ID 8973353),
tr_mo_vampignon.shape et les clips Pachyderme idle/marche/course ; le Javing
ccjja1.creature (ID 2815529), tr_mo_c01.shape et TR_MO_Yber_idle /
TR_MO_Yber_Avance (marche et course identiques dans son jeu natif, conserve
tel quel) ; le Rendor chpdc1.creature (ID 2710057), tr_mo_h04.shape et
Coureur_idle / Coureur_trot / Coureur_gallop. Maillages : 1 151, 795 et 834
sommets ; 37, 50 et 37 os ; echelles 1,1 / 0,8 / 0,8. Textures natives :
tr_mo_vampignon.png, ju_mo_c01.png, fy_mo_h04.png.

Vitesses mesurees (240 Hz) : Yelk 0,991752 / 3,762304 m/s, Javing 2,602198 /
2,602198 m/s (marche = course, clip natif unique), Rendor 2,630200 /
8,601398 m/s. Ecarts max du skin exportes : 0,0009 / 0,0014 / 0,0002 mm.
Le village cree maintenant treize animaux ; F10 retire et recree le groupe.

Wrappers outils/importer_creature_{yelk,javing,rendor}.py ; --fps 240
--convertir pour reproduire. A valider visuellement par Ludo dans la demo
normale.

## Essai 5 : eau et rendu sous l'eau — 18 novembre 2026

Cinquième essai du banc d'essai (Winch Gate), touche U, rendu Compatibility.
Niveaux : 0 = éteint (rien de l'essai en mémoire), 1 = comme Ryzom, 2 =
amélioré. Fichiers : scripts/eau_essai_silan.gd, shaders/eau_ryzom_silan.gdshader,
shaders/eau_amelioree_silan.gdshader, shaders/sous_eau_silan.gdshader,
_capture_eau.gd, outils/preparer_eau_silan.py, modeles/silan/eau/ (9 PNG),
donnees/silan/eau.json.

Lu dans le code public de NeL (ryzomcore, branche main/atys-live) :
water_shape.cpp contient les programmes de sommets en ligne — reflet
R = 2(N.V)N - V par sommet, uv d'envmap centrée et mise à l'échelle
(MAD o[TEX2], R0, c[8], c[8], soit uv = R.xz * echelle + 0.5), deux cartes de
vagues bumpMap0/bumpMap1 dont les offsets défilent (constantes c[9] à c[12],
uniforms bumpMap0Scale/Offset, bumpMap1Scale/Offset, scaleReflectedRay) ;
water_model.cpp (setupMaterialNVertexShader) : matériau CMaterial::Water en
blend srcalpha/invsrcalpha, bump stage 0/1, envmap stage 2 — _EnvMap[0]
(jour/nuit, CTextureBlend) au-dessus de l'eau, _EnvMap[1] (« dessous ») quand
isAbove = obsPos.z > zHeight est faux, carte alpha stage 3 ; les vagues
viennent des CWaterHeightMap (water_height_map.cpp), atténuées avec la
distance (getAttenuatedHeight : height * facteur * (1 - dist/maxDist)).

Reproduit au niveau 1 : reflet d'envmap jour/nuit mélangées, uv centrée mise à
l'échelle, distordue par les deux lectures de la carte de vagues défilant en
sens opposés, déplacement vertical par la carte de déplacement, envmap
« dessous » sous l'eau, alpha 0,85. Niveau 2 : normales depuis les deux
cartes de vagues, Fresnel, reflet du soleil (Blinn), transparence selon
l'angle et la distance. Sous l'eau (intersect_point couche 2, Area3D Eau) :
passe plein écran de teinte avec la distance, ondulation au niveau 2 ; la
passe n'existe que quand la caméra est dans le volume.

Textures : 9 .dds extraits des .bnp du client (tryker_maps.bnp,
jungle_maps.bnp — et non jungle_shapes.bnp comme indiqué dans la fiche) :
envmap jour/nuit/sous l'eau du lac (512x512), WaterBump (512), WaterDisplace
(256), envmap jour/nuit/sous l'eau de la mare (256), JU_mares_bump (512).

Incertain / non porté : la simulation de vagues par propagation
(CWaterHeightMap) est remplacée par le défilement de la carte de déplacement ;
le reflet du soleil de NeL passe par son propre shader pilote, repris ici en
Blinn ; la carte alpha (stage 3) n'est pas lue. À valider visuellement par
Ludo (essai.sh --compat eau).
