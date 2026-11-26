#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Script Blender pour importer un fichier .shape (via Patina ou plugin) et l'exporter en .glb.

Ce script est appele par convert_patina_to_godot.py et doit etre execute dans Blender.

Usage dans Blender:
    blender --background --python import_shape_to_glb.py -- /chemin/vers/fichier.shape /chemin/vers/sortie.glb 1.0

Arguments:
    sys.argv[5:] = [input_path, output_path, scale_factor]
"""

import sys
import os
import bpy
from pathlib import Path


def clear_scene():
    """Efface tous les objets de la scene."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_shape_file(filepath: str) -> bool:
    """
    Importe un fichier .shape dans Blender.
    
    Methode 1: Si Patina a un plugin Blender, l'utiliser
    Methode 2: Sinon, essayer d'importer via un script custom
    
    Retourne True si l'import a reussi.
    """
    filepath = str(Path(filepath))
    
    # Verifier si le fichier existe
    if not os.path.exists(filepath):
        print(f"[ERROR] Fichier introuvable: {filepath}")
        return False
    
    # Essayer d'importer avec l'addon Patina (si installe)
    try:
        # Patina Blender addon: import via son operateur
        bpy.ops.patina.import_shape(filepath=filepath)
        print(f"[INFO] Fichier importe avec l'addon Patina: {filepath}")
        return True
    except AttributeError:
        pass  # Addon Patina non installe
    
    # Methode alternative: utiliser l'API Patina en Python
    try:
        # Ajouter le workspace Patina au sys.path
        patina_workspace = Path("/home/ludo/jeu/ryzom/patina")
        if patina_workspace.exists():
            sys.path.insert(0, str(patina_workspace))
        
        # Essayer d'importer via Patina Python API
        from patina import ShapeImporter
        importer = ShapeImporter()
        importer.import_file(filepath)
        print(f"[INFO] Fichier importe avec Patina Python API: {filepath}")
        return True
    except ImportError as e:
        print(f"[WARNING] Patina Python API introuvable: {e}")
    except Exception as e:
        print(f"[ERROR] Erreur lors de l'import avec Patina API: {e}")
    
    # Methode fallback: copier les meshes depuis un export temporaire
    print(f"[WARNING] Impossible d'importer {filepath} automatiquement.")
    print("         Veuillez importer manuellement dans Blender et reessayer.")
    return False


def apply_scale(scale_factor: float) -> None:
    """Applique un facteur d'echelle a tous les objets de la scene."""
    if scale_factor == 1.0:
        return
    
    for obj in bpy.context.scene.objects:
        if obj.type == 'MESH':
            obj.scale = (scale_factor, scale_factor, scale_factor)
            # Appliquer le scale pour eviter les problemes
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    
    print(f"[INFO] Echelle appliquee: {scale_factor}")


def fix_rotation() -> None:
    """
    Corrige la rotation pour passer de Z-Up (Ryzom) a Y-Up (Godot).
    """
    for obj in bpy.context.scene.objects:
        if obj.type == 'MESH':
            # Rotation de -90 degres autour de X
            obj.rotation_euler = (obj.rotation_euler.x - 1.5708, 
                                  obj.rotation_euler.y, 
                                  obj.rotation_euler.z)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    
    print("[INFO] Rotation corrigee (Z-Up -> Y-Up)")


def export_to_glb(output_path: str, embed_textures: bool = True) -> bool:
    """Exporte la scene actuelle en .glb."""
    output_path = str(Path(output_path))
    
    # Creer le dossier de sortie si necessaire
    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    
    # Configurer l'export
    bpy.ops.export_scene.gltf(
        filepath=output_path,
        export_format='GLB',
        export_materials='EXPORT',
        export_textures=embed_textures,
        export_current_scene=True,
        export_apply=True,
        export_animations=True,
        export_frame_range=True,
        export_force_sampling=True,
        export_nla_strips=True,
        export_def_bones=True,
        export_optimize_animation_size=True
    )
    
    print(f"[INFO] Scene exportee vers: {output_path}")
    return True


def main():
    """Point d'entree du script."""
    # Verifier les arguments
    if len(sys.argv) < 7:
        print("[ERROR] Arguments manquants.")
        print("Usage: blender --background --python import_shape_to_glb.py -- input.shape output.glb scale")
        sys.exit(1)
    
    input_path = sys.argv[5]
    output_path = sys.argv[6]
    scale_factor = float(sys.argv[7]) if len(sys.argv) > 7 else 1.0
    
    print(f"[START] Conversion: {input_path} -> {output_path} (scale: {scale_factor})")
    
    # Effacer la scene
    clear_scene()
    
    # Importer le fichier .shape
    if not import_shape_file(input_path):
        print("[ERROR] Echec de l'import. Arrêt.")
        sys.exit(1)
    
    # Appliquer l'echelle
    apply_scale(scale_factor)
    
    # Corriger la rotation (Z-Up -> Y-Up)
    fix_rotation()
    
    # Exporter en .glb
    if not export_to_glb(output_path):
        print("[ERROR] Echec de l'export. Arrêt.")
        sys.exit(1)
    
    print("[SUCCESS] Conversion terminee!")


if __name__ == "__main__":
    main()
