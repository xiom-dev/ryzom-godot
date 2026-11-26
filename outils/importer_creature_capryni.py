#!/usr/bin/env python3
"""Import natif du capryni ; --convertir ecrit les assets et vitesses mesurees."""
import sys
from importer_creature_silan import main

if __name__ == "__main__":
    main(["--animal", "capryni", *sys.argv[1:]])
