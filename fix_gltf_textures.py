#!/usr/bin/env python3
"""
Corrige les chemins des textures dans les .gltf pour Godot.

Pour chaque .gltf dans modeles/ :
1. Crée un dossier _textures/ à côté
2. Copie les textures depuis ryzom_arbres/textures/ vers ce dossier
3. Met à jour les uri dans le .gltf
"""

import json
import os
import shutil
from pathlib import Path

# Dossiers
MODELES_DIR = Path('/home/ludo/jeu/ryzom/ryzom-godot/modeles')
RYZOM_TEXTURES = Path('/home/ludo/jeu/ryzom/ryzom-decors/textures')

# Chemins à remplacer
OLD_PREFIX = '../../../ryzom_arbres/textures/'
NEW_PREFIX = './_textures/'

def fix_gltf(gltf_path):
    """Corrige un fichier .gltf."""
    with open(gltf_path, 'r') as f:
        gltf = json.load(f)
    
    # Trouver toutes les images avec l'ancien préfixe
    modified = False
    if 'images' in gltf:
        for img in gltf['images']:
            if 'uri' in img and OLD_PREFIX in img['uri']:
                old_uri = img['uri']
                # Extraire le nom de la texture
                tex_name = old_uri.replace(OLD_PREFIX, '')
                img['uri'] = NEW_PREFIX + tex_name
                modified = True
    
    if not modified:
        return 0  # Rien à faire
    
    # Créer le dossier _textures
    textures_dir = gltf_path.parent / (gltf_path.stem + '_textures')
    textures_dir.mkdir(exist_ok=True)
    
    # Copier les textures
    for img in gltf.get('images', []):
        if 'uri' in img and img['uri'].startswith(NEW_PREFIX):
            tex_name = img['uri'].replace(NEW_PREFIX, '')
            src = RYZOM_TEXTURES / tex_name
            dst = textures_dir / tex_name
            if src.exists():
                shutil.copy2(src, dst)
                print(f"  Copie: {tex_name} -> {textures_dir.name}/")
            else:
                print(f"  WARNING: Texture introuvable: {src}")
    
    # Sauvegarder le .gltf modifié
    with open(gltf_path, 'w') as f:
        json.dump(gltf, f, indent=2)
    
    return len(gltf.get('images', []))


def main():
    """Traite tous les .gltf dans modeles/."""
    gltf_files = list(MODELES_DIR.glob('*.gltf'))
    print(f"Trouvé {len(gltf_files)} fichiers .gltf à traiter\n")
    
    for gltf_path in gltf_files:
        print(f"Traitement de {gltf_path.name}...")
        count = fix_gltf(gltf_path)
        if count > 0:
            print(f"  -> {count} textures corrigées")
        else:
            print(f"  -> Aucune correction nécessaire")
    
    print("\nTerminé !")


if __name__ == '__main__':
    main()
