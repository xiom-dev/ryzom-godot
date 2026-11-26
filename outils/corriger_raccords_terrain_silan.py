#!/usr/bin/env python3
"""Raccorde les grilles de Silan selon les liaisons natives NeL.

Sans --convertir : analyse en memoire. Apres conversion, refaire la preparation
du sol detaille puis l'import Godot, car le buffer du terrain a change.
"""
import argparse
import json
from pathlib import Path
import sys
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'outils/silan'))
from nel import BNP
from raccords_terrain import corriger


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--convertir',action='store_true')
    args = p.parse_args()
    origine = np.asarray(json.loads((ROOT/'donnees/silan/monde.json').read_text())['origine_nel'])
    archive = BNP(Path.home()/'.local/share/Ryzom/ryzom_live/data/newbieland_zones.bnp')
    print(json.dumps(corriger(ROOT,archive,origine,args.convertir),indent=2))


if __name__ == '__main__':
    main()
