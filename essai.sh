#!/bin/bash
# Essai d'une ou plusieurs etapes de la demo, sans fenetre :
#   1) blender/<nom>.py de chaque etape, s'il existe (fabrique les modeles) ;
#   2) un seul import Godot (nouveaux modeles, nouvelles classes) ;
#   3) res://_essai_<nom>.gd de chaque etape, s'il existe (5 min max) ;
#   4) res://_capture_<nom>.gd, s'il existe : images dans _captures/.
# Chaque etape a son journal, _<nom>.log ; a l'ecran : le nombre de lignes
# d'essai et d'erreurs seulement.
#
#   bash /home/ludo/jeu/ryzom/ryzom-godot/essai.sh forage
#   bash /home/ludo/jeu/ryzom/ryzom-godot/essai.sh rodecroc competences saisons
#   bash /home/ludo/jeu/ryzom/ryzom-godot/essai.sh --compat relief
# --compat : rendu Compatibility de Godot (OpenGL 3.3, le niveau du pilote
# OpenGL 3 de Ryzom) pour les essais du banc d'essai de Winch Gate.

RENDU=()
if [ "$1" = "--compat" ]; then
    RENDU=(--rendering-method gl_compatibility)
    shift
fi
# Pas d'apostrophe dans ${1:?...} : entre guillemets, bash la prend pour le
# debut d'une chaine et cherche sa fin jusqu'au bout du fichier.
if [ $# -eq 0 ]; then
    echo "Donne le nom de l'etape, par exemple : forage"
    exit 1
fi
# Le dossier du projet = celui de ce script (le depot peut etre ailleurs).
ici="$(cd "$(dirname "$0")" && pwd)"

# Un script d'essai qui plante en route ne quitte jamais : timeout l'arrete
# au bout du delai (code 124 ; 5 min, 10 pour les captures), mais seulement le lanceur "flatpak run" ; le
# Godot du bac a sable, lui, continuait a tourner (et a sauvegarder) des
# heures. On le cherche donc par son script et on l'arrete aussi.
arreter() {
    if [ "$1" = 124 ]; then
        echo "  ($2 arrete au bout du delai : erreur dans le script ?)"
    fi
    pkill -f -- "res://$2" 2>/dev/null
}

for nom in "$@"; do
    : > "$ici/_$nom.log"
    if [ -f "$ici/blender/$nom.py" ]; then
        echo "Blender : $nom.py ..."
        flatpak run --command=blender org.blender.Blender -b --factory-startup \
            --python "$ici/blender/$nom.py" >> "$ici/_$nom.log" 2>&1
    fi
done

echo "Import Godot ..."
flatpak run org.godotengine.Godot --headless --path "$ici" --import >> "$ici/_$1.log" 2>&1

for nom in "$@"; do
    journal="$ici/_$nom.log"
    if [ -f "$ici/_essai_$nom.gd" ]; then
        echo "Essai $nom ..."
        timeout 300 flatpak run org.godotengine.Godot --headless --path "$ici" "${RENDU[@]}" \
            -s "res://_essai_$nom.gd" >> "$journal" 2>&1
        arreter "$?" "_essai_$nom.gd"
    fi
    # Captures : un ecran virtuel (Xvfb) et le pilote X11 impose, sinon
    # Godot prendrait Wayland et s'ouvrirait sur le vrai ecran.
    if [ -f "$ici/_capture_$nom.gd" ]; then
        echo "Captures $nom ..."
        # 10 min : le rendu logiciel de l'ecran virtuel est lent sur toute la carte.
        timeout 600 xvfb-run -a -s "-screen 0 1280x720x24" flatpak run org.godotengine.Godot \
            --display-driver x11 --path "$ici" "${RENDU[@]}" -s "res://_capture_$nom.gd" >> "$journal" 2>&1
        arreter "$?" "_capture_$nom.gd"
    fi
    echo "  $nom : $(grep -c ESSAI "$journal") lignes d'essai, $(grep -cE 'ERROR|Error|Traceback' "$journal") erreurs."
done
