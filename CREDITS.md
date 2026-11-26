# Licences et crédits

## Le code : GNU AGPL v3

Tous les scripts du projet sont sous **GNU Affero General Public License,
version 3** (texte complet dans [`LICENSE`](LICENSE)), la même licence que le
code de Ryzom :

- `scripts/*.gd` (GDScript) et `shaders/*.gdshader` ;
- `blender/*.py` (fabrication des modèles) et `outils/*.py` (sons) ;
- `essai.sh`.

## Les créations de la démo : CC BY-SA 4.0

Tout ce qui a été fabriqué pour la démo est sous **Creative Commons
Attribution – Partage dans les mêmes conditions 4.0**
(https://creativecommons.org/licenses/by-sa/4.0/deed.fr), auteur **Xiom** :

- les modèles fabriqués par les scripts Blender : décor (arbres, buissons,
  rochers, hutte, moulin), faune (tarlin, rôdecroc), flore, armes, outils
  et veines de forage ;
- les sons (`sons/`, calculés par `outils/sons.py`) ;
- `textures/ciel/nuages.png`, les matériaux (`materiaux/`) et les scènes
  (`scenes/`).

## Ce qui vient d'ailleurs (chaque élément garde sa licence)

| Élément | Auteur | Licence | Détails |
|---|---|---|---|
| Personnage : tenue, tête, cheveux, animations | [Quaternius](https://quaternius.com) | CC0 (domaine public) | [`modeles/SOURCES.md`](modeles/SOURCES.md) |
| Textures : herbe, sable, roche, écorce, bois… | [Poly Haven](https://polyhaven.com) | CC0 (domaine public) | [`textures/SOURCES.md`](textures/SOURCES.md) |
| Dragon de glace (la monture) | chengzijieczj | CC BY 4.0, **crédit obligatoire** | [`modeles/SOURCES.md`](modeles/SOURCES.md) |

Crédit du dragon, à reprendre dans tout écran de crédits : *icy dragon* by
**chengzijieczj**, licensed under Creative Commons Attribution 4.0 —
https://sketchfab.com/3d-models/icy-dragon-2db9268227b943e6a41e88390f2875a6

La démo est faite avec [Godot Engine](https://godotengine.org) (licence MIT).

## Ryzom

Ryzom est un jeu de Winch Gate. Le nom « Ryzom » figure dans le nom du
projet avec l'accord de Winch Gate (12 novembre 2026).

Cette version contient le terrain, les bâtiments, la végétation, les textures
et les lightmaps de Silan, issus des données graphiques de Ryzom.
Crédit : **Nevrax / Winch Gate Properties Ltd.**, sous **CC BY-SA 3.0** :
https://creativecommons.org/licenses/by-sa/3.0/deed.fr
Référence : https://ryzomcore.atlassian.net/wiki/spaces/RC/pages/884831/Developers+FAQ

Modifications : conversion des formats NeL vers glTF/PNG, reconstruction du
terrain, adaptation des axes, des matériaux et des lightmaps pour Godot.
Ces éléments convertis (`modeles/silan/`, données de carte dans `donnees/silan/`)
conservent leur licence CC BY-SA 3.0. La musique de Ryzom est absente.
La démonstration est un prototype communautaire de Xiom, distinct du client officiel.

La créature d'inspection `chdfa1` utilise également les assets Ryzom sous
CC BY-SA 3.0 : `tr_mo_dag.shape`, `TR_MO_Dag.skel`, `ju_mo_dag.dds` et les
animations natives idle/marche/course. Modifications : conversion du skin
et du squelette vers glTF, changement d'axes et échantillonnage des animations.
Leurs archives et empreintes SHA-256 sont conservées dans
`donnees/silan/creatures/chdfa1.json`. Les lecteurs Pynel installés avec
RyzTart sont utilisés directement, sans être copiés dans le projet.

Le complément d'animations conserve cette même licence :
`TR_MO_dag_idle1.anim`, `TR_MO_dag_idle2.anim`, `TR_MO_dag_idle_aboie.anim`,
`TR_MO_dag_impact.anim` et `TR_MO_dag_mort.anim`. Modifications :
échantillonnage à 120 Hz, changement d'axes et adaptation des pistes au
squelette Godot. Provenance et empreintes : `donnees/silan/animations_yubo.json`.

Le gabarit humanoïde d'inspection conserve également la licence Ryzom
CC BY-SA 3.0 : squelette `ZO_HOM_skel.skel`, pièces `TR_HOM_civil01_*`,
visage `ZO_HOM_VISAGE.shape`, cuir chevelu `ZO_HOM_cheveux_shave01.shape`, textures Panoply et animations `FY_HOM_idle`,
`fy_hom_marche` et `fy_hom_course`. Modifications : conversion vers glTF/PNG,
assemblage des pièces et échantillonnage des poses globales. Sources et
empreintes complètes : `donnees/silan/personnage_reference.json`.
Les reflets du gabarit utilisent `spec_luxe.dds`, `spec_base.dds` et
`spec_eye_tryker.dds` de `characters_maps_hr.bnp`, convertis en PNG RGB et
répétés sur les six faces selon leurs cubemaps natives. Variantes et
provenance : section `reflets` de la même fiche. Licence Ryzom conservée.

Le placement de la tour de garde vient du dépôt de référence **Ryzom Core
leveldesign**, Winch Gate Properties Ltd. / contributeurs Ryzom Core, réutilisé
sous CC BY-SA 3.0. La version source et la copie de la primitive sont conservées
dans `donnees/silan/sources_reference/ORIGINE.md`. La hauteur a été adaptée au
relief importé ; les coordonnées horizontales et l'angle source sont conservés.

Le profil de textures HD/créatives utilise la collection locale fournie par
**Xiom**, installée via PadUI. Les PNG sont des conversions des fichiers actifs
du client ; leurs chemins, empreintes et correspondances avec l'index des
paquets sont conservés dans `donnees/silan/textures_personnalisees.json`.
Le sol détaillé rassemble les diffuses natives et celles du profil actif
dans des textures complètes par patch ; leurs sources et empreintes sont conservées
dans `donnees/silan/sol_detail.json`.
Les 36 masques alpha des raccords du sol sont extraits de `jungle_tiles.bnp`
et appliqués dans leur orientation native aux deux couches de transition.
Leurs noms sources figurent également dans ce manifeste.
Le reflet de la tente Karavan utilise `spec_caravan.dds`, extrait de
`characters_maps_hr.bnp` et répété sur les six faces comme dans le matériau
natif. Sa provenance et son empreinte figurent dans `donnees/silan/reflets_camp.json`.
Les reflets de huit matériaux du village utilisent `g_envmap.dds`, extrait de
`construction.bnp` et répété sur les six faces selon les matériaux natifs.
Leur provenance figure dans `donnees/silan/reflets_village.json`.
Les obstacles de la végétation proviennent des fichiers `.pacs_prim` de
`jungle_pacs_prim.bnp` et `lacustre_pacs_prim.bnp`. Leurs dimensions, positions
locales et empreintes sont conservées dans `donnees/silan/collisions_vegetation.json`.
Les textures dérivées des données Ryzom conservent l'attribution à Nevrax /
Winch Gate et les conditions de leur licence d'origine.
