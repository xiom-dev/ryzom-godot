# ryzom-godot

> Branche `assets-ryzom` : la scene de depart est desormais la carte de Silan.
> Voir [SILAN.md](SILAN.md) pour les commandes, les donnees importees et ce qui reste a porter.
> La description ci-dessous concerne la maquette originale, toujours dans `scenes/monde.tscn`.

Démo jouable faite avec **Godot 4**, pour montrer qu'un moteur moderne et
libre peut faire tourner un jeu de la famille de Ryzom : une île avec son
lagon, la nage, le vol à dos de dragon, une faune qui vit et migre avec les
saisons, le combat, le forage, l'artisanat, les compétences, un village et
ses habitants, la météo, le jour et la nuit.

Tout le contenu est **de conception originale**, inspiré de l'esprit de
Ryzom (voir [`CREDITS.md`](CREDITS.md)). Le projet en est au stade de la
maquette.

## Lancer la démo

Il faut **Godot 4.7** (version standard, pas .NET). Avec le Flatpak :

```bash
flatpak run org.godotengine.Godot --path /chemin/vers/ryzom-godot
```

La première ouverture importe les modèles et les textures (quelques
minutes). On peut aussi ouvrir `project.godot` dans l'éditeur et lancer
avec F5.

Sur un portable à deux cartes graphiques, `--gpu-index 0` ou `1` choisit
la carte (la liste est dans `vulkaninfo --summary`).

## Commandes

Les touches de déplacement sont lues par leur **place sur le clavier** :
ZQSD sur un clavier AZERTY = WASD sur un clavier QWERTY. Les flèches
marchent aussi.

| Touche | Action |
|---|---|
| Z / S | avancer / reculer |
| Q / D | pas de côté (sur le dragon : tourner) |
| Maj | courir, nager ou voler plus vite |
| Espace | sauter ; dans l'eau, remonter ; sur le dragon, décoller (près du sol en vol : atterrir) |
| C ou Ctrl | plonger |
| clic droit maintenu + souris | tourner le personnage, regarder en haut ou en bas |
| clic gauche maintenu + souris | tourner la caméra seule |
| les deux clics maintenus | avancer, la souris dirige |
| molette | rapprocher / éloigner la caméra |
| F | siffler le dragon ; près de lui, monter ; posé, descendre |
| E | parler, dépecer, extraire, cueillir |
| Tab ou clic gauche | choisir une cible |
| 1 à 8 | barre d'actions (frappe, trait de sève, soin, prospecter, apaiser…) |
| I | sac |
| K | artisanat |
| P | compétences |
| G | atelier des gestes (composer ses actions) |
| M | carte |
| J | saison suivante |
| H | avancer d'une heure |
| Échap | fermer une fenêtre |

## Mesurer les performances

| Touche | Action |
|---|---|
| F3 | panneau : images par seconde, temps de la carte graphique et du processeur, appels de dessin, triangles, mémoire |
| F4 | niveau de graphismes : Bas, Moyen, Haut, Ultra |
| F5 | banc d'essai : le même survol de l'île à chaque niveau ; F5 à nouveau pour l'arrêter |
| F11 | plein écran ou fenêtre |

Les résultats du banc s'ajoutent à `banc_essai.txt` dans le dossier de
données du jeu (avec le Flatpak :
`~/.var/app/org.godotengine.Godot/data/godot/app_userdata/ryzom-godot/`).

Le chiffre qui compte pour comparer des moteurs est le **temps de la carte
graphique** par image. Sur un portable à deux cartes, les images par
seconde peuvent être bridées par la copie de chaque image vers l'écran,
sans rapport avec le rendu lui-même.

## Organisation

| Dossier | Contenu |
|---|---|
| `scenes/` | le monde (`monde.tscn`), le joueur, le dragon |
| `scripts/` | tout le code du jeu (un script par nœud ou par système) |
| `shaders/` | sol, eau, ciel, herbe, algues |
| `materiaux/`, `textures/` | matériaux et images (sources dans `textures/SOURCES.md`) |
| `modeles/` | modèles 3D (sources dans `modeles/SOURCES.md`) |
| `blender/` | scripts Blender qui fabriquent les modèles, et leurs fichiers d'origine |
| `outils/` | `sons.py`, qui calcule tous les sons (`sons/`) |

## Refaire les modèles et les sons

Les modèles sont fabriqués par les scripts de `blender/` (Blender 5.2, sans
fenêtre). Avec le Flatpak, le chemin du script doit être **absolu** :

```bash
flatpak run --command=blender org.blender.Blender -b --factory-startup --python /chemin/vers/ryzom-godot/blender/fabrique.py
```

Chaque script dit en tête ce qu'il fabrique. Les sons :

```bash
python3 /chemin/vers/ryzom-godot/outils/sons.py
```

## Essais sans fenêtre

`essai.sh` lance, pour une étape donnée, son script Blender s'il existe,
l'import Godot, puis les scripts d'essai `_essai_<étape>.gd` et de captures
`_capture_<étape>.gd` (sous un écran virtuel Xvfb, rien ne s'ouvre à
l'écran) :

```bash
bash /chemin/vers/ryzom-godot/essai.sh herbe
```

Les essais ne lisent ni n'écrivent la partie sauvegardée ni les réglages.

## Licences

Code sous **GNU AGPL v3**, créations de la démo sous **CC BY-SA 4.0**,
éléments extérieurs sous leur propre licence : détail dans
[`CREDITS.md`](CREDITS.md).
