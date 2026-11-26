#!/usr/bin/env python3
"""Import natif du gingo ; --convertir ecrit les assets et vitesses mesurees."""
import sys
from importer_creature_silan import main

if __name__ == "__main__":
    main(["--animal", "gingo", *sys.argv[1:]])
