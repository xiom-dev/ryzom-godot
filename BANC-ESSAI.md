# Banc d'essai — Silan (pour Winch Gate)

Chaque essai est un petit `.pck` à poser dans le dossier `essais/` à côté de
l'exécutable, puis relancer la démo : le titre de la fenêtre indique l'essai
chargé (un essai fait pour une autre base est ignoré). Rendu Compatibility
(OpenGL 3.3). Aucun système tout-fait de Godot n'est utilisé : shaders et
passes écrits à la main, portables vers NeL. Éteint = rien de l'essai chargé
en mémoire. Le coût se compte en textures lues et en passes par pixel, pas en
images par seconde.

| # | Essai | Touche | Niveaux | Fichiers | Coût (textures lues / passes par pixel) | Date |
|---|---|---|---|---|---|---|
| 1 | Relief des tuiles de roche | F12 | éteint / activé | `scripts/sol_detail_silan.gd`, `_capture_relief.gd` | voir `_captures/relief_mesures.json` | 17/11/2026 |
| 2 | Brouillard dynamique | F1 | éteint / bas (3 pas) / haut (6 pas) | `scripts/brouillard_silan.gd`, `shaders/brouillard_silan.gdshader`, `_capture_brouillard.gd` | 1 passe plein écran ; textures : profondeur + 1 bruit (256 px, mipmaps) ; pas : 3 ou 6 | 17/11/2026 |
| 3 | Éclairage par pixel | L | sommet (Ryzom) / pixel | `scripts/eclairage_pixel_silan.gd` | voir `_captures/` | 17/11/2026 |
| 4 | Ombres | O | Ryzom / proches / étendues | `scripts/ombres_silan.gd` | voir `_captures/` | 17/11/2026 |
| 5 | Eau et rendu sous l'eau | U | éteint / comme Ryzom / amélioré | `scripts/eau_essai_silan.gd`, `shaders/eau_ryzom_silan.gdshader`, `shaders/eau_amelioree_silan.gdshader`, `shaders/sous_eau_silan.gdshader`, `_capture_eau.gd`, `modeles/silan/eau/` (9 textures natives), `donnees/silan/eau.json` | n1 surface : 4 textures, 1 passe ; n2 surface : 5 textures, 1 passe ; sous l'eau : +1 passe (profondeur + reflet « dessous »), 5-6 textures | 18/11/2026 |

## Poser un essai

1. Télécharger le dernier `essai-<base>-…-<nom>.pck` (la base est dans
   `base.txt` à côté de l'exécutable).
2. Le copier dans `essais/` à côté de l'exécutable.
3. Relancer la démo : la console affiche `ESSAI CHARGE : <nom>` et le titre
   de la fenêtre porte le nom de l'essai. Sans `.pck` : `ESSAI : aucun`.
