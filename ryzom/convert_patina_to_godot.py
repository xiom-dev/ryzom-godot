#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Script d'automatisation pour convertir les assets Ryzom (.shape ou .bnpe) en .glb pour Godot.

Usage:
    python3 convert_patina_to_godot.py [--input DIR] [--output DIR] [--scale FACTOR] [--dry-run] [--bnpe-mode]

Exemples:
    # Conversion de tous les .shape dans le dossier par defaut
    python3 convert_patina_to_godot.py

    # Conversion depuis des archives .bnpe (mode automatique)
    python3 convert_patina_to_godot.py --bnpe-mode --input /home/ludo/.local/share/Ryzom/ryzom_live/data/

    # Conversion avec un facteur d'echelle de 0.01
    python3 convert_patina_to_godot.py --scale 0.01

    # Mode test (affiche les commandes sans les executer)
    python3 convert_patina_to_godot.py --dry-run

Dependances:
    - Patina doit etre accessible en ligne de commande (via son CLI ou API)
    - Blender (optionnel, si conversion via Blender est necessaire)
    - Pynel (optionnel, pour extraire les .shape depuis les .bnpe)
"""

import os
import sys
import argparse
import subprocess
import tempfile
from pathlib import Path

# Chemins par defaut
DEFAULT_INPUT_DIR = Path("/home/ludo/jeu/ryzom/ryzom-textures-hd")
DEFAULT_BNPE_DIR = Path("/home/ludo/.local/share/Ryzom/ryzom_live/data")
DEFAULT_OUTPUT_DIR = Path("/home/ludo/jeu/ryzom/ryzom-godot/ryzom/models")
DEFAULT_PATINA_WORKSPACE = Path("/home/ludo/jeu/ryzom/patina")

# Extensions a traiter
SHAPE_EXTENSIONS = [".shape"]
BNPE_EXTENSIONS = [".bnpe"]


def find_shape_files(input_dir: Path) -> list[Path]:
    """Trouve tous les fichiers .shape dans le dossier d'entree."""
    shape_files = []
    if not input_dir.exists():
        print(f"[WARNING] Dossier d'entree introuvable: {input_dir}")
        return shape_files
    
    for ext in SHAPE_EXTENSIONS:
        shape_files.extend(input_dir.rglob(f"*{ext}"))
    
    return sorted(shape_files)


def find_bnpe_files(input_dir: Path) -> list[Path]:
    """Trouve tous les fichiers .bnpe dans le dossier d'entree."""
    bnpe_files = []
    if not input_dir.exists():
        print(f"[WARNING] Dossier d'entree introuvable: {input_dir}")
        return bnpe_files
    
    for ext in BNPE_EXTENSIONS:
        bnpe_files.extend(input_dir.rglob(f"*{ext}"))
    
    return sorted(bnpe_files)


def extract_shapes_from_bnpe(bnpe_path: Path, output_dir: Path, dry_run: bool = False) -> list[Path]:
    """
    Extrait les fichiers .shape depuis une archive .bnpe.
    Utilise Patina ou Pynel pour l'extraction.
    Retourne la liste des .shape extraits.
    """
    extracted_files = []
    
    # Creer un dossier temporaire pour l'extraction
    with tempfile.TemporaryDirectory() as temp_dir:
        temp_path = Path(temp_dir)
        
        # Methode 1: Essayer avec Patina CLI (si disponible)
        try:
            result = subprocess.run(
                ["patina", "--extract", str(bnpe_path), str(temp_path)],
                capture_output=True,
                text=True,
                timeout=30
            )
            if result.returncode == 0:
                # Trouver les .shape extraits
                for shape_file in temp_path.rglob("*" + SHAPE_EXTENSIONS[0]):
                    dest = output_dir / shape_file.relative_to(temp_path)
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    if not dry_run:
                        shape_file.rename(dest)
                    extracted_files.append(dest)
                    print(f"[EXTRACT] {bnpe_path.name} -> {dest}")
                return extracted_files
        except (subprocess.TimeoutExpired, FileNotFoundError):
            pass
        
        # Methode 2: Essayer avec Pynel (Python API)
        try:
            # Ajouter le chemin de Pynel (installé avec Ryztart)
            pynel_path = Path("/home/ludo/.local/share/Ryztart/lib/python3.12/site-packages")
            if pynel_path.exists() and str(pynel_path) not in sys.path:
                sys.path.insert(0, str(pynel_path))
            
            from pynel.ryzom_bnp import BnpReader
            
            reader = BnpReader(str(bnpe_path))
            entries = reader.list()  # Retourne une liste de BnpEntry
            for entry in entries:
                if entry.name.endswith(SHAPE_EXTENSIONS[0]):
                    data = reader.read_file(entry.name)
                    shape_path = output_dir / entry.name
                    shape_path.parent.mkdir(parents=True, exist_ok=True)
                    if not dry_run:
                        with open(shape_path, "wb") as f:
                            f.write(data)
                    extracted_files.append(shape_path)
                    print(f"[EXTRACT] {bnpe_path.name} -> {shape_path}")
            return extracted_files
        except ImportError as e:
            print(f"[WARNING] Pynel introuvable: {e}. Impossible d'extraire {bnpe_path.name}")
        except Exception as e:
            print(f"[ERROR] Erreur lors de l'extraction de {bnpe_path.name}: {e}")
    
    return extracted_files


