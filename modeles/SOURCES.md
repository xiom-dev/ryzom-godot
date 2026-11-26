# Origine des modèles

Les modèles du décor (arbres, buissons, rochers, hutte, moulin) sont
fabriqués par `blender/fabrique.py` : créations originales, sans source
extérieure.

## Dragon de glace (monture actuelle)

| Fichier | Origine | Auteur | Licence |
|---|---|---|---|
| `dragon_glace.gltf`, `.bin`, `dragon_glace/` | « icy dragon », Sketchfab (2020) | chengzijieczj | Creative Commons Attribution 4.0 (CC BY) |

Crédit à afficher : *icy dragon* by **chengzijieczj**, licensed under
Creative Commons Attribution 4.0 —
https://sketchfab.com/3d-models/icy-dragon-2db9268227b943e6a41e88390f2875a6

- **Attribution** : l'auteur doit être cité. Usage commercial permis.
- Modifications faites par `blender/dragon_glace.py` : objets d'aide
  retirés, corps et cornes allégés (131 000 → 43 000 triangles), mise à
  l'échelle, orientation, et les 3 animations du jeu (« idle », « vol »,
  « plane ») tirées de son unique animation d'origine, recalées sous la
  selle. Fichier d'origine : `blender/icy_source/icy_dragon.glb`.
- Retouche locale de la membrane à l'attache gauche pour dégager la jambe
  du cavalier (`outils/corriger_attache_aile_dragon.py`), réappliquée après
  chaque préparation Blender. L'attache droite sert de référence.
- Au sol, `scripts/dragon_sol.gd` ajoute une marche sur les pattes arrière
  et un repli des ailes au squelette. Ces poses de démonstration sont
  calculées dans Godot ; la source ne contient pas de cycle de marche.

## Dragon noir (ancienne monture, gardée en réserve, hors dépôt)

**Absent du dépôt git** (voir `.gitignore`) : sa licence NonCommercial est
incompatible avec la CC BY-SA sous laquelle la démo est publiée. Il ne reste
que sur le disque de l'auteur ; `blender/dragon.py` le prépare si l'on a
ses fichiers d'origine.

| Fichier | Origine | Auteur | Licence |
|---|---|---|---|
| `dragon.glb` | « Black Dragon with Idle Animation », Sketchfab | 3DHaupt | Creative Commons Attribution-NonCommercial (CC BY-NC) |
| `textures/dragon/` | textures du même modèle, réduites en 2048 × 2048 | 3DHaupt | idem |

Crédit à afficher : *Black Dragon with Idle Animation* by **3DHaupt**,
licensed under Creative Commons Attribution-NonCommercial.

- **Attribution** : l'auteur doit être cité (ce fichier, et un écran de
  crédits si la démo est un jour montrée).
- **NonCommercial** : pas de vente ni d'usage commercial. Si le jeu devait
  être vendu un jour, ce dragon devra être remplacé.

Modifications faites par `blender/dragon.py` : sol et lampe retirés, mise à
l'échelle 1/10, orientation, un seul matériau, et une animation « vol »
ajoutée (fabriquée à partir de son squelette). L'animation « idle » est
celle d'origine. Fichiers d'origine : `blender/dragon_source/`.

## Personnage du joueur

Pièces de **Quaternius** (https://quaternius.com), licence **CC0** (domaine
public : aucune obligation, citées par politesse). Versions gratuites
« Standard », copiées dans `blender/perso_source/` :

- tenue de rôdeur (`Male_Ranger`) : *Modular Character Outfits - Fantasy*,
  https://quaternius.itch.io/modular-character-outfits-fantasy
- tête, yeux, sourcils (`Superhero_Male`) et cheveux longs (`Hair_Long`) :
  *Universal Base Characters*, https://quaternius.itch.io/universal-base-characters
- animations (`animations_ual.glb`) : *Universal Animation Library*,
  https://quaternius.itch.io/universal-animation-library

Assemblage par `blender/personnage.py` → `personnage.gltf` + `personnage/`.

## Faune, flore et armes (créations originales)

Fabriquées par script Blender pour la démo, aucune source extérieure :

- `tarlin.glb` (herbivore à six pattes, 5 animations) : `blender/faune.py`
- `rodecroc.glb` (carnassier à quatre pattes, 6 animations) : `blender/rodecroc.py`
- `epee.glb`, `baton.glb` : `blender/armes.py`
- `pic.glb` (pic de foreur), `veine.glb` (veine qui sort de terre) : `blender/forage.py`
- `herbe_haute`, `fleur_lune`, `fleur_soleil`, `fougere`, `fleur_seve` : `blender/flore.py`
