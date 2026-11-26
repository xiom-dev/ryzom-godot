#!/usr/bin/env python3
"""Import natif de slaveni ; --convertir ecrit les assets et vitesses mesurees."""
import sys
from importer_creature_silan import main

if __name__ == "__main__":
    main(["--animal", "slaveni", *sys.argv[1:]])