def get_relative_path(file_path: Path, input_dir: Path) -> Path:
    """Retourne le chemin relatif pour conserver la structure."""
    try:
        return file_path.relative_to(input_dir)
    except ValueError:
        return file_path.name


def convert_with_patina(shape_path: Path, output_path: Path, scale: float = 1.0, dry_run: bool = False) -> bool:
    """
    Convertit un fichier .shape en .glb via Patina.
    
    Note: Patina n'a pas de CLI officielle, donc cette fonction suppose que:
    1. Patina peut etre lance en mode headless/CLI
    2. Ou on utilise Blender avec un script de conversion
    
    Pour l'instant, on genere la commande pour Blender (plus fiable).
    """
    # Creer le dossier de sortie si necessaire
    output_path.parent.mkdir(parents=True, exist_ok=True)
    
    # Commande pour Blender (si Patina CLI n'est pas disponible)
    # Cette commande suppose que tu as un script Blender pour importer .shape
    blender_path = "/home/ludo/jeu/ryzom/ryzom-decors/outils/blender-4.5.15-linux-x64/blender"
    blender_cmd = [
        blender_path,
        "--background",
        "--python", str(Path(__file__).parent / "import_shape_to_glb.py"),
        "--",
        str(shape_path),
        str(output_path),
        str(scale)
    ]
    
    if dry_run:
        print(f"[DRY RUN] {shape_path} -> {output_path}")
        print(f"         Commande: {' '.join(blender_cmd)}")
        return True
    
    try:
        print(f"[CONVERT] {shape_path} -> {output_path}")
        result = subprocess.run(blender_cmd, check=True, capture_output=True, text=True)
        if result.stdout:
            print(f"[OUTPUT] {result.stdout}")
        return True
    except subprocess.CalledProcessError as e:
        print(f"[ERROR] Echec de conversion pour {shape_path}: {e.stderr}")
        return False
    except FileNotFoundError:
        print(f"[ERROR] Blender introuvable. Installez Blender ou configurez le chemin.")
        return False


def generate_godot_import_config(output_dir: Path) -> None:
    """Genere un fichier de configuration pour l'import dans Godot."""
    config_path = output_dir.parent / "godot_import_config.json"
    config = {
        "import_presets": {
            "ryzom_mesh": {
                "compress_mode": 0,
                "flags": 0,
                "import_animations": True,
                "keep_3d_vertices": False,
                "normal_mode": 1,  # Imported normals
                "position_3d_precision": 0,
                "scale_factor": 1.0,
                "transform": {
                    "basis": [
                        [1, 0, 0],
                        [0, 1, 0],
                        [0, 0, 1]
                    ],
                    "origin": [0, 0, 0]
                }
            }
        }
    }
    
    with open(config_path, "w") as f:
        import json
        json.dump(config, f, indent=2)
    
    print(f"[INFO] Configuration Godot generee: {config_path}")


