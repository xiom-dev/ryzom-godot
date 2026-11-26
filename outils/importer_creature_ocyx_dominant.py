#!/usr/bin/env python3
"""Import natif de l'ocyx dominant ; --convertir ecrit les assets et vitesses mesurees."""
import sys
from importer_creature_silan import main

if __name__ == "__main__":
    main(["--animal", "ocyx_dominant", *sys.argv[1:]])
