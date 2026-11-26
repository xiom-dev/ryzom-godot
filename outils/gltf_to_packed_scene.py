#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Script pour convertir un .gltf en PackedScene (.tres) pour Godot 4.

Usage:
    python3 gltf_to_packed_scene.py <input.gltf> <output.tres>

Exemple:
    python3 gltf_to_packed_scene.py modeles/ge_newbieland_starting_village.gltf res://scenes/ile_depart/ile_depart.tres
"""

import json
import sys
from pathlib import Path


def gltf_to_packed_scene(gltf_path, output_path):
    """
    Convertit un fichier .gltf en un fichier .tres (PackedScene) pour Godot 4.
    
    Note: Ce script génère une structure basique. Godot peut nécessiter des ajustements.
    """
    # Lire le .gltf
    with open(gltf_path, 'r') as f:
        gltf = json.load(f)
    
    # Créer la structure de base d'une PackedScene
    packed_scene = {
        "_format": 3,
        "_version": "4.2",
        "resource_type": "PackedScene",
        "resource": {
            "_format": 2,
            "_version": "1.0",
            "nodes": []
        }
    }
    
    # Ajouter les nœuds depuis le .gltf
    node_id = 1
    for node in gltf.get('nodes', []):
        node_data = {
            "_id": node_id,
            "_type": "Node3D"
        }
        
        # Ajouter la transformation si elle existe
        if 'translation' in node:
            node_data['position'] = node['translation']
        if 'rotation' in node:
            node_data['rotation'] = node['rotation']
        if 'scale' in node:
            node_data['scale'] = node['scale']
        if 'name' in node:
            node_data['name'] = node['name']
        
        packed_scene['resource']['nodes'].append(node_data)
        node_id += 1
    
    # Sauvegarder le .tres
    with open(output_path, 'w') as f:
        json.dump(packed_scene, f, indent=2)
    
    print(f"PackedScene générée: {output_path}")


def main():
    if len(sys.argv) < 3:
        print("Usage: python3 gltf_to_packed_scene.py <input.gltf> <output.tres>")
        sys.exit(1)
    
    gltf_path = Path(sys.argv[1])
    output_path = Path(sys.argv[2])
    
    if not gltf_path.exists():
        print(f"Erreur: {gltf_path} n'existe pas.")
        sys.exit(1)
    
    gltf_to_packed_scene(gltf_path, output_path)


if __name__ == '__main__':
    main()