def main():
    parser = argparse.ArgumentParser(
        description="Convertit les assets Ryzom (.shape) en .glb pour Godot"
    )
    parser.add_argument(
        "--input", "-i",
        type=Path,
        default=DEFAULT_INPUT_DIR,
        help=f"Dossier d'entree (par defaut: {DEFAULT_INPUT_DIR})"
    )
    parser.add_argument(
        "--output", "-o",
        type=Path,
        default=DEFAULT_OUTPUT_DIR,
        help=f"Dossier de sortie (par defaut: {DEFAULT_OUTPUT_DIR})"
    )
    parser.add_argument(
        "--scale", "-s",
        type=float,
        default=1.0,
        help="Facteur d'echelle a appliquer (par defaut: 1.0)"
    )
    parser.add_argument(
        "--dry-run", "-n",
        action="store_true",
        help="Mode test: affiche les actions sans les executer"
    )
    parser.add_argument(
        "--fairhaven-only", "-f",
        action="store_true",
        help="Ne convertir que les fichiers contenant 'fairhaven' (case insensitive)"
    )
    parser.add_argument(
        "--bnpe-mode", "-b",
        action="store_true",
        help="Mode archives .bnpe : extrait d'abord les .shape depuis les .bnpe"
    )
    parser.add_argument(
        "--bnpe-input",
        type=Path,
        default=DEFAULT_BNPE_DIR,
        help=f"Dossier des archives .bnpe (par defaut: {DEFAULT_BNPE_DIR})"
    )
    parser.add_argument(
        "--extract-only", "-e",
        action="store_true",
        help="Extraire les .shape depuis les .bnpe sans les convertir en .glb"
    )
    
    args = parser.parse_args()
    
    # Verifier les chemins
    if args.bnpe_mode:
        input_dir = args.bnpe_input
        if not input_dir.exists():
            print(f"[ERROR] Dossier des archives introuvable: {input_dir}")
            sys.exit(1)
        args.output.mkdir(parents=True, exist_ok=True)
        
        # Trouver les fichiers .bnpe
        bnpe_files = find_bnpe_files(input_dir)
        if args.fairhaven_only:
            bnpe_files = [f for f in bnpe_files if "fairhaven" in str(f).lower()]
        
        if not bnpe_files:
            print(f"[WARNING] Aucun fichier .bnpe trouve dans {input_dir}")
            if args.fairhaven_only:
                print("         (filtre 'fairhaven' active)")
            sys.exit(0)
        
        print(f"[INFO] Trouve {len(bnpe_files)} archive(s) .bnpe a traiter")
        print("-" * 60)
        
        # Extraire les .shape depuis les .bnpe
        all_extracted = []
        for bnpe_path in bnpe_files:
            extracted = extract_shapes_from_bnpe(bnpe_path, args.output, args.dry_run)
            all_extracted.extend(extracted)
        
        if args.extract_only:
            print(f"[SUMMARY] {len(all_extracted)} fichiers .shape extraits")
            sys.exit(0)
        
        # Utiliser les .shape extraits comme liste de fichiers a convertir
        shape_files = all_extracted
    else:
        if not args.input.exists():
            print(f"[ERROR] Dossier d'entree introuvable: {args.input}")
            sys.exit(1)
        
        args.output.mkdir(parents=True, exist_ok=True)
        
        # Trouver les fichiers .shape
        shape_files = find_shape_files(args.input)
        
        if args.fairhaven_only:
            shape_files = [f for f in shape_files if "fairhaven" in str(f).lower()]
        
        if not shape_files:
            print(f"[WARNING] Aucun fichier .shape trouve dans {args.input}")
            if args.fairhaven_only:
                print("         (filtre 'fairhaven' active)")
            sys.exit(0)
        
        print(f"[INFO] Trouve {len(shape_files)} fichier(s) .shape a convertir")
        print("-" * 60)
    
    # Convertir chaque fichier
    success_count = 0
    for shape_path in shape_files:
        rel_path = get_relative_path(shape_path, args.input)
        output_path = args.output / rel_path.with_suffix(".glb")
        
        if convert_with_patina(shape_path, output_path, args.scale, args.dry_run):
            success_count += 1
    
    print("-" * 60)
    print(f"[SUMMARY] {success_count}/{len(shape_files)} fichiers convertis")
    
    # Generer la configuration Godot
    if not args.dry_run:
        generate_godot_import_config(args.output)
    
    print("\n[DONE] Conversion terminee!")


if __name__ == "__main__":
    main()
